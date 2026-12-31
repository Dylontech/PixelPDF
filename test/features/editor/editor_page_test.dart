import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pixel_pvr/core/services/compartir_service.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/features/editor/data/services/image_processing_service.dart';
import 'package:pixel_pvr/features/editor/presentation/pages/editor_page.dart';
import 'package:pixel_pvr/features/export/domain/usecases/exportar_documento.dart';
import 'package:pixel_pvr/features/scanner/data/services/escaner_service.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:provider/provider.dart';

import '../../soporte/fakes.dart';

/// Devuelve un PNG real para que `Image.memory` pueda pintarlo en el test.
class _PngImageProcessing extends FakeImageProcessingService {
  @override
  Future<Uint8List> aplicarFiltro(
    Uint8List bytes,
    FiltroImagen filtro, {
    int anchoMax = 1600,
  }) async => pngFalso(ancho: 24, alto: 32);
}

void main() {
  late Directory temporal;
  late List<String> rutas;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    temporal = await Directory.systemTemp.createTemp('pixel_pvr_editor_ui');
    rutas = [];
    for (final nombre in ['a.png', 'b.png']) {
      final archivo = File('${temporal.path}/$nombre');
      await archivo.writeAsBytes(pngFalso());
      rutas.add(archivo.path);
    }
  });

  tearDownAll(() async => temporal.delete(recursive: true));

  void pantallaDeTelefono(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  /// La lectura de la imagen se inyecta: nada de I/O real bajo el reloj falso
  /// de `testWidgets`.
  Future<void> asentar(WidgetTester tester) => tester.pumpAndSettle();

  Widget app({List<String>? iniciales, EscanerService? escaner}) {
    final procesamiento = _PngImageProcessing();
    return MultiProvider(
      providers: [
        Provider<ImageProcessingService>.value(value: procesamiento),
        Provider<EscanerService>.value(value: escaner ?? FakeEscanerService()),
        Provider<CompartirService>(create: (_) => const CompartirService()),
        Provider<ExportarDocumento>(
          create: (_) => ExportarDocumento(
            repositorio: FakeDocumentoRepository(),
            almacenamiento: FakeFileStorageService(),
            imagen: procesamiento,
            pdf: FakePdfExportService(),
          ),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: PixelTheme.build(),
        home: EditorPage(
          rutasImagen: iniciales ?? [rutas.first],
          leerArchivo: (_) async => pngFalso(),
        ),
      ),
    );
  }

  testWidgets('con una sola página no hay navegador y sí agregar', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    await tester.pumpWidget(app());
    await asentar(tester);

    expect(find.textContaining('PAGINA'), findsNothing);
    expect(find.text('AGREGAR ESCANEOS'), findsOneWidget);
  });

  testWidgets('con varias páginas muestra el contador y permite navegar', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    await tester.pumpWidget(app(iniciales: rutas));
    await asentar(tester);

    expect(find.text('PAGINA 1/2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await asentar(tester);
    expect(find.text('PAGINA 2/2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await asentar(tester);
    expect(find.text('PAGINA 1/2'), findsOneWidget);
  });

  testWidgets('con varias páginas JPG y PNG quedan deshabilitados', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    await tester.pumpWidget(app(iniciales: rutas));
    await asentar(tester);

    expect(find.text('VARIAS PAGINAS: SOLO PDF'), findsOneWidget);

    // Al tocar JPG no debe cambiar el formato seleccionado (sigue PDF).
    await tester.tap(find.text('JPG'));
    await asentar(tester);

    expect(find.text('VARIAS PAGINAS: SOLO PDF'), findsOneWidget);
  });

  testWidgets('AGREGAR ESCANEOS añade las páginas nuevas al final', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    await tester.pumpWidget(
      app(escaner: FakeEscanerService(rutas: [rutas[1]])),
    );
    await asentar(tester);

    await tester.tap(find.text('AGREGAR ESCANEOS'));
    await asentar(tester);

    // Al agregar se salta a la primera página nueva, la segunda.
    expect(find.text('PAGINA 2/2'), findsOneWidget);
  });

  /// Abre el editor encima de otra pantalla, para poder volver atrás.
  Future<void> abrirEncima(WidgetTester tester) async {
    pantallaDeTelefono(tester);
    await tester.pumpWidget(app());
    await asentar(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => EditorPage(
              rutasImagen: [rutas.first],
              leerArchivo: (_) async => pngFalso(),
            ),
          ),
        );
    await asentar(tester);
  }

  testWidgets('salir sin guardar pregunta y DESCARTAR vuelve atrás', (
    tester,
  ) async {
    await abrirEncima(tester);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await asentar(tester);
    expect(find.text('SALIR SIN GUARDAR?'), findsOneWidget);
    await tester.tap(find.text('CANCELAR'));
    await asentar(tester);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await asentar(tester);
    await tester.tap(find.text('DESCARTAR'));
    await asentar(tester);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('tras guardar en el vault se sale sin preguntar', (tester) async {
    await abrirEncima(tester);
    await tester.tap(find.text('GUARDAR'));
    await asentar(tester);
    await tester.tap(find.text('VAULT'));
    await asentar(tester);
    expect(find.text('LEVEL CLEAR!'), findsOneWidget);
    // Se cierra el diálogo sin pulsar OK y se vuelve con el botón normal.
    await tester.binding.handlePopRoute();
    await asentar(tester);
    await tester.tap(find.byType(BackButton));
    await asentar(tester);

    expect(find.text('SALIR SIN GUARDAR?'), findsNothing);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('una página ilegible ofrece reintentar y quitarla', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ImageProcessingService>(
            create: (_) => _PngImageProcessing(),
          ),
          Provider<ExportarDocumento>(
            create: (_) => ExportarDocumento(
              repositorio: FakeDocumentoRepository(),
              almacenamiento: FakeFileStorageService(),
              imagen: FakeImageProcessingService(),
              pdf: FakePdfExportService(),
            ),
          ),
        ],
        child: MaterialApp(
          theme: PixelTheme.build(),
          home: EditorPage(
            rutasImagen: const ['rota', 'buena'],
            leerArchivo: (ruta) async =>
                ruta == 'rota' ? throw StateError('rota') : pngFalso(),
          ),
        ),
      ),
    );
    await asentar(tester);
    expect(find.text('REINTENTAR'), findsOneWidget);

    await tester.tap(find.text('QUITAR PAGINA'));
    await asentar(tester);

    expect(find.text('REINTENTAR'), findsNothing);
    expect(find.textContaining('PAGINA 1/'), findsNothing);
  });
}
