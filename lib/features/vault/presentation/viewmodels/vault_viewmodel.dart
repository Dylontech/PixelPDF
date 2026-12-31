import 'package:flutter/foundation.dart';
import 'package:pixel_pvr/core/utils/formatters.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/domain/repositories/documento_repository.dart';

class VaultViewModel extends ChangeNotifier {
  VaultViewModel(this._repositorio);

  final DocumentoRepository _repositorio;

  List<DocumentoEscaneado> documentos = [];
  bool cargando = true;

  /// Texto buscado. Vacío muestra todos los documentos.
  String consulta = '';
  String? error;

  bool _disposed = false;

  /// Documentos cuyo nombre contiene todas las palabras de [consulta], en
  /// cualquier orden.
  List<DocumentoEscaneado> get visibles {
    final palabras = normalizarBusqueda(consulta).trim().split(RegExp(r'\s+'));
    return [
      for (final d in documentos)
        if (palabras.every(normalizarBusqueda(d.nombre).contains)) d,
    ];
  }

  void buscar(String texto) {
    if (texto == consulta) return;
    consulta = texto;
    _notificar();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  Future<void> cargar() async {
    cargando = true;
    error = null;
    // Se recarga tras crear un documento: con la búsqueda activa podría quedar
    // oculto justo el que se acaba de guardar.
    consulta = '';
    _notificar();
    try {
      documentos = await _repositorio.obtenerTodos();
    } catch (_) {
      error = 'NO SE PUDO LEER EL VAULT';
    }
    cargando = false;
    _notificar();
  }

  /// Cambia solo el nombre visible: el archivo en disco se llama como el id.
  Future<void> renombrar(DocumentoEscaneado doc, String nombre) async {
    var limpio = nombre.trim();
    // La extensión se añade sola al compartir o guardar.
    final extension = '.${doc.formato.extension}';
    if (limpio.toLowerCase().endsWith(extension)) {
      limpio = limpio.substring(0, limpio.length - extension.length).trim();
    }
    if (limpio.isEmpty || limpio == doc.nombre) return;
    final renombrado = doc.conNombre(limpio);
    await _repositorio.guardar(renombrado);
    documentos = [for (final d in documentos) d.id == doc.id ? renombrado : d];
    _notificar();
  }

  Future<void> eliminar(DocumentoEscaneado doc) async {
    await _repositorio.eliminar(doc);
    documentos = documentos.where((d) => d.id != doc.id).toList();
    _notificar();
  }
}
