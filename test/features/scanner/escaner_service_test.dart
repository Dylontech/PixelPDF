import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_pvr/features/scanner/data/services/escaner_service.dart';

/// El escáner nativo habla por un MethodChannel. Se mockea ese canal para
/// comprobar que el servicio conserva TODAS las páginas, no solo la primera.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const canal = MethodChannel('cunning_document_scanner');
  final llamadas = <MethodCall>[];

  void responde(Object? Function() valor) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (call) async {
          llamadas.add(call);
          return valor();
        });
  }

  setUp(() => llamadas.clear());

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  test('devuelve todas las rutas capturadas y en orden', () async {
    responde(() => ['/tmp/1.jpg', '/tmp/2.jpg', '/tmp/3.jpg']);

    final rutas = await NativoEscanerService().capturar();

    expect(rutas, ['/tmp/1.jpg', '/tmp/2.jpg', '/tmp/3.jpg']);
  });

  test('pide al plugin que permita varias páginas', () async {
    responde(() => ['/tmp/1.jpg']);

    await NativoEscanerService().capturar();

    final argumentos = llamadas.single.arguments as Map;
    expect(argumentos['noOfPages'], NativoEscanerService.maxPaginasPorEscaneo);
  });

  test('una lista vacía equivale a cancelar', () async {
    responde(() => <String>[]);

    expect(await NativoEscanerService().capturar(), isNull);
  });

  test('null equivale a cancelar', () async {
    responde(() => null);

    expect(await NativoEscanerService().capturar(), isNull);
  });

  test('el rechazo de permisos se marca como tal', () async {
    responde(
      () => throw PlatformException(
        code: 'permission_denied',
        message: 'denegado',
      ),
    );

    await expectLater(
      NativoEscanerService().capturar(),
      throwsA(
        isA<EscanerExcepcion>()
            .having((e) => e.permisoDenegado, 'permisoDenegado', isTrue)
            .having((e) => e.mensaje, 'mensaje', 'denegado'),
      ),
    );
  });

  test('un fallo nativo se traduce y conserva su motivo', () async {
    responde(
      () => throw PlatformException(code: 'scan_failed', message: 'ML Kit'),
    );

    await expectLater(
      NativoEscanerService().capturar(),
      throwsA(
        isA<EscanerExcepcion>()
            .having((e) => e.permisoDenegado, 'permisoDenegado', isFalse)
            .having((e) => e.mensaje, 'mensaje', 'ML Kit'),
      ),
    );
  });
}
