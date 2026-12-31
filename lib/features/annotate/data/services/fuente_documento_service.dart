import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pixel_pvr/features/annotate/domain/entities/pagina_documento.dart';
import 'package:printing/printing.dart';

/// Resolución objetivo de las páginas rasterizadas (dpi).
const double dpiObjetivo = 140;

/// Resolución del sondeo de tamaños: se hace con la imagen más pequeña posible
/// porque sólo sirve para medir cuánto mide cada página.
const double dpiSondeo = 24;

/// Presupuesto máximo de píxeles por página.
///
/// El rasterizador del sistema reserva **4 bytes por píxel** (RGBA) en el montón
/// nativo: 2,4 Mpx ≈ 9,6 MB, que caben de sobra en el límite de 256 MB de
/// Android. Sin tope, un PDF de gran formato (A0 ≈ 30 Mpx a 140 dpi) pedía un
/// búfer de ~120 MB y cerraba la app con `OutOfMemoryError` dentro de
/// `PrintingJob.rasterPdf`.
const int maxPixelesPagina = 2400000;

/// Lado máximo (px) de una página: acota además los formatos muy alargados.
const int maxLadoPagina = 2200;

/// Resolución mínima aceptable. Sólo entra en juego con páginas gigantescas (por
/// encima de ~3 A0): es preferible una página poco nítida a un cierre
/// inesperado de la app. Cualquier página de tamaño realista se queda por
/// encima de este suelo, dentro del presupuesto.
const double dpiMinimo = 12;

/// Margen sobre el presupuesto, para absorber los redondeos del rasterizador.
const double _margenPresupuesto = 0.9;

/// Rasterizador de PDF inyectable (por defecto, el nativo de `printing`).
typedef RasterizadorPdf =
    Stream<PdfRaster> Function(Uint8List documento, {double dpi});

/// Rasterizador real: usa el motor del sistema (`PdfRenderer` en Android).
Stream<PdfRaster> rasterizarConPrinting(
  Uint8List documento, {
  double dpi = dpiObjetivo,
}) => Printing.raster(documento, dpi: dpi);

/// Dpi máximo al que se puede rasterizar el documento completo sin que ninguna
/// página se salga del presupuesto de píxeles ni del lado máximo.
///
/// [tamanos] son los tamaños de página medidos a [sondeo].
double dpiAjustado(
  Iterable<({int ancho, int alto})> tamanos, {
  double sondeo = dpiSondeo,
  double objetivo = dpiObjetivo,
  int presupuesto = maxPixelesPagina,
  int ladoMaximo = maxLadoPagina,
  double minimo = dpiMinimo,
}) {
  if (tamanos.isEmpty || sondeo <= 0 || objetivo <= 0) return objetivo;

  // Los píxeles crecen con el cuadrado del dpi: lo medido en el sondeo se lleva
  // primero al dpi objetivo, para saber cuánto habría que bajar.
  final factor = objetivo / sondeo;
  final techoArea = presupuesto * _margenPresupuesto;

  var elegido = objetivo;
  for (final tamano in tamanos) {
    if (tamano.ancho <= 0 || tamano.alto <= 0) continue;
    final ancho = tamano.ancho * factor;
    final alto = tamano.alto * factor;
    final porArea = objetivo * math.sqrt(techoArea / (ancho * alto));
    final porLado = objetivo * ladoMaximo / math.max(ancho, alto);
    elegido = math.min(elegido, math.min(porArea, porLado));
  }

  return elegido.clamp(minimo, objetivo);
}

const String _prefijoTemporal = 'pixel_paginas_';

/// Borra las páginas que dejó un cierre inesperado. Solo las de hace más de un
/// día: otra ventana de la app podría estar usando las recientes.
Future<void> limpiarPaginasTemporales() async {
  final limite = DateTime.now().subtract(const Duration(days: 1));
  try {
    await for (final entrada in Directory.systemTemp.list()) {
      if (entrada is! Directory) continue;
      final nombre = entrada.path.split('/').last;
      if (!nombre.startsWith(_prefijoTemporal)) continue;
      if ((await entrada.stat()).modified.isBefore(limite)) {
        await entrada.delete(recursive: true);
      }
    }
  } on FileSystemException {
    // Limpieza oportunista: nunca debe impedir que la app arranque.
  }
}

/// Convierte la fuente (PDF o imagen) en páginas PNG anotables.
class FuenteDocumentoService {
  const FuenteDocumentoService({
    RasterizadorPdf rasterizador = rasterizarConPrinting,
  }) : _rasterizar = rasterizador;

  final RasterizadorPdf _rasterizar;

  /// PDF -> una página PNG por cada página del documento.
  ///
  /// `Printing.raster` usa el rasterizador del propio sistema (PdfRenderer en
  /// Android), así que sirve para cualquier PDF, no sólo para los que genera
  /// la app.
  ///
  /// Las páginas salen **opacas** (compuestas sobre blanco) y acotadas por
  /// [maxPixelesPagina] y [maxLadoPagina], para que un PDF de gran formato o
  /// muy largo no agote la memoria del dispositivo.
  Future<List<PaginaDocumento>> desdePdf(Uint8List bytes) async {
    final dpi = await _dpiDelDocumento(bytes);
    final paginas = <PaginaDocumento>[];
    Directory? carpeta;

    try {
      await for (final raster in _rasterizar(bytes, dpi: dpi)) {
        final png = await compute(
          _normalizarRaster,
          _DatosRaster(raster.pixels, raster.width, raster.height),
        );
        carpeta ??= await Directory.systemTemp.createTemp(_prefijoTemporal);
        final archivo = File('${carpeta.path}/${paginas.length}.png');
        await archivo.writeAsBytes(png);
        paginas.add(
          PaginaDocumento.enDisco(
            ruta: archivo.path,
            ancho: raster.width,
            alto: raster.height,
            anchoPt: raster.width * 72 / dpi,
          ),
        );
      }
    } catch (_) {
      for (final pagina in paginas) {
        pagina.liberar();
      }
      rethrow;
    }

    return paginas;
  }

  /// Sondea los tamaños de página a baja resolución para elegir un dpi seguro.
  Future<double> _dpiDelDocumento(Uint8List bytes) async {
    final tamanos = <({int ancho, int alto})>[];
    try {
      await for (final raster in _rasterizar(bytes, dpi: dpiSondeo)) {
        tamanos.add((ancho: raster.width, alto: raster.height));
      }
    } catch (_) {
      // Si el sondeo falla se mantiene la resolución objetivo: el fallo real
      // (plataforma sin rasterizador, PDF dañado...) saldrá en la pasada buena.
      return dpiObjetivo;
    }
    return dpiAjustado(tamanos);
  }

  /// JPG/PNG -> una única página (se normaliza a PNG, sin recortar).
  Future<List<PaginaDocumento>> desdeImagen(Uint8List bytes) async {
    final pagina = await compute(_normalizarImagen, bytes);
    return [pagina];
  }
}

/// Datos serializables para el isolate que compone la página.
class _DatosRaster {
  const _DatosRaster(this.pixeles, this.ancho, this.alto);

  final Uint8List pixeles;
  final int ancho;
  final int alto;
}

/// Compone el raster del sistema sobre blanco y devuelve un PNG opaco.
///
/// El rasterizador entrega los píxeles **RGBA premultiplicados** y con el fondo
/// transparente: `PdfRenderer` (Android) no pinta el blanco de la página. Sin
/// esta composición el papel del PDF se veía negro en la vista previa y la
/// miniatura JPG del vault salía negra.
Uint8List _normalizarRaster(_DatosRaster datos) {
  final imagen = img.Image.fromBytes(
    width: datos.ancho,
    height: datos.alto,
    bytes: datos.pixeles.buffer,
    bytesOffset: datos.pixeles.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  _componerSobreBlanco(imagen);
  return Uint8List.fromList(img.encodePng(imagen));
}

PaginaDocumento _normalizarImagen(Uint8List bytes) {
  final decodificada = img.decodeImage(bytes);
  if (decodificada == null) throw Exception('Imagen no válida');
  final imagen = img.bakeOrientation(decodificada);
  // Una imagen decodificada trae alfa recto, no premultiplicado.
  _componerSobreBlanco(imagen, premultiplicado: false);
  return PaginaDocumento(
    png: Uint8List.fromList(img.encodePng(imagen)),
    ancho: imagen.width,
    alto: imagen.height,
  );
}

/// Mezcla "source over" sobre blanco: el resultado es `src + (1 - alfa) * 255`
/// con datos premultiplicados y `src * alfa + (1 - alfa) * 255` con alfa recto.
///
/// Así el texto y sus bordes suavizados quedan igual que en el PDF de origen.
/// Las imágenes sin canal alfa (JPG, PNG opaco) no se tocan.
void _componerSobreBlanco(img.Image imagen, {bool premultiplicado = true}) {
  if (imagen.numChannels < 4) return;

  for (final px in imagen) {
    final alfa = px.a;
    if (alfa == 255) continue;

    final fondo = 255 - alfa;
    if (premultiplicado) {
      px
        ..r = px.r + fondo
        ..g = px.g + fondo
        ..b = px.b + fondo
        ..a = 255;
    } else {
      final a = alfa / 255;
      px
        ..r = px.r * a + fondo
        ..g = px.g * a + fondo
        ..b = px.b * a + fondo
        ..a = 255;
    }
  }
}
