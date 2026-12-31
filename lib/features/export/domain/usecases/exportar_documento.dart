import 'dart:typed_data';

import 'package:pixel_pvr/core/services/file_storage_service.dart';
import 'package:pixel_pvr/features/editor/data/services/image_processing_service.dart';
import 'package:pixel_pvr/features/export/data/services/pdf_export_service.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/domain/repositories/documento_repository.dart';

/// Devuelve los bytes ya procesados de una página.
typedef CargarPagina = Future<Uint8List> Function(int indice);

/// Caso de uso: convierte → guarda archivo → guarda miniatura → registra.
class ExportarDocumento {
  ExportarDocumento({
    required this.repositorio,
    required this.almacenamiento,
    required this.imagen,
    required this.pdf,
  });

  final DocumentoRepository repositorio;
  final FileStorageService almacenamiento;
  final ImageProcessingService imagen;
  final PdfExportService pdf;

  /// Las páginas se piden de una en una para no tenerlas todas en memoria.
  Future<DocumentoEscaneado> call({
    required int totalPaginas,
    required CargarPagina cargarPagina,
    required String nombre,
    required FormatoExportacion formato,
    required FiltroImagen filtro,
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();

    // La miniatura es siempre la primera página, como en el flujo anotado.
    late final Uint8List miniatura;
    final salida = await generar(
      totalPaginas: totalPaginas,
      formato: formato,
      cargarPagina: (i) async {
        final bytes = await cargarPagina(i);
        if (i == 0) miniatura = await imagen.miniatura(bytes);
        return bytes;
      },
    );

    final rutaArchivo = await almacenamiento.guardar(
      '$id.${formato.extension}',
      salida,
    );
    final rutaMiniatura = await almacenamiento.guardar(
      '${id}_thumb.jpg',
      miniatura,
    );

    final documento = DocumentoEscaneado(
      id: id,
      nombre: nombre,
      creadoEn: DateTime.now(),
      rutaArchivo: rutaArchivo,
      rutaMiniatura: rutaMiniatura,
      formato: formato,
      filtro: filtro,
      tamanoBytes: salida.length,
      paginas: totalPaginas,
    );
    await repositorio.guardar(documento);
    return documento;
  }

  Future<Uint8List> generar({
    required int totalPaginas,
    required CargarPagina cargarPagina,
    required FormatoExportacion formato,
  }) async {
    if (totalPaginas < 1) {
      throw ArgumentError('Se necesita al menos una imagen');
    }
    // JPG y PNG son un único archivo: no representan un documento con varias
    // páginas. La presentación ya lo impide; esto es la red de seguridad.
    if (formato != FormatoExportacion.pdf) {
      if (totalPaginas > 1) {
        throw ArgumentError('JPG y PNG solo admiten una pagina');
      }
      return imagen.codificar(await cargarPagina(0), formato);
    }
    // El PDF se arma con JPG dentro: el paquete `pdf` sólo acepta imágenes en
    // JPEG o PNG crudo, no cualquier PNG paletizado.
    final jpgs = <Uint8List>[];
    for (var i = 0; i < totalPaginas; i++) {
      jpgs.add(
        await imagen.codificar(await cargarPagina(i), FormatoExportacion.jpg),
      );
    }
    return pdf.crearPdf(jpgs);
  }
}
