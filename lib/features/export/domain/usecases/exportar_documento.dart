import 'dart:typed_data';

import 'package:pixel_pvr/core/services/file_storage_service.dart';
import 'package:pixel_pvr/features/editor/data/services/image_processing_service.dart';
import 'package:pixel_pvr/features/export/data/services/pdf_export_service.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/domain/repositories/documento_repository.dart';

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

  Future<DocumentoEscaneado> call({
    required List<Uint8List> imagenesProcesadas,
    required String nombre,
    required FormatoExportacion formato,
    required FiltroImagen filtro,
  }) async {
    if (imagenesProcesadas.isEmpty) {
      throw ArgumentError('Se necesita al menos una imagen');
    }
    // JPG y PNG son un único archivo: no representan un documento con varias
    // páginas. La presentación ya lo impide; esto es la red de seguridad.
    if (formato != FormatoExportacion.pdf && imagenesProcesadas.length > 1) {
      throw ArgumentError('JPG y PNG solo admiten una pagina');
    }

    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final primera = imagenesProcesadas.first;

    final salida = await generar(imagenesProcesadas, formato);

    final rutaArchivo = await almacenamiento.guardar(
      '$id.${formato.extension}',
      salida,
    );
    // La miniatura es siempre la primera página, como en el flujo anotado.
    final miniatura = await imagen.miniatura(primera);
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
      paginas: imagenesProcesadas.length,
    );
    await repositorio.guardar(documento);
    return documento;
  }

  Future<Uint8List> generar(
    List<Uint8List> imagenesProcesadas,
    FormatoExportacion formato,
  ) async {
    if (imagenesProcesadas.isEmpty ||
        (formato != FormatoExportacion.pdf && imagenesProcesadas.length > 1)) {
      throw ArgumentError('JPG y PNG solo admiten una pagina');
    }
    final primera = imagenesProcesadas.first;
    Uint8List salida;
    if (formato == FormatoExportacion.pdf) {
      // El PDF se arma con JPG dentro: el paquete `pdf` sólo acepta imágenes
      // en JPEG o PNG crudo, no cualquier PNG paletizado. Una página por
      // imagen, conservando el orden.
      final jpgs = <Uint8List>[];
      for (final bytes in imagenesProcesadas) {
        jpgs.add(await imagen.codificar(bytes, FormatoExportacion.jpg));
      }
      salida = await pdf.crearPdf(jpgs);
    } else {
      salida = await imagen.codificar(primera, formato);
    }

    return salida;
  }
}
