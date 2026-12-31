import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_pvr/features/annotate/data/services/pdf_anotado_service.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/anotacion.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/pagina_documento.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/zona_normalizada.dart';

import '../../soporte/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(String, List<String>)> componer(String texto) async {
    final avisos = <String>[];
    final bytes = await runZoned(
      () => const PdfAnotadoService().componer(
        paginas: [
          PaginaDocumento(
            png: pngFalso(ancho: 842, alto: 595),
            ancho: 842,
            alto: 595,
            anchoPt: 842,
          ),
          paginaFalsa(),
        ],
        anotaciones: [
          AnotacionTexto(
            id: 'a',
            pagina: 0,
            texto: texto,
            tamanoRelativo: 0.05,
            zona: const ZonaNormalizada(
              left: 0.1,
              top: 0.1,
              width: 0.8,
              height: 0.2,
            ),
          ),
        ],
        titulo: 'prueba',
      ),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, linea) => avisos.add(linea),
      ),
    );
    return (latin1.decode(bytes), avisos);
  }

  test('cada página conserva su tamaño y las imágenes salen en A4', () async {
    final (pdf, _) = await componer('hola');
    final cajas = RegExp(
      r'/MediaBox\s*\[([^\]]*)\]',
    ).allMatches(pdf).map((m) => m.group(1)!.split(' ')[2]).toList();
    expect(cajas, unorderedEquals(['842', '595.28']));
  });

  test(
    'incrusta la fuente y dibuja euro, comillas y otros alfabetos',
    () async {
      final (pdf, avisos) = await componer('10 € “ñ” – Łódź Привет');
      expect(avisos, isEmpty);
      expect(pdf, contains('Roboto'));
      expect(pdf, isNot(contains('Helvetica')));
    },
  );
}
