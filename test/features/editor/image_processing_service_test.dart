import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pixel_pvr/features/editor/data/services/image_processing_service.dart';

void main() {
  test(
    'ajusta brillo sin modificar la imagen base y permite restablecer',
    () async {
      final base = img.Image(width: 2, height: 2);
      img.fill(base, color: img.ColorRgb8(80, 100, 120));
      final bytes = Uint8List.fromList(img.encodePng(base));
      final servicio = ImageProcessingService();
      final ajustada = img.decodePng(await servicio.ajustar(bytes, 1.5, 1))!;
      final original = img.decodePng(await servicio.ajustar(bytes, 1, 1))!;
      expect(ajustada.getPixel(0, 0).r, greaterThan(original.getPixel(0, 0).r));
      expect(original.getPixel(0, 0).r, 80);
      expect(img.decodePng(bytes)!.getPixel(0, 0).r, 80);
    },
  );
}
