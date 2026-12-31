import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_pvr/core/services/compartir_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('comparte el contenido con el nombre del documento, no el id', () async {
    final temporal = await Directory.systemTemp.createTemp('pixel_compartir');
    addTearDown(() => temporal.delete(recursive: true));
    final origen = File('${temporal.path}/1767052800000000.pdf');
    await origen.writeAsBytes([1, 2, 3]);

    final canales =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    canales.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => temporal.path,
    );
    Map<Object?, Object?>? enviado;
    canales.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (llamada) async {
        enviado = llamada.arguments as Map<Object?, Object?>;
        return 'ok';
      },
    );

    await const CompartirService().compartirArchivo(
      ruta: origen.path,
      nombre: 'Contrato 1/2',
    );

    final ruta = (enviado!['paths']! as List).single as String;
    expect(ruta.split('/').last, 'Contrato 1_2.pdf');
    expect(await File(ruta).readAsBytes(), [1, 2, 3]);
    expect(enviado!['mimeTypes'], ['application/pdf']);
  });
}
