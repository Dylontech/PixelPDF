import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:pixel_pvr/core/services/compartir_service.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/core/widgets/pixel_fab.dart';
import 'package:pixel_pvr/features/scanner/data/services/escaner_service.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/presentation/pages/vault_page.dart';
import 'package:pixel_pvr/features/vault/presentation/viewmodels/vault_viewmodel.dart';
import 'package:provider/provider.dart';

import '../../soporte/fakes.dart';

Widget _app(FakeDocumentoRepository repo, {EscanerService? escaner}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<VaultViewModel>(
          create: (_) => VaultViewModel(repo)..cargar(),
        ),
        Provider<EscanerService>(
          create: (_) => escaner ?? FakeEscanerService(),
        ),
        Provider<CompartirService>(create: (_) => const CompartirService()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: PixelTheme.build(),
        home: const VaultPage(),
      ),
    );

/// Fija un tamaño de pantalla de teléfono: con el viewport por defecto
/// (800x600) la tarjeta es tan alta que el nombre cae fuera y no se puede tocar.
void _pantallaDeTelefono(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  late Directory temporal;
  late String miniatura;
  setUpAll(() async {
    // Las fuentes están en assets/fonts: nada de red en los tests.
    GoogleFonts.config.allowRuntimeFetching = false;

    temporal = await Directory.systemTemp.createTemp('pixel_pvr_ui');
    final archivo = File('${temporal.path}/mini.png');
    await archivo.writeAsBytes(img.encodePng(img.Image(width: 8, height: 8)));
    miniatura = archivo.path;
  });

  tearDownAll(() async => temporal.delete(recursive: true));

  DocumentoEscaneado doc() => DocumentoEscaneado(
    id: '1',
    nombre: 'SCAN_20261012_1930',
    creadoEn: DateTime(2026, 10, 12, 19, 30),
    rutaArchivo: '${temporal.path}/1.pdf',
    rutaMiniatura: miniatura,
    formato: FormatoExportacion.pdf,
    filtro: FiltroImagen.colorOptimizado,
    tamanoBytes: 2048,
  );

  testWidgets('sin documentos muestra el estado vacío retro', (tester) async {
    await tester.pumpWidget(_app(FakeDocumentoRepository()));
    await tester.pumpAndSettle();

    expect(find.text('INSERT COIN'), findsOneWidget);
    expect(find.text('PIXEL VAULT'), findsOneWidget);
    expect(find.byType(PixelFab), findsNWidgets(2));
  });

  testWidgets('el icono OCR abre una pantalla independiente', (tester) async {
    await tester.pumpWidget(_app(FakeDocumentoRepository()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.document_scanner_outlined));
    await tester.pumpAndSettle();
    expect(find.text('EDITAR TEXTO'), findsOneWidget);
    expect(find.text('ABRIR ARCHIVO'), findsOneWidget);
    expect(find.text('DOCUMENTOS DEL VAULT'), findsOneWidget);
  });

  testWidgets('mientras carga muestra el indicador y luego el vault', (
    tester,
  ) async {
    final repo = FakeDocumentoRepository()..bloqueo = Completer<void>();

    await tester.pumpWidget(_app(repo));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('INSERT COIN'), findsNothing);

    repo.bloqueo!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('INSERT COIN'), findsOneWidget);
  });

  testWidgets('con documentos muestra contador, nombre y formato', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeDocumentoRepository(iniciales: [doc()])));
    await tester.pumpAndSettle();

    expect(find.text('DOCS x1'), findsOneWidget);
    expect(find.text('HI-SCORE: 100'), findsOneWidget);
    expect(find.text('SCAN_20261012_1930'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('INSERT COIN'), findsNothing);
  });

  testWidgets('tocar una tarjeta abre el menú de opciones', (tester) async {
    _pantallaDeTelefono(tester);
    await tester.pumpWidget(_app(FakeDocumentoRepository(iniciales: [doc()])));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SCAN_20261012_1930'));
    await tester.pumpAndSettle();

    expect(find.text('OPCIONES'), findsOneWidget);
    expect(find.text('COMPARTIR'), findsOneWidget);
    expect(find.text('ANOTAR'), findsOneWidget);
    expect(find.text('BORRAR'), findsOneWidget);
    expect(find.text('CERRAR'), findsOneWidget);
  });

  testWidgets('el menú de la cabecera ofrece ajustes y acerca de', (
    tester,
  ) async {
    _pantallaDeTelefono(tester);
    await tester.pumpWidget(_app(FakeDocumentoRepository()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.text('MENU'), findsOneWidget);
    expect(find.text('FIRMAR UN PDF'), findsOneWidget);
    expect(find.text('AJUSTES'), findsOneWidget);
    expect(find.text('ACERCA DE'), findsOneWidget);
  });

  testWidgets('BORRAR quita la tarjeta del vault', (tester) async {
    _pantallaDeTelefono(tester);
    final repo = FakeDocumentoRepository(iniciales: [doc()]);

    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SCAN_20261012_1930'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BORRAR'));
    await tester.pumpAndSettle();
    expect(find.text('BORRAR DOCUMENTO?'), findsOneWidget);
    expect(repo.documentos, hasLength(1));
    await tester.tap(find.text('BORRAR'));
    await tester.pumpAndSettle();

    expect(repo.documentos, isEmpty);
    expect(find.text('SCAN_20261012_1930'), findsNothing);
    expect(find.text('INSERT COIN'), findsOneWidget);
  });

  final campoDialogo = find.descendant(
    of: find.byType(Dialog),
    matching: find.byType(TextField),
  );

  Future<void> abrirRenombrar(
    WidgetTester tester,
    FakeDocumentoRepository repo,
  ) async {
    _pantallaDeTelefono(tester);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SCAN_20261012_1930'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RENOMBRAR'));
    await tester.pumpAndSettle();
  }

  testWidgets('RENOMBRAR cambia el nombre en la tarjeta y en el vault', (
    tester,
  ) async {
    final repo = FakeDocumentoRepository(iniciales: [doc()]);
    await abrirRenombrar(tester, repo);

    await tester.enterText(campoDialogo, '  Contrato piso.PDF ');
    await tester.pump();
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();

    expect(find.text('Contrato piso'), findsOneWidget);
    expect(repo.documentos.single.nombre, 'Contrato piso');
    expect(repo.documentos.single.rutaArchivo, doc().rutaArchivo);
  });

  testWidgets('no se puede dejar el nombre vacío y CANCELAR lo conserva', (
    tester,
  ) async {
    final repo = FakeDocumentoRepository(iniciales: [doc()]);
    await abrirRenombrar(tester, repo);

    await tester.enterText(campoDialogo, '   ');
    await tester.pump();
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    expect(campoDialogo, findsOneWidget);

    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();
    expect(repo.documentos.single.nombre, 'SCAN_20261012_1930');
  });

  testWidgets('si falla el renombrado se avisa y el nombre no cambia', (
    tester,
  ) async {
    final repo = FakeDocumentoRepository(iniciales: [doc()])
      ..fallaAlGuardar = true;
    await abrirRenombrar(tester, repo);
    await tester.enterText(campoDialogo, 'Otro');
    await tester.pump();
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();

    expect(find.text('NO SE PUDO RENOMBRAR EL DOCUMENTO'), findsOneWidget);
    expect(find.text('SCAN_20261012_1930'), findsOneWidget);
  });

  testWidgets('el menú de opciones cabe con el teléfono en horizontal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 1080);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(FakeDocumentoRepository(iniciales: [doc()])));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, 200));
    await tester.pumpAndSettle();
    expect(find.text('OPCIONES'), findsOneWidget);
    await tester.ensureVisible(find.text('CERRAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CERRAR'));
    await tester.pumpAndSettle();
    expect(find.text('OPCIONES'), findsNothing);
  });

  testWidgets('buscar filtra las tarjetas y se puede borrar la búsqueda', (
    tester,
  ) async {
    _pantallaDeTelefono(tester);
    final repo = FakeDocumentoRepository(
      iniciales: [doc(), doc().conNombre('Contrato')],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.text('DOCS x2'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'contr');
    await tester.pumpAndSettle();
    expect(find.text('DOCS 1/2'), findsOneWidget);
    expect(find.text('Contrato'), findsOneWidget);
    expect(find.text('SCAN_20261012_1930'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Ningun documento'), findsOneWidget);

    await tester.tap(find.byTooltip('Borrar busqueda'));
    await tester.pumpAndSettle();
    expect(find.text('DOCS x2'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('la lista cabe en horizontal con el teclado abierto', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 1080);
    tester.view.devicePixelRatio = 3.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(FakeDocumentoRepository(iniciales: [doc()])));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('cancelar el borrado conserva el documento', (tester) async {
    _pantallaDeTelefono(tester);
    final repo = FakeDocumentoRepository(iniciales: [doc()]);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SCAN_20261012_1930'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BORRAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();

    expect(repo.documentos, hasLength(1));
    expect(find.text('SCAN_20261012_1930'), findsOneWidget);
  });

  testWidgets('si el borrado falla se avisa y la tarjeta sigue', (
    tester,
  ) async {
    _pantallaDeTelefono(tester);
    final repo = FakeDocumentoRepository(iniciales: [doc()])
      ..fallaAlEliminar = true;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SCAN_20261012_1930'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BORRAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BORRAR'));
    await tester.pumpAndSettle();

    expect(find.text('NO SE PUDO BORRAR EL DOCUMENTO'), findsOneWidget);
    expect(find.text('SCAN_20261012_1930'), findsOneWidget);
  });

  testWidgets('un fallo de lectura muestra la pantalla de error', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(FakeDocumentoRepository()..fallaAlLeer = true),
    );
    await tester.pumpAndSettle();

    expect(find.text('GAME OVER'), findsOneWidget);
    expect(find.text('REINTENTAR'), findsOneWidget);
  });

  testWidgets('si el escáner falla se ve el motivo real, no un genérico', (
    tester,
  ) async {
    _pantallaDeTelefono(tester);
    await tester.pumpWidget(
      _app(
        FakeDocumentoRepository(),
        escaner: FakeEscanerService(
          error: const EscanerExcepcion('ML Kit no disponible'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.photo_camera));
    await tester.pumpAndSettle();

    expect(find.textContaining('ML Kit no disponible'), findsOneWidget);
  });

  testWidgets('un permiso denegado explica cómo activarlo', (tester) async {
    _pantallaDeTelefono(tester);
    await tester.pumpWidget(
      _app(
        FakeDocumentoRepository(),
        escaner: FakeEscanerService(
          error: const EscanerExcepcion('denied', permisoDenegado: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.photo_camera));
    await tester.pumpAndSettle();

    expect(find.textContaining('Activalo en Ajustes'), findsOneWidget);
  });
}
