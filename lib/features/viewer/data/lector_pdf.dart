import 'dart:typed_data';
import 'package:printing/printing.dart';
import 'package:pixel_pvr/features/annotate/data/services/fuente_documento_service.dart';

/// Conserva sólo los tamaños; las páginas se renderizan bajo demanda.
class LectorPdf {
  Future<List<({int ancho, int alto})>> medir(Uint8List bytes) async {
    final tamanos = <({int ancho, int alto})>[];
    await for (final pagina in Printing.raster(bytes, dpi: dpiSondeo)) {
      tamanos.add((ancho: pagina.width, alto: pagina.height));
    }
    if (tamanos.isEmpty) throw const FormatException('PDF sin paginas');
    return tamanos;
  }

  Future<Uint8List> pagina(
    Uint8List bytes,
    int indice,
    ({int ancho, int alto}) tamano,
  ) async {
    // Sin suelo de dpi: incluso formatos extremos respetan el presupuesto.
    final dpi = dpiAjustado([tamano], minimo: 0.001);
    final raster = await Printing.raster(
      bytes,
      pages: [indice],
      dpi: dpi,
    ).first;
    return raster.toPng();
  }
}
