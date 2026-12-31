import 'dart:convert';
import 'dart:developer' as developer;

import 'package:hive/hive.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';

/// Persistencia en Hive guardando cada documento como JSON (String).
/// Sin build_runner ni TypeAdapters: fácil de migrar a Isar después.
class DocumentoLocalDataSource {
  static const boxName = 'pixel_vault';

  Box<String> get _box => Hive.box<String>(boxName);

  Future<List<DocumentoEscaneado>> todos() async {
    final lista = <DocumentoEscaneado>[];
    for (final clave in _box.keys) {
      try {
        lista.add(
          DocumentoEscaneado.fromMap(
            jsonDecode(_box.get(clave)!) as Map<String, dynamic>,
          ),
        );
      } catch (e) {
        // Un registro dañado no debe ocultar el resto del vault. Se omite sin
        // borrarlo, por si se puede recuperar.
        developer.log('Registro ilegible en el vault: $clave', error: e);
      }
    }
    lista.sort((a, b) => b.creadoEn.compareTo(a.creadoEn));
    return lista;
  }

  Future<void> guardar(DocumentoEscaneado d) =>
      _box.put(d.id, jsonEncode(d.toMap()));

  Future<void> eliminar(String id) => _box.delete(id);
}
