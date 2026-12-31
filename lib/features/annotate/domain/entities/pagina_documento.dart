import 'dart:io';
import 'dart:typed_data';

/// Una página ya rasterizada a PNG, lista para mostrar y anotar.
///
/// Las de un PDF viven en un archivo temporal ([PaginaDocumento.enDisco]): con
/// documentos largos no caben todas en memoria.
class PaginaDocumento {
  const PaginaDocumento({
    required Uint8List png,
    required this.ancho,
    required this.alto,
    this.anchoPt,
  }) : _png = png,
       _ruta = null;

  const PaginaDocumento.enDisco({
    required String ruta,
    required this.ancho,
    required this.alto,
    this.anchoPt,
  }) : _png = null,
       _ruta = ruta;

  final Uint8List? _png;
  final String? _ruta;
  final int ancho;
  final int alto;

  /// Ancho de la página original en puntos, o `null` si no lo tiene (imágenes).
  final double? anchoPt;

  double get relacionAspecto => alto == 0 ? 1 : ancho / alto;

  /// Últimas páginas leídas. Devolver siempre el mismo objeto evita que la
  /// vista vuelva a decodificar la imagen en cada fotograma de un arrastre.
  static final Map<String, Uint8List> _leidas = {};
  static const int _maxLeidas = 2;

  Uint8List get png {
    final ruta = _ruta;
    if (ruta == null) return _png!;
    final bytes = _leidas.remove(ruta) ?? File(ruta).readAsBytesSync();
    _leidas[ruta] = bytes;
    if (_leidas.length > _maxLeidas) _leidas.remove(_leidas.keys.first);
    return bytes;
  }

  /// Borra el archivo temporal. La página no se puede usar después.
  void liberar() {
    final ruta = _ruta;
    if (ruta == null) return;
    _leidas.remove(ruta);
    try {
      final archivo = File(ruta)..deleteSync();
      // La carpeta solo se borra con su última página: si no está vacía, falla.
      archivo.parent.deleteSync();
    } on FileSystemException {
      // Es un temporal: si no se puede borrar ahora, se limpiará al arrancar.
    }
  }
}
