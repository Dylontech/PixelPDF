import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/fuente_documento.dart';
import 'package:pixel_pvr/features/annotate/presentation/pages/anotar_page.dart';
import 'package:pixel_pvr/features/viewer/data/lector_pdf.dart';

class VisorPdfPage extends StatefulWidget {
  const VisorPdfPage({super.key, required this.fuente, this.lector});
  final FuenteDocumento fuente;
  final LectorPdf? lector;

  @override
  State<VisorPdfPage> createState() => _VisorPdfPageState();
}

class _VisorPdfPageState extends State<VisorPdfPage> {
  late final LectorPdf _lector = widget.lector ?? LectorPdf();
  Uint8List? _bytes;
  Uint8List? _imagen;
  List<({int ancho, int alto})> _tamanos = [];
  int _indice = 0;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  Future<void> _abrir() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      _bytes =
          widget.fuente.bytes ?? await File(widget.fuente.ruta!).readAsBytes();
      _tamanos = await _lector.medir(_bytes!);
      if (!mounted) return;
      await _mostrar(0);
    } catch (_) {
      if (mounted) {
        setState(() {
          _cargando = false;
          _error =
              'No se pudo abrir el PDF. Puede estar dañado, protegido con '
              'contraseña o ya no estar disponible.';
        });
      }
    }
  }

  Future<void> _mostrar(int indice) async {
    setState(() {
      _cargando = true;
      _error = null;
      _imagen = null;
    });
    try {
      final imagen = await _lector.pagina(_bytes!, indice, _tamanos[indice]);
      if (!mounted) return;
      setState(() {
        _imagen = imagen;
        _indice = indice;
        _cargando = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _cargando = false;
          _error = 'No se pudo mostrar esta pagina.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.fuente.nombre),
      actions: [
        IconButton(
          tooltip: 'Firmar o anotar',
          icon: const Icon(Icons.draw),
          onPressed: _cargando || _error != null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AnotarPage(fuente: widget.fuente),
                  ),
                ),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: _abrir,
                            child: const Text('REINTENTAR'),
                          ),
                        ],
                      ),
                    ),
                  )
                : InteractiveViewer(
                    key: ValueKey(_indice),
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: Image.memory(
                        _imagen!,
                        fit: BoxFit.contain,
                        color: Colors.white,
                        colorBlendMode: BlendMode.dstOver,
                      ),
                    ),
                  ),
          ),
          if (_tamanos.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Pagina anterior',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _cargando || _indice == 0
                      ? null
                      : () => _mostrar(_indice - 1),
                ),
                Text('${_indice + 1} / ${_tamanos.length}'),
                IconButton(
                  tooltip: 'Pagina siguiente',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _cargando || _indice == _tamanos.length - 1
                      ? null
                      : () => _mostrar(_indice + 1),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}
