import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:pixel_pvr/core/utils/formatters.dart';

/// Archivo elegido por el usuario, ya cargado en memoria.
class ArchivoElegido {
  const ArchivoElegido({required this.nombre, required this.bytes});

  final String nombre;
  final Uint8List bytes;
}

/// Único punto de contacto con `file_picker`.
class ArchivosService {
  const ArchivosService();

  Future<bool> guardar({
    required String nombre,
    required Uint8List bytes,
    required String extension,
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: '${nombreDeArchivo(nombre)}.$extension',
      bytes: bytes,
      mimeType: extension == 'pdf'
          ? 'application/pdf'
          : extension == 'jpg'
          ? 'image/jpeg'
          : 'image/png',
      dialogTitle: 'Guardar en el dispositivo',
    );
    return uri != null;
  }

  /// Devuelve `null` si el usuario cancela la selección.
  Future<ArchivoElegido?> elegir({
    required List<String> extensiones,
    required String titulo,
  }) async {
    final archivo = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensiones,
      dialogTitle: titulo,
    );
    if (archivo == null) return null;
    return ArchivoElegido(
      nombre: archivo.name,
      bytes: await archivo.readAsBytes(),
    );
  }
}
