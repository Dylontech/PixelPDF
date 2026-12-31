import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pixel_pvr/core/utils/formatters.dart';
import 'package:pixel_pvr/features/editor/data/services/image_processing_service.dart';
import 'package:pixel_pvr/features/export/domain/usecases/exportar_documento.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';

/// Lectura de los bytes de una página. Se inyecta para poder probar la UI sin
/// tocar el disco; en producción lee del sistema de archivos.
typedef LecturaArchivo = Future<Uint8List> Function(String ruta);

/// Estado de una página del documento. Cada página guarda su propia imagen
/// base, su filtro y su caché de vistas: editar una no afecta a las demás.
class PaginaEditor {
  PaginaEditor({required this.ruta});

  double brillo = 1;
  double contraste = 1;
  Uint8List? ajustada;
  String ruta;
  Uint8List? bytesOriginales;
  final Map<FiltroImagen, Uint8List> cache = {};
  FiltroImagen filtro = FiltroImagen.colorOptimizado;

  /// Motivo por el que esta página concreta no se pudo cargar o filtrar.
  String? error;

  Uint8List? get vista => ajustada ?? cache[filtro];

  bool get tieneAjustes => brillo != 1 || contraste != 1;

  /// Suelta las imágenes pero conserva filtro y ajustes, para recalcularlas.
  void liberar() {
    if (bytesOriginales != null) error = null;
    bytesOriginales = null;
    ajustada = null;
    cache.clear();
  }
}

class EditorViewModel extends ChangeNotifier {
  EditorViewModel({
    required List<String> rutas,
    required ExportarDocumento exportarDocumento,
    required ImageProcessingService procesamiento,
    LecturaArchivo? leerArchivo,
  }) : assert(rutas.isNotEmpty, 'Se necesita al menos una pagina'),
       _paginas = [for (final ruta in rutas) PaginaEditor(ruta: ruta)],
       _exportar = exportarDocumento,
       _procesamiento = procesamiento,
       _leerArchivo = leerArchivo ?? _leerDeDisco;

  static Future<Uint8List> _leerDeDisco(String ruta) =>
      File(ruta).readAsBytes();

  final ExportarDocumento _exportar;
  final ImageProcessingService _procesamiento;
  final LecturaArchivo _leerArchivo;

  /// Páginas cuyas imágenes se mantienen en memoria al navegar. Un documento
  /// puede tener 100: guardarlas todas agotaría la memoria del teléfono.
  static const int maxPaginasEnMemoria = 3;

  final List<PaginaEditor> _paginas;

  /// Últimas páginas vistas, de la más antigua a la más reciente.
  final List<PaginaEditor> _recientes = [];
  int _indice = 0;
  String? _errorGlobal;
  bool _disposed = false;

  FormatoExportacion formato = FormatoExportacion.pdf;
  bool procesando = false;
  bool exportando = false;

  /// Un escaneo recién hecho ya es trabajo que se perdería al salir.
  bool cambiosSinGuardar = true;

  PaginaEditor get _pagina => _paginas[_indice];

  int get totalPaginas => _paginas.length;
  int get paginaActual => _indice;
  bool get hayAnterior => _indice > 0;
  bool get haySiguiente => _indice < _paginas.length - 1;
  bool get esMultipagina => _paginas.length > 1;

  double get brillo => _pagina.brillo;
  double get contraste => _pagina.contraste;

  Future<void> ajustar(double brillo, double contraste) async {
    if (procesando || exportando) return;
    final pagina = _pagina;
    final base = pagina.cache[pagina.filtro];
    if (base == null) return;
    procesando = true;
    _notificar();
    try {
      pagina.ajustada = await _procesamiento.ajustar(base, brillo, contraste);
      pagina.brillo = brillo;
      pagina.contraste = contraste;
      cambiosSinGuardar = true;
      pagina.error = null;
    } catch (_) {
      pagina.error = 'NO SE PUDIERON APLICAR LOS AJUSTES';
    } finally {
      procesando = false;
      _notificar();
    }
  }

  String get rutaActual => _pagina.ruta;
  Uint8List? get vista => _pagina.vista;
  FiltroImagen get filtro => _pagina.filtro;
  String? get error => _pagina.error ?? _errorGlobal;

  /// Con más de una página solo PDF puede contenerlas todas.
  bool formatoDisponible(FormatoExportacion f) =>
      f == FormatoExportacion.pdf || !esMultipagina;

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> iniciar() => _cargarPagina(_indice);

  /// Carga una página solo la primera vez: al navegar no se recalcula lo hecho.
  Future<void> _cargarPagina(int indice) async {
    final pagina = _paginas[indice];
    _marcarReciente(pagina);
    procesando = true;
    _errorGlobal = null;
    pagina.error = null;
    _notificar();
    try {
      pagina.bytesOriginales = await _leerArchivo(pagina.ruta);
      pagina.cache[pagina.filtro] = await _procesamiento.aplicarFiltro(
        pagina.bytesOriginales!,
        pagina.filtro,
      );
      if (pagina.tieneAjustes) {
        pagina.ajustada = await _procesamiento.ajustar(
          pagina.cache[pagina.filtro]!,
          pagina.brillo,
          pagina.contraste,
        );
      }
    } catch (_) {
      pagina.bytesOriginales = null;
      pagina.cache.clear();
      pagina.error = 'NO SE PUDO CARGAR LA IMAGEN';
    }
    procesando = false;
    _notificar();
  }

  void _marcarReciente(PaginaEditor pagina) {
    _recientes
      ..remove(pagina)
      ..add(pagina);
    while (_recientes.length > maxPaginasEnMemoria) {
      _recientes.removeAt(0).liberar();
    }
  }

  Future<void> irPagina(int indice) async {
    if (indice < 0 || indice >= _paginas.length || indice == _indice) return;
    _indice = indice;
    await _mostrarActual();
  }

  Future<void> _mostrarActual() async {
    final pagina = _pagina;
    if (pagina.bytesOriginales == null && pagina.error == null) {
      await _cargarPagina(_indice);
    } else {
      _marcarReciente(pagina);
      _notificar();
    }
  }

  /// Vuelve a intentar la carga de una página que falló.
  Future<void> reintentarPagina() async {
    if (procesando || exportando) return;
    await _cargarPagina(_indice);
  }

  /// Quita la página actual, para que una ilegible no bloquee el documento.
  Future<void> quitarPagina() async {
    if (procesando || exportando || !esMultipagina) return;
    _recientes.remove(_paginas.removeAt(_indice));
    if (_indice >= _paginas.length) _indice = _paginas.length - 1;
    _errorGlobal = null;
    cambiosSinGuardar = true;
    await _mostrarActual();
  }

  /// Reemplaza la imagen base de la página actual (tras recortar). La caché se
  /// invalida porque todos los bytes anteriores son de otra imagen.
  Future<void> cargarDesdeRuta(String ruta) async {
    final pagina = _pagina;
    pagina.ajustada = null;
    pagina.brillo = pagina.contraste = 1;
    pagina.ruta = ruta;
    cambiosSinGuardar = true;
    pagina.cache.clear();
    pagina.bytesOriginales = null;
    pagina.error = null;
    await _cargarPagina(_indice);
  }

  /// Añade al final las rutas de una nueva sesión del escáner y salta a la
  /// primera página nueva. Devuelve false si no había nada que agregar.
  Future<bool> agregarRutas(List<String> rutas) async {
    if (rutas.isEmpty) return false;
    cambiosSinGuardar = true;
    final primeraNueva = _paginas.length;
    for (final ruta in rutas) {
      _paginas.add(PaginaEditor(ruta: ruta));
    }
    // Un documento de varias páginas solo puede guardarse como PDF.
    if (esMultipagina) formato = FormatoExportacion.pdf;
    _indice = primeraNueva;
    await _cargarPagina(_indice);
    return true;
  }

  Future<void> seleccionarFiltro(FiltroImagen nuevo) async {
    final pagina = _pagina;
    pagina.ajustada = null;
    pagina.brillo = pagina.contraste = 1;
    pagina.filtro = nuevo;
    cambiosSinGuardar = true;
    pagina.error = null;
    if (pagina.cache.containsKey(nuevo)) {
      _notificar();
      return;
    }
    procesando = true;
    _notificar();
    try {
      final originales = pagina.bytesOriginales;
      if (originales == null) throw StateError('No hay imagen cargada');
      pagina.cache[nuevo] = await _procesamiento.aplicarFiltro(
        originales,
        nuevo,
      );
    } catch (_) {
      pagina.error = 'ERROR AL APLICAR EL FILTRO';
    }
    procesando = false;
    _notificar();
  }

  void seleccionarFormato(FormatoExportacion nuevo) {
    if (!formatoDisponible(nuevo)) return;
    formato = nuevo;
    _notificar();
  }

  /// Imagen final de una página. Si no está en memoria se recalcula sin
  /// guardarla; si falla, se salta a esa página para que se vea cuál es.
  Future<Uint8List> _vistaParaExportar(int indice) async {
    final pagina = _paginas[indice];
    final lista = pagina.vista;
    if (lista != null) return lista;
    try {
      final filtrada = await _procesamiento.aplicarFiltro(
        await _leerArchivo(pagina.ruta),
        pagina.filtro,
      );
      return pagina.tieneAjustes
          ? await _procesamiento.ajustar(
              filtrada,
              pagina.brillo,
              pagina.contraste,
            )
          : filtrada;
    } catch (_) {
      pagina.error = 'NO SE PUDO CARGAR LA IMAGEN';
      _indice = indice;
      rethrow;
    }
  }

  Future<bool?> guardarDispositivo(
    Future<bool> Function(Uint8List, FormatoExportacion) guardar,
  ) async {
    if (procesando || exportando) return null;
    exportando = true;
    _errorGlobal = null;
    _notificar();
    try {
      final guardado = await guardar(
        await _exportar.generar(
          totalPaginas: totalPaginas,
          cargarPagina: _vistaParaExportar,
          formato: formato,
        ),
        formato,
      );
      if (guardado) cambiosSinGuardar = false;
      return guardado;
    } catch (_) {
      _errorGlobal = 'NO SE PUDO GUARDAR EN EL DISPOSITIVO';
      return null;
    } finally {
      exportando = false;
      _notificar();
    }
  }

  Future<DocumentoEscaneado?> exportar() async {
    if (procesando || exportando || _pagina.bytesOriginales == null) {
      return null;
    }
    exportando = true;
    _errorGlobal = null;
    _notificar();
    try {
      final documento = await _exportar(
        totalPaginas: totalPaginas,
        cargarPagina: _vistaParaExportar,
        nombre: nombreAutomatico(DateTime.now()),
        formato: formato,
        filtro: _paginas.first.filtro,
      );
      cambiosSinGuardar = false;
      return documento;
    } catch (_) {
      _errorGlobal = 'NO SE PUDO EXPORTAR';
      return null;
    } finally {
      exportando = false;
      _notificar();
    }
  }
}
