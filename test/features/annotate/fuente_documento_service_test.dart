import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pixel_pvr/features/annotate/data/services/fuente_documento_service.dart';
import 'package:printing/printing.dart';

/// Rasterizador falso que imita al nativo: escala = dpi / 72, tamaño truncado y
/// fondo transparente (`PdfRenderer` no pinta el blanco de la página).
class RasterizadorFalso {
  RasterizadorFalso(this.tamanosPt);

  /// Tamaño de cada página en puntos (1 pt = 1/72 pulgadas).
  final List<({double ancho, double alto})> tamanosPt;

  final List<double> dpisPedidos = [];

  Stream<PdfRaster> llamar(
    Uint8List documento, {
    double dpi = dpiObjetivo,
  }) async* {
    dpisPedidos.add(dpi);
    for (final tamano in tamanosPt) {
      final ancho = (tamano.ancho * dpi / 72).floor();
      final alto = (tamano.alto * dpi / 72).floor();
      yield PdfRaster(ancho, alto, Uint8List(ancho * alto * 4));
    }
  }
}

/// Rasterizador falso que devuelve siempre las mismas páginas, sea cual sea el
/// dpi pedido: sirve para comprobar los píxeles que salen.
class RasterizadorFijo {
  RasterizadorFijo(this.paginas);

  final List<PdfRaster> paginas;
  final List<double> dpisPedidos = [];

  Stream<PdfRaster> llamar(
    Uint8List documento, {
    double dpi = dpiObjetivo,
  }) async* {
    dpisPedidos.add(dpi);
    for (final pagina in paginas) {
      yield pagina;
    }
  }
}

/// Píxeles que tendría una página sondeada a [dpiSondeo].
double _pixeles(({int ancho, int alto}) sondeo, {required double dpi}) {
  final factor = dpi / dpiSondeo;
  return sondeo.ancho * factor * sondeo.alto * factor;
}

/// RGBA del píxel [x] de la primera fila.
({int r, int g, int b, int a}) _rgba(img.Image imagen, int x) {
  final px = imagen.getPixel(x, 0);
  return (r: px.r.toInt(), g: px.g.toInt(), b: px.b.toInt(), a: px.a.toInt());
}

void main() {
  group('dpiAjustado', () {
    test('mantiene la resolución objetivo en un A4', () {
      // A4 (595x842 pt) sondeado a 24 dpi.
      expect(dpiAjustado(const [(ancho: 198, alto: 281)]), dpiObjetivo);
    });

    test('baja la resolución en un A0 para no agotar la memoria', () {
      const sondeo = (ancho: 795, alto: 1123);

      final dpi = dpiAjustado(const [sondeo]);

      expect(dpi, lessThan(dpiObjetivo));
      expect(_pixeles(sondeo, dpi: dpi), lessThanOrEqualTo(maxPixelesPagina));
    });

    test('acota el lado mayor en una página muy alargada', () {
      const sondeo = (ancho: 333, alto: 1333);

      final dpi = dpiAjustado(const [sondeo]);

      expect(dpi, lessThan(dpiObjetivo));
      expect(1333 * dpi / dpiSondeo, lessThanOrEqualTo(maxLadoPagina + 1));
    });

    test('nunca baja del mínimo, por enorme que sea la página', () {
      expect(dpiAjustado(const [(ancho: 6667, alto: 6667)]), dpiMinimo);
    });

    test('sin páginas sondeadas no cambia la resolución', () {
      expect(dpiAjustado(const []), dpiObjetivo);
    });

    test('se queda con la página que obliga a bajar más', () {
      const pequena = (ancho: 198, alto: 281);
      const enorme = (ancho: 2384, alto: 3370);

      final soloEnorme = dpiAjustado(const [enorme]);
      final ambas = dpiAjustado(const [pequena, enorme]);

      expect(ambas, closeTo(soloEnorme, 1e-9));
      expect(ambas, lessThan(dpiObjetivo));
    });
  });

  group('desdePdf', () {
    test(
      'sondea los tamaños y luego rasteriza a la resolución objetivo',
      () async {
        final fake = RasterizadorFalso(const [(ancho: 200, alto: 283)]);
        final servicio = FuenteDocumentoService(rasterizador: fake.llamar);

        final paginas = await servicio.desdePdf(Uint8List.fromList([1, 2, 3]));

        expect(fake.dpisPedidos, [dpiSondeo, dpiObjetivo]);
        expect(paginas, hasLength(1));
        expect(paginas.single.ancho, (200 * dpiObjetivo / 72).floor());
        expect(paginas.single.alto, (283 * dpiObjetivo / 72).floor());
      },
    );

    test('un PDF de gran formato se rasteriza con menos dpi', () async {
      // A0: a 140 dpi serían ~30 Mpx (120 MB de RGBA) y reventaba la app.
      final fake = RasterizadorFalso(const [(ancho: 2384, alto: 3370)]);
      final servicio = FuenteDocumentoService(rasterizador: fake.llamar);

      final paginas = await servicio.desdePdf(Uint8List.fromList([1]));

      expect(fake.dpisPedidos.first, dpiSondeo);
      expect(fake.dpisPedidos.last, lessThan(dpiObjetivo));
      expect(
        paginas.single.ancho * paginas.single.alto,
        lessThanOrEqualTo(maxPixelesPagina),
      );
    });

    test(
      'compone sobre blanco el fondo transparente y el alfa parcial',
      () async {
        final pixeles = Uint8List.fromList([
          0, 0, 0, 0, // fondo transparente
          0, 0, 0, 255, // negro opaco
          128, 0, 0, 128, // rojo premultiplicado, medio transparente
          64, 64, 64, 128, // gris premultiplicado, medio transparente
        ]);
        final fake = RasterizadorFijo([PdfRaster(4, 1, pixeles)]);
        final servicio = FuenteDocumentoService(rasterizador: fake.llamar);

        final pagina = (await servicio.desdePdf(
          Uint8List.fromList([1]),
        )).single;
        final imagen = img.decodePng(pagina.png)!;

        expect(imagen.width, 4);
        expect(_rgba(imagen, 0), (r: 255, g: 255, b: 255, a: 255));
        expect(_rgba(imagen, 1), (r: 0, g: 0, b: 0, a: 255));
        expect(_rgba(imagen, 2), (r: 255, g: 127, b: 127, a: 255));
        expect(_rgba(imagen, 3), (r: 191, g: 191, b: 191, a: 255));
      },
    );

    test('las páginas van a disco, con su ancho real, y se borran', () async {
      final fake = RasterizadorFalso(const [
        (ancho: 842, alto: 595),
        (ancho: 842, alto: 595),
      ]);
      final paginas = await FuenteDocumentoService(
        rasterizador: fake.llamar,
      ).desdePdf(Uint8List.fromList([1]));

      expect(paginas.first.anchoPt, closeTo(842, 1));
      expect(paginas.first.png, same(paginas.first.png));

      paginas.first.liberar();
      expect(() => paginas.first.png, throwsA(isA<FileSystemException>()));
      expect(paginas.last.png, isNotEmpty);
      paginas.last.liberar();
    });

    test('un PDF sin páginas devuelve una lista vacía', () async {
      final fake = RasterizadorFijo(const []);
      final servicio = FuenteDocumentoService(rasterizador: fake.llamar);

      expect(await servicio.desdePdf(Uint8List.fromList([1])), isEmpty);
      expect(fake.dpisPedidos, [dpiSondeo, dpiObjetivo]);
    });

    test('si el sondeo falla se sigue con la resolución objetivo', () async {
      var llamadas = 0;
      Stream<PdfRaster> fallaUnaVez(
        Uint8List documento, {
        double dpi = dpiObjetivo,
      }) async* {
        llamadas++;
        if (llamadas == 1) throw StateError('sin rasterizador');
        yield PdfRaster(2, 2, Uint8List(16));
      }

      final servicio = FuenteDocumentoService(rasterizador: fallaUnaVez);

      expect(await servicio.desdePdf(Uint8List.fromList([1])), hasLength(1));
      expect(llamadas, 2);
    });

    test('si el PDF no se puede rasterizar, el error sube', () async {
      Stream<PdfRaster> siempreFalla(
        Uint8List documento, {
        double dpi = dpiObjetivo,
      }) async* {
        throw StateError('pdf dañado');
      }

      final servicio = FuenteDocumentoService(rasterizador: siempreFalla);

      await expectLater(
        servicio.desdePdf(Uint8List.fromList([1])),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('desdeImagen', () {
    test('normaliza a PNG y deja el fondo blanco', () async {
      final origen = img.Image(width: 3, height: 1, numChannels: 4);
      origen.setPixelRgba(0, 0, 0, 0, 0, 0);
      origen.setPixelRgba(1, 0, 255, 0, 0, 255);
      origen.setPixelRgba(2, 0, 200, 0, 0, 128); // alfa recto

      final servicio = FuenteDocumentoService();
      final pagina = (await servicio.desdeImagen(
        Uint8List.fromList(img.encodePng(origen)),
      )).single;
      final imagen = img.decodePng(pagina.png)!;

      expect(pagina.ancho, 3);
      expect(pagina.alto, 1);
      expect(_rgba(imagen, 0), (r: 255, g: 255, b: 255, a: 255));
      expect(_rgba(imagen, 1), (r: 255, g: 0, b: 0, a: 255));
      // 200 * (128/255) + 127 = 227.
      expect(_rgba(imagen, 2), (r: 227, g: 127, b: 127, a: 255));
    });

    test('una imagen ilegible lanza', () async {
      final servicio = FuenteDocumentoService();

      await expectLater(
        servicio.desdeImagen(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<Exception>()),
      );
    });
  });
}
