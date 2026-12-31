import 'package:pixel_pvr/core/services/file_storage_service.dart';
import 'package:pixel_pvr/features/vault/data/datasources/documento_local_datasource.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/domain/repositories/documento_repository.dart';

class DocumentoRepositoryImpl implements DocumentoRepository {
  DocumentoRepositoryImpl(this._local, this._storage);

  final DocumentoLocalDataSource _local;
  final FileStorageService _storage;

  @override
  Future<List<DocumentoEscaneado>> obtenerTodos() async {
    final documentos = await _local.todos();
    final base = await _storage.rutaBase();
    // Los registros antiguos guardaban la ruta completa: quedarse con el nombre
    // del archivo los hace válidos aunque la carpeta de la app haya cambiado.
    return [
      for (final d in documentos)
        d.conRutas(
          archivo: '$base/${_nombre(d.rutaArchivo)}',
          miniatura: '$base/${_nombre(d.rutaMiniatura)}',
        ),
    ];
  }

  @override
  Future<void> guardar(DocumentoEscaneado documento) => _local.guardar(
    documento.conRutas(
      archivo: _nombre(documento.rutaArchivo),
      miniatura: _nombre(documento.rutaMiniatura),
    ),
  );

  static String _nombre(String ruta) => ruta.split('/').last;

  /// Borra el archivo, la miniatura y el registro. En ese orden: si fallara el
  /// borrado de una miniatura, el registro seguiría existiendo y el usuario
  /// puede reintentar, en lugar de quedar basura invisible en disco.
  @override
  Future<void> eliminar(DocumentoEscaneado documento) async {
    await _storage.borrarSiExiste(documento.rutaArchivo);
    await _storage.borrarSiExiste(documento.rutaMiniatura);
    await _local.eliminar(documento.id);
  }
}
