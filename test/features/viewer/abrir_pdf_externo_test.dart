import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_pvr/features/viewer/presentation/abrir_pdf_externo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pixelpdf/pdf');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const printing = MethodChannel('net.nfet.printing');
  setUp(() {
    messenger.setMockMethodCallHandler(printing, (call) async {
      if (call.method == 'rasterPdf') {
        await messenger.handlePlatformMessage(
          'net.nfet.printing',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('onPageRasterEnd', {
              'job': call.arguments['job'],
              'error': 'PDF de prueba no valido',
            }),
          ),
          (_) {},
        );
      }
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(printing, null);
  });

  testWidgets('recibe al arrancar y recibe otro PDF con la app abierta', (
    tester,
  ) async {
    final pendientes = <Map<String, Object>>[
      {'nombre': 'Inicio.pdf', 'bytes': Uint8List(0)},
    ];
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => pendientes.isEmpty ? null : pendientes.removeAt(0),
    );
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        builder: (_, child) =>
            AbrirPdfExterno(navigatorKey: navigator, child: child!),
        home: const Scaffold(body: Text('Vault')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Inicio.pdf'), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Vault'), findsOneWidget);
    pendientes.add({'nombre': 'Segundo.pdf', 'bytes': Uint8List(0)});
    await messenger.handlePlatformMessage(
      'pixelpdf/pdf',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('pdfAvailable'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('Segundo.pdf'), findsOneWidget);
    expect(find.text('Inicio.pdf'), findsNothing);
  });
}
