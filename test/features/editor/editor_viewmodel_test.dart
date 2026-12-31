import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_pvr/features/editor/presentation/viewmodels/editor_viewmodel.dart';
import 'package:pixel_pvr/features/export/domain/usecases/exportar_documento.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';

import '../../soporte/fakes.dart';

void main() {
  late Directory temporal;
  late File imagenA;
  late File imagenB;
  late FakeImageProcessingService procesamiento;
  late EditorViewModel vm;

  EditorViewModel crear(String ruta) => EditorViewModel(
    rutas: [ruta],
    exportarDocumento: ExportarDocumento(
      repositorio: FakeDocumentoRepository(),
      almacenamiento: FakeFileStorageService(),
      imagen: procesamiento,
      pdf: FakePdfExportService(),
    ),
    procesamiento: procesamiento,
  );

  setUpAll(() async {
    temporal = await Directory.systemTemp.createTemp('pixel_pvr_editor');
    imagenA = File('${temporal.path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
    imagenB = File('${temporal.path}/b.jpg')..writeAsBytesSync([4, 5, 6, 7]);
  });

  tearDownAll(() async => temporal.delete(recursive: true));

  setUp(() {
    procesamiento = FakeImageProcessingService();
    vm = crear(imagenA.path);
  });

  tearDown(() => vm.dispose());

  group('EditorViewModel', () {
    test('exporta paginas que aun no se han visitado', () async {
      final multiple = EditorViewModel(
        rutas: [imagenA.path, imagenB.path],
        exportarDocumento: ExportarDocumento(
          repositorio: FakeDocumentoRepository(),
          almacenamiento: FakeFileStorageService(),
          imagen: procesamiento,
          pdf: FakePdfExportService(),
        ),
        procesamiento: procesamiento,
      );
      await multiple.iniciar();
      expect((await multiple.exportar())?.paginas, 2);
      multiple.dispose();
    });

    test('guardar al dispositivo no registra archivos en el vault', () async {
      final repo = FakeDocumentoRepository();
      final disco = FakeFileStorageService();
      final editor = EditorViewModel(
        rutas: [imagenA.path],
        exportarDocumento: ExportarDocumento(
          repositorio: repo,
          almacenamiento: disco,
          imagen: procesamiento,
          pdf: FakePdfExportService(),
        ),
        procesamiento: procesamiento,
      );
      await editor.iniciar();
      editor.seleccionarFormato(FormatoExportacion.png);
      expect(
        await editor.guardarDispositivo((bytes, formato) async {
          expect(bytes, isNotEmpty);
          expect(formato, FormatoExportacion.png);
          return true;
        }),
        isTrue,
      );
      expect(repo.documentos, isEmpty);
      expect(disco.guardados, isEmpty);
      expect(await editor.guardarDispositivo((_, _) async => false), isFalse);
      expect(
        await editor.guardarDispositivo(
          (_, _) async => throw StateError('fallo'),
        ),
        isNull,
      );
      expect(editor.exportando, isFalse);
      expect(editor.error, isNotNull);
      editor.dispose();
    });

    test('iniciar carga la imagen y aplica el filtro por defecto', () async {
      await vm.iniciar();

      expect(vm.procesando, isFalse);
      expect(vm.error, isNull);
      expect(vm.filtro, FiltroImagen.colorOptimizado);
      expect(vm.formato, FormatoExportacion.pdf);
      expect(vm.vista, [1, 2, 3, FiltroImagen.colorOptimizado.index]);
      expect(procesamiento.filtrosAplicados, 1);
    });

    test('los filtros ya calculados salen de caché', () async {
      await vm.iniciar(); // 1: colorOptimizado

      await vm.seleccionarFiltro(FiltroImagen.pixelArt); // 2
      expect(procesamiento.filtrosAplicados, 2);

      await vm.seleccionarFiltro(FiltroImagen.colorOptimizado); // caché
      await vm.seleccionarFiltro(FiltroImagen.pixelArt); // caché
      expect(procesamiento.filtrosAplicados, 2);
      expect(vm.filtro, FiltroImagen.pixelArt);
    });

    test('cada filtro produce bytes distintos', () async {
      await vm.iniciar();
      final color = vm.vista;

      await vm.seleccionarFiltro(FiltroImagen.blancoNegro);

      expect(vm.vista, isNot(color));
    });

    test('recortar invalida la caché y mantiene el filtro elegido', () async {
      await vm.iniciar(); // 1
      await vm.seleccionarFiltro(FiltroImagen.pixelArt); // 2

      await vm.cargarDesdeRuta(imagenB.path); // 3: recalcula el filtro actual

      expect(vm.rutaActual, imagenB.path);
      expect(procesamiento.filtrosAplicados, 3);
      expect(vm.filtro, FiltroImagen.pixelArt);
      expect(vm.vista, [4, 5, 6, 7, FiltroImagen.pixelArt.index]);
    });

    test('una ruta inexistente deja error y no propaga la excepción', () async {
      final roto = crear('${temporal.path}/no-existe.jpg');

      await roto.iniciar();

      expect(roto.error, 'NO SE PUDO CARGAR LA IMAGEN');
      expect(roto.vista, isNull);
      expect(roto.procesando, isFalse);
      roto.dispose();
    });

    test('un fallo del filtro se refleja en el estado', () async {
      await vm.iniciar();

      procesamiento.fallaAplicando = true;
      await vm.seleccionarFiltro(FiltroImagen.pixelArt);

      expect(vm.error, 'ERROR AL APLICAR EL FILTRO');
      expect(vm.procesando, isFalse);
    });

    test('exportar usa el formato elegido y devuelve el documento', () async {
      await vm.iniciar();
      vm.seleccionarFormato(FormatoExportacion.png);

      final doc = await vm.exportar();

      expect(doc, isNotNull);
      expect(doc!.formato, FormatoExportacion.png);
      expect(doc.rutaArchivo, endsWith('.png'));
      expect(doc.filtro, FiltroImagen.colorOptimizado);
      expect(doc.nombre, startsWith('SCAN_'));
      expect(vm.exportando, isFalse);
      expect(vm.error, isNull);
    });

    test('exportar sin imagen cargada no hace nada', () async {
      expect(await vm.exportar(), isNull);
      expect(vm.exportando, isFalse);
    });

    test(
      'agregarRutas suma páginas al final y salta a la primera nueva',
      () async {
        await vm.iniciar();

        final agregado = await vm.agregarRutas([imagenB.path]);

        expect(agregado, isTrue);
        expect(vm.totalPaginas, 2);
        expect(vm.esMultipagina, isTrue);
        expect(vm.paginaActual, 1);
        expect(vm.rutaActual, imagenB.path);
      },
    );

    test('agregarRutas vacío no cambia nada', () async {
      await vm.iniciar();

      expect(await vm.agregarRutas(const []), isFalse);
      expect(vm.totalPaginas, 1);
    });

    test('con varias páginas el formato queda en PDF', () async {
      await vm.iniciar();
      vm.seleccionarFormato(FormatoExportacion.png);

      await vm.agregarRutas([imagenB.path]);

      expect(vm.formato, FormatoExportacion.pdf);
    });

    test('con varias páginas JPG y PNG dejan de estar disponibles', () async {
      await vm.iniciar();
      await vm.agregarRutas([imagenB.path]);

      expect(vm.formatoDisponible(FormatoExportacion.jpg), isFalse);
      expect(vm.formatoDisponible(FormatoExportacion.png), isFalse);
      expect(vm.formatoDisponible(FormatoExportacion.pdf), isTrue);

      vm.seleccionarFormato(FormatoExportacion.png);
      expect(vm.formato, FormatoExportacion.pdf);
    });

    test('el filtro es independiente en cada página', () async {
      await vm.iniciar();
      await vm.seleccionarFiltro(FiltroImagen.blancoNegro);

      await vm.agregarRutas([imagenB.path]); // página 2 con filtro por defecto
      expect(vm.filtro, FiltroImagen.colorOptimizado);

      await vm.irPagina(0);
      expect(vm.filtro, FiltroImagen.blancoNegro);
    });

    test('navegar no recalcula una página ya cargada', () async {
      await vm.iniciar();
      await vm.agregarRutas([imagenB.path]);
      final antes = procesamiento.filtrosAplicados;

      await vm.irPagina(0);
      await vm.irPagina(1);

      expect(procesamiento.filtrosAplicados, antes);
    });

    test('exportar un documento de varias páginas usa todas en PDF', () async {
      await vm.iniciar();
      await vm.agregarRutas([imagenB.path]);

      final doc = await vm.exportar();

      expect(doc, isNotNull);
      expect(doc!.paginas, 2);
      expect(doc.formato, FormatoExportacion.pdf);
    });

    test('una página que no se pudo cargar impide exportar', () async {
      await vm.iniciar();
      await vm.agregarRutas(['${temporal.path}/no-existe.jpg']);

      expect(vm.vista, isNull);
      expect(await vm.exportar(), isNull);
    });

    test('una página ilegible se puede quitar y entonces se exporta', () async {
      await vm.iniciar();
      await vm.agregarRutas(['${temporal.path}/no-existe.jpg']);

      await vm.quitarPagina();

      expect(vm.totalPaginas, 1);
      expect(vm.error, isNull);
      expect(vm.rutaActual, imagenA.path);
      expect((await vm.exportar())?.paginas, 1);
    });

    test('la única página no se puede quitar', () async {
      await vm.iniciar();
      await vm.quitarPagina();
      expect(vm.totalPaginas, 1);
    });

    test('reintentar recupera una página que falló', () async {
      final ruta = '${temporal.path}/tardia.jpg';
      final tardia = crear(ruta);
      await tardia.iniciar();
      expect(tardia.error, isNotNull);

      File(ruta).writeAsBytesSync([8]);
      await tardia.reintentarPagina();

      expect(tardia.error, isNull);
      expect(tardia.vista, [8, FiltroImagen.colorOptimizado.index]);
      tardia.dispose();
    });

    test('si falla al exportar se muestra la página culpable', () async {
      final ruta = '${temporal.path}/desaparece.jpg';
      File(ruta).writeAsBytesSync([9]);
      final editor = EditorViewModel(
        rutas: [imagenA.path, ruta],
        exportarDocumento: ExportarDocumento(
          repositorio: FakeDocumentoRepository(),
          almacenamiento: FakeFileStorageService(),
          imagen: procesamiento,
          pdf: FakePdfExportService(),
        ),
        procesamiento: procesamiento,
      );
      await editor.iniciar();
      File(ruta).deleteSync();

      expect(await editor.exportar(), isNull);
      expect(editor.paginaActual, 1);
      expect(editor.error, 'NO SE PUDO CARGAR LA IMAGEN');
      editor.dispose();
    });

    test(
      'las páginas lejanas se liberan sin perder filtro ni ajustes',
      () async {
        final pdf = FakePdfExportService();
        final editor = EditorViewModel(
          rutas: List.filled(6, imagenA.path),
          exportarDocumento: ExportarDocumento(
            repositorio: FakeDocumentoRepository(),
            almacenamiento: FakeFileStorageService(),
            imagen: procesamiento,
            pdf: pdf,
          ),
          procesamiento: procesamiento,
        );
        await editor.iniciar();
        await editor.seleccionarFiltro(FiltroImagen.pixelArt);
        await editor.ajustar(1.2, 1.1);
        final esperada = [1, 2, 3, FiltroImagen.pixelArt.index, 0xBB];
        expect(editor.vista, esperada);
        for (var i = 1; i < 6; i++) {
          await editor.irPagina(i);
        }

        // Exportar recalcula la página liberada con su filtro y sus ajustes.
        expect((await editor.exportar())?.paginas, 6);
        expect(pdf.paginasRecibidas.first, [...esperada, 0xAA]);

        final antes = procesamiento.filtrosAplicados;
        await editor.irPagina(0);
        expect(procesamiento.filtrosAplicados, antes + 1);
        expect(editor.vista, esperada);
        expect(editor.brillo, 1.2);
        editor.dispose();
      },
    );
  });
}
