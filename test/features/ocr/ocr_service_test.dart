import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pixel_pvr/features/annotate/domain/entities/pagina_documento.dart';
import 'package:pixel_pvr/features/ocr/data/ocr_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('reemplazar y borrar afecta solo la zona seleccionada', () async {
    final original = img.Image(width: 200, height: 100);
    img.fill(original, color: img.ColorRgb8(60, 70, 80));
    final pagina = PaginaDocumento(
      png: Uint8List.fromList(img.encodePng(original)),
      ancho: 200,
      alto: 100,
    );
    final servicio = OcrService();
    final bloques = [
      const TextoDetectado(
        texto: 'Original',
        zona: Rect.fromLTWH(20, 20, 120, 40),
      ),
    ];
    final borrado = await servicio.aplicar(pagina, bloques, {0: ''});
    final imagen = img.decodePng(borrado.png)!;
    expect(imagen.getPixel(30, 30).r, 255);
    expect(imagen.getPixel(0, 0).r, 60);
    expect(pagina.png, isNot(borrado.png));
    expect(await servicio.aplicar(pagina, bloques, {}), same(pagina));
    final editado = await servicio.aplicar(pagina, bloques, {
      0: 'Texto nuevo muy largo con acentos: edición',
    });
    expect(img.decodePng(editado.png)!.width, 200);
    expect(editado.png, isNot(borrado.png));
  });
}
