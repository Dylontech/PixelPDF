import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/pagina_documento.dart';

class TextoDetectado {
  const TextoDetectado({required this.texto, required this.zona});
  final String texto;
  final Rect zona;
}

class OcrService {
  Future<List<TextoDetectado>> detectar(PaginaDocumento pagina) async {
    final carpeta = await Directory(
      (await getTemporaryDirectory()).path,
    ).createTemp('pixel_ocr_');
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final archivo = await File(
        '${carpeta.path}/pagina.png',
      ).writeAsBytes(pagina.png);
      final resultado = await recognizer.processImage(
        InputImage.fromFilePath(archivo.path),
      );
      final limites = Rect.fromLTWH(
        0,
        0,
        pagina.ancho.toDouble(),
        pagina.alto.toDouble(),
      );
      return [
        for (final bloque in resultado.blocks)
          for (final linea in bloque.lines)
            if (!linea.boundingBox.intersect(limites).isEmpty)
              TextoDetectado(
                texto: linea.text,
                zona: linea.boundingBox.intersect(limites),
              ),
      ];
    } finally {
      await recognizer.close();
      await carpeta.delete(recursive: true);
    }
  }

  /// Genera la misma página que se muestra en la vista previa y se exporta.
  Future<PaginaDocumento> aplicar(
    PaginaDocumento pagina,
    List<TextoDetectado> bloques,
    Map<int, String> cambios,
  ) async {
    if (cambios.isEmpty) return pagina;
    final codec = await ui.instantiateImageCodec(pagina.png);
    final frame = await codec.getNextFrame();
    codec.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(frame.image, Offset.zero, Paint());
    for (final cambio in cambios.entries) {
      final zona = bloques[cambio.key].zona;
      canvas.drawRect(zona, Paint()..color = Colors.white);
      final painter = TextPainter(textDirection: TextDirection.ltr);
      var size = zona.height;
      do {
        painter.text = TextSpan(
          text: cambio.value,
          style: TextStyle(color: Colors.black, fontSize: size, height: 1),
        );
        painter.layout(maxWidth: zona.width);
        if (painter.height <= zona.height || size <= 1) break;
        size -= 0.5;
      } while (true);
      canvas.save();
      canvas.clipRect(zona);
      painter.paint(canvas, zona.topLeft);
      canvas.restore();
      painter.dispose();
    }
    final picture = recorder.endRecording();
    final imagen = await picture.toImage(pagina.ancho, pagina.alto);
    final bytes = await imagen.toByteData(format: ui.ImageByteFormat.png);
    imagen.dispose();
    picture.dispose();
    frame.image.dispose();
    return PaginaDocumento(
      png: bytes!.buffer.asUint8List(),
      ancho: pagina.ancho,
      alto: pagina.alto,
      anchoPt: pagina.anchoPt,
    );
  }
}
