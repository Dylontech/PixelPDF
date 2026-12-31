import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pixel_pvr/core/services/file_storage_service.dart';
import 'package:pixel_pvr/features/vault/data/datasources/documento_local_datasource.dart';
import 'package:pixel_pvr/features/vault/data/repositories/documento_repository_impl.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporal;
  late String carpetaApp;
  late DocumentoRepositoryImpl repo;
  final local = DocumentoLocalDataSource();

  DocumentoEscaneado doc(String carpeta) => DocumentoEscaneado(
    id: '1',
    nombre: 'SCAN',
    creadoEn: DateTime(2026),
    rutaArchivo: '$carpeta/pixel_vault/1.pdf',
    rutaMiniatura: '$carpeta/pixel_vault/1_thumb.jpg',
    formato: FormatoExportacion.pdf,
    filtro: FiltroImagen.original,
    tamanoBytes: 1,
  );

  setUp(() async {
    temporal = await Directory.systemTemp.createTemp('pixel_repo');
    carpetaApp = '${temporal.path}/vieja';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => carpetaApp,
        );
    Hive.init(temporal.path);
    await Hive.openBox<String>(DocumentoLocalDataSource.boxName);
    repo = DocumentoRepositoryImpl(local, FileStorageService());
  });

  tearDown(() async {
    await Hive.close();
    await temporal.delete(recursive: true);
  });

  test('los documentos siguen localizables si cambia la carpeta', () async {
    await repo.guardar(doc(carpetaApp));
    expect((await local.todos()).single.rutaArchivo, '1.pdf');

    carpetaApp = '${temporal.path}/nueva';
    final leido = (await repo.obtenerTodos()).single;
    expect(leido.rutaArchivo, '$carpetaApp/pixel_vault/1.pdf');
    expect(leido.rutaMiniatura, '$carpetaApp/pixel_vault/1_thumb.jpg');
  });

  test('guardar con otro nombre reemplaza el registro', () async {
    await repo.guardar(doc(carpetaApp));
    final leido = (await repo.obtenerTodos()).single;
    await repo.guardar(leido.conNombre('Contrato'));

    final despues = (await repo.obtenerTodos()).single;
    expect(despues.nombre, 'Contrato');
    expect(despues.rutaArchivo, leido.rutaArchivo);
  });

  test('los registros antiguos con ruta completa también', () async {
    await local.guardar(doc('/ruta/que/ya/no/existe'));
    expect(
      (await repo.obtenerTodos()).single.rutaArchivo,
      '$carpetaApp/pixel_vault/1.pdf',
    );
  });
}
