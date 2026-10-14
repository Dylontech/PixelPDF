import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfExportService {
  /// Genera un PDF A4 con una página por imagen, centrada y ajustada (sin
  /// deformarla). El orden de la lista es el orden de las páginas.
  Future<Uint8List> crearPdf(List<Uint8List> jpgBytes) async {
    final documento = pw.Document(title: 'PixelPDF', creator: 'PixelPDF');

    for (final bytes in jpgBytes) {
      final imagen = pw.MemoryImage(bytes);
      documento.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          build: (_) =>
              pw.Center(child: pw.Image(imagen, fit: pw.BoxFit.contain)),
        ),
      );
    }

    return documento.save();
  }
}
