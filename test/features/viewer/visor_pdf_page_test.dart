import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pixel_pvr/features/annotate/domain/entities/fuente_documento.dart';
import 'package:pixel_pvr/features/viewer/data/lector_pdf.dart';
import 'package:pixel_pvr/features/viewer/presentation/visor_pdf_page.dart';

class _Lector extends LectorPdf {
  final llamadas = <int>[];
  bool falla = false;
  @override
  Future<List<({int ancho, int alto})>> medir(Uint8List bytes) async {
    if (falla) throw const FormatException();
    return [(ancho: 10, alto: 20), (ancho: 10, alto: 20)];
  }

  @override
  Future<Uint8List> pagina(
    Uint8List bytes,
    int indice,
    ({int ancho, int alto}) tamano,
  ) async {
    llamadas.add(indice);
    return Uint8List.fromList(img.encodePng(img.Image(width: 10, height: 20)));
  }
}

void main() {
  Widget app(_Lector lector) => MaterialApp(
    home: VisorPdfPage(
      fuente: FuenteDocumento.deBytes(
        nombre: 'Prueba.pdf',
        formato: FormatoEntrada.pdf,
        bytes: Uint8List(0),
      ),
      lector: lector,
    ),
  );

  testWidgets('renderiza bajo demanda y respeta los limites de navegacion', (
    tester,
  ) async {
    final lector = _Lector();
    await tester.pumpWidget(app(lector));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(lector.llamadas, [0]);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Pagina anterior',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Pagina siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(lector.llamadas, [0, 1]);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Pagina siguiente',
            ),
          )
          .onPressed,
      isNull,
    );
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Pagina anterior'));
    await tester.pumpAndSettle();
    expect(lector.llamadas, [0, 1, 0]);
  });

  testWidgets('explica un PDF ilegible y permite reintentar', (tester) async {
    final lector = _Lector()..falla = true;
    await tester.pumpWidget(app(lector));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo abrir el PDF'), findsOneWidget);
    lector.falla = false;
    await tester.tap(find.text('REINTENTAR'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
  });
}
