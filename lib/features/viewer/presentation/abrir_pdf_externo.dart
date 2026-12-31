import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/fuente_documento.dart';
import 'package:pixel_pvr/features/viewer/presentation/visor_pdf_page.dart';

/// Conecta los intent de Android con el navegador, incluso en un arranque frio.
class AbrirPdfExterno extends StatefulWidget {
  const AbrirPdfExterno({
    super.key,
    required this.navigatorKey,
    required this.child,
  });
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<AbrirPdfExterno> createState() => _AbrirPdfExternoState();
}

class _AbrirPdfExternoState extends State<AbrirPdfExterno> {
  static const _channel = MethodChannel('pixelpdf/pdf');
  bool _leyendo = false;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pdfAvailable') await _recibir();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _recibir());
  }

  Future<void> _recibir() async {
    if (_leyendo || !mounted) return;
    _leyendo = true;
    try {
      while (mounted) {
        Map<dynamic, dynamic>? archivo;
        try {
          archivo = await _channel.invokeMapMethod<dynamic, dynamic>(
            'takePendingPdf',
          );
        } on MissingPluginException {
          break; // Las otras plataformas usan el selector interno.
        } on PlatformException catch (e) {
          if (!mounted) break;
          final context = widget.navigatorKey.currentContext;
          if (context != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(e.message ?? 'No se pudo abrir el PDF.')),
            );
          }
          continue;
        }
        if (archivo == null || !mounted) break;
        final nombre = archivo['nombre'] as String;
        final ruta = archivo['ruta'] as String;
        widget.navigatorKey.currentState
            ?.push(
              MaterialPageRoute<void>(
                builder: (_) => VisorPdfPage(
                  fuente: FuenteDocumento.deRuta(
                    nombre: nombre,
                    formato: FormatoEntrada.pdf,
                    ruta: ruta,
                  ),
                ),
              ),
            )
            .whenComplete(() => _borrarCopia(ruta));
      }
    } finally {
      _leyendo = false;
    }
  }

  /// Android deja una copia temporal del PDF; sobra al cerrar el visor.
  void _borrarCopia(String ruta) {
    try {
      File(ruta).deleteSync();
    } on FileSystemException {
      // Android limpia los restos antiguos la próxima vez que se abra un PDF.
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
