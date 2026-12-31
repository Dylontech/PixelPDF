import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pixel_pvr/features/annotate/domain/entities/anotacion.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/pagina_documento.dart';

/// Compone el PDF final: cada página rasterizada con sus anotaciones encima.
///
/// Limitación asumida y documentada: las páginas de salida van como imagen, el
/// PDF resultante no conserva el texto seleccionable del original. A cambio, el
/// resultado se ve exactamente igual que la vista previa y funciona con
/// cualquier PDF de entrada.
class PdfAnotadoService {
  const PdfAnotadoService();

  /// Fuente de los textos. Es la misma que usa la vista previa (familia
  /// [familiaTexto]), para que lo guardado coincida con lo que se ve.
  static const String rutaFuente = 'assets/fonts/Roboto-Regular.ttf';
  static const String familiaTexto = 'TextoDocumento';

  /// Ancho en puntos (A4) para las páginas sin tamaño propio, como las
  /// imágenes. El alto se calcula con la proporción real de cada página.
  static const double anchoPaginaPt = 595.28;

  Future<Uint8List> componer({
    required List<PaginaDocumento> paginas,
    required List<Anotacion> anotaciones,
    required String titulo,
  }) async {
    final documento = pw.Document(title: titulo, creator: 'PixelPDF');

    final fuente = anotaciones.any((a) => a is AnotacionTexto)
        ? pw.Font.ttf(await rootBundle.load(rutaFuente))
        : null;

    for (var i = 0; i < paginas.length; i++) {
      final pagina = paginas[i];
      final anchoPt = pagina.anchoPt ?? anchoPaginaPt;
      final altoPt = anchoPt / pagina.relacionAspecto;
      final imagen = pw.MemoryImage(pagina.png);

      documento.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(anchoPt, altoPt),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            children: [
              // Papel blanco: la página se ve blanca en cualquier lector,
              // aunque la imagen de la página traiga transparencia.
              pw.Positioned(
                left: 0,
                top: 0,
                child: pw.Container(
                  width: anchoPt,
                  height: altoPt,
                  color: PdfColors.white,
                ),
              ),
              pw.Positioned(
                left: 0,
                top: 0,
                child: pw.Image(
                  imagen,
                  width: anchoPt,
                  height: altoPt,
                  fit: pw.BoxFit.fill,
                ),
              ),
              for (final anotacion in anotaciones)
                if (anotacion.pagina == i)
                  _widget(anotacion, anchoPt, altoPt, fuente),
            ],
          ),
        ),
      );
    }

    return documento.save();
  }

  pw.Widget _widget(
    Anotacion anotacion,
    double anchoPt,
    double altoPt,
    pw.Font? fuente,
  ) {
    final zona = anotacion.zona;

    return pw.Positioned(
      left: zona.left * anchoPt,
      top: zona.top * altoPt,
      child: switch (anotacion) {
        AnotacionTexto(:final texto, :final tamanoRelativo, :final color) =>
          pw.Container(
            width: zona.width * anchoPt,
            height: zona.height * altoPt,
            alignment: pw.Alignment.topLeft,
            // Recorta lo que no cabe, igual que la vista previa.
            child: pw.ClipRect(
              child: pw.Text(
                texto,
                style: pw.TextStyle(
                  font: fuente,
                  fontSize: tamanoRelativo * altoPt,
                  color: _colorPdf(color),
                ),
              ),
            ),
          ),
        AnotacionFirma(:final png) => pw.Image(
          pw.MemoryImage(png),
          width: zona.width * anchoPt,
          height: zona.height * altoPt,
          fit: pw.BoxFit.contain,
        ),
      },
    );
  }

  PdfColor _colorPdf(ColorAnotacion color) => switch (color) {
    ColorAnotacion.negro => PdfColors.black,
    ColorAnotacion.azul => const PdfColor.fromInt(0xFF1543C4),
    ColorAnotacion.rojo => PdfColors.red800,
  };
}
