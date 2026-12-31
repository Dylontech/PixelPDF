import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/presentation/viewmodels/vault_viewmodel.dart';

import '../../soporte/fakes.dart';

void main() {
  DocumentoEscaneado doc(String nombre) => DocumentoEscaneado(
    id: nombre,
    nombre: nombre,
    creadoEn: DateTime(2026),
    rutaArchivo: '',
    rutaMiniatura: '',
    formato: FormatoExportacion.pdf,
    filtro: FiltroImagen.original,
    tamanoBytes: 1,
  );

  late VaultViewModel vm;
  List<String> nombres() => [for (final d in vm.visibles) d.nombre];

  setUp(() async {
    vm = VaultViewModel(
      FakeDocumentoRepository(
        iniciales: [doc('Nómina enero'), doc('Contrato'), doc('nomina MARZO')],
      ),
    );
    await vm.cargar();
  });

  tearDown(() => vm.dispose());

  test('sin consulta, o solo con espacios, se ven todos', () {
    expect(vm.visibles, hasLength(3));
    vm.buscar('   ');
    expect(vm.visibles, hasLength(3));
  });

  test('ignora acentos y mayúsculas y conserva el orden', () {
    vm.buscar('NOMINA');
    expect(nombres(), ['Nómina enero', 'nomina MARZO']);
  });

  test('exige todas las palabras, en cualquier orden', () {
    vm.buscar('ene nómina ');
    expect(nombres(), ['Nómina enero']);
  });

  test(
    'recargar vacía la búsqueda para no ocultar un documento nuevo',
    () async {
      vm.buscar('contrato');
      await vm.cargar();
      expect(vm.consulta, isEmpty);
      expect(vm.visibles, hasLength(3));
    },
  );
}
