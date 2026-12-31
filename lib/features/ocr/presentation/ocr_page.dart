import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pixel_pvr/core/services/archivos_service.dart';
import 'package:pixel_pvr/core/widgets/pixel_button.dart';
import 'package:pixel_pvr/features/annotate/data/services/fuente_documento_service.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/fuente_documento.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/pagina_documento.dart';
import 'package:pixel_pvr/features/annotate/domain/usecases/exportar_documento_anotado.dart';
import 'package:pixel_pvr/features/ocr/data/ocr_service.dart';
import 'package:pixel_pvr/features/vault/presentation/viewmodels/vault_viewmodel.dart';

class OcrPage extends StatefulWidget {
  const OcrPage({super.key});

  @override
  State<OcrPage> createState() => _OcrPageState();
}

class _OcrPageState extends State<OcrPage> {
  final _ocr = OcrService();
  List<PaginaDocumento> _originales = [];
  List<PaginaDocumento> _paginas = [];
  final _bloques = <List<TextoDetectado>>[];
  final _cambios = <Map<int, String>>[];
  int _actual = 0;
  bool _ocupado = false;
  String _estado = '';
  String _nombre = '';
  bool _pendiente = false;

  @override
  void dispose() {
    for (final pagina in _originales) {
      pagina.liberar();
    }
    super.dispose();
  }

  void _mensaje(String mensaje) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(mensaje)));
    }
  }

  Future<void> _abrir(FuenteDocumento fuente) async {
    final servicio = context.read<FuenteDocumentoService>();
    setState(() {
      _ocupado = true;
      _estado = 'Preparando documento...';
    });
    var paginas = <PaginaDocumento>[];
    var entregadas = false;
    try {
      final bytes = fuente.bytes ?? await File(fuente.ruta!).readAsBytes();
      paginas = fuente.formato == FormatoEntrada.pdf
          ? await servicio.desdePdf(bytes)
          : await servicio.desdeImagen(bytes);
      if (paginas.isEmpty) throw StateError('El documento no contiene páginas');
      final bloques = <List<TextoDetectado>>[];
      for (var i = 0; i < paginas.length; i++) {
        if (!mounted) return;
        setState(
          () => _estado = 'Detectando texto: ${i + 1}/${paginas.length}',
        );
        bloques.add(await _ocr.detectar(paginas[i]));
      }
      if (!mounted) return;
      setState(() {
        _originales = paginas;
        _paginas = List.of(paginas);
        _bloques.clear();
        _bloques.addAll(bloques);
        _cambios.clear();
        _cambios.addAll([for (final _ in paginas) <int, String>{}]);
        _actual = 0;
        _nombre = fuente.nombre;
        _pendiente = false;
      });
      entregadas = true;
    } catch (e) {
      _mensaje('No se pudo reconocer el documento: $e');
    } finally {
      if (!entregadas) {
        for (final pagina in paginas) {
          pagina.liberar();
        }
      }
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _importar() async {
    try {
      final archivo = await context.read<ArchivosService>().elegir(
        extensiones: ['pdf', 'png', 'jpg', 'jpeg'],
        titulo: 'Extraer y editar texto',
      );
      if (archivo == null || !mounted) return;
      await _abrir(
        FuenteDocumento.deBytes(
          nombre: archivo.nombre,
          formato: FuenteDocumento.formatoDeNombre(archivo.nombre),
          bytes: archivo.bytes,
        ),
      );
    } catch (e) {
      _mensaje('No se pudo abrir el archivo: $e');
    }
  }

  Future<void> _editar(int indice) async {
    final controller = TextEditingController(
      text: _cambios[_actual][indice] ?? _bloques[_actual][indice].texto,
    );
    final texto = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Editar texto'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 6,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    // El campo se desmonta al terminar la animación del diálogo.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (texto == null || !mounted) return;
    setState(() {
      _ocupado = true;
      _estado = 'Aplicando texto...';
    });
    try {
      final cambios = Map<int, String>.of(_cambios[_actual]);
      if (texto == _bloques[_actual][indice].texto) {
        cambios.remove(indice);
      } else {
        cambios[indice] = texto;
      }
      final pagina = await _ocr.aplicar(
        _originales[_actual],
        _bloques[_actual],
        cambios,
      );
      if (!mounted) return;
      setState(() {
        _cambios[_actual] = cambios;
        _paginas[_actual] = pagina;
        _pendiente = true;
      });
    } catch (e) {
      _mensaje('No se pudo aplicar el texto: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _guardar() async {
    final exportar = context.read<ExportarDocumentoAnotado>();
    final vault = context.read<VaultViewModel>();
    setState(() {
      _ocupado = true;
      _estado = 'Guardando PDF...';
    });
    try {
      await exportar(
        paginas: _paginas,
        anotaciones: [],
        nombre: '${_nombre.replaceFirst(RegExp(r'\.[^.]+$'), '')}_editado',
      );
      await vault.cargar();
      if (mounted) setState(() => _pendiente = false);
      _mensaje('PDF editado guardado en el vault');
    } catch (e) {
      _mensaje('No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final documentos = context.watch<VaultViewModel>().documentos;
    return PopScope(
      canPop: !_ocupado && !_pendiente,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _ocupado) return;
        final salir = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('¿Salir sin guardar?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Continuar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Descartar'),
              ),
            ],
          ),
        );
        if (salir == true && mounted) {
          setState(() => _pendiente = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('EDITAR TEXTO')),
        body: SafeArea(
          child: _ocupado
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(_estado),
                    ],
                  ),
                )
              : _paginas.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Abre un PDF o una imagen para detectar y editar su texto.',
                    ),
                    const SizedBox(height: 16),
                    PixelButton(
                      label: 'ABRIR ARCHIVO',
                      icon: Icons.upload_file,
                      onPressed: _importar,
                    ),
                    const SizedBox(height: 24),
                    const Text('DOCUMENTOS DEL VAULT'),
                    for (final doc in documentos)
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(doc.nombre),
                        onTap: () => _abrir(
                          FuenteDocumento.deRuta(
                            nombre: doc.nombre,
                            ruta: doc.rutaArchivo,
                            formato: FuenteDocumento.formatoDeNombre(
                              doc.rutaArchivo,
                            ),
                          ),
                        ),
                      ),
                  ],
                )
              : Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Toca un bloque para editarlo. El reemplazo usa fondo blanco y letra ajustada al espacio. Se guarda una copia PDF.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Expanded(
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 6,
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: _paginas[_actual].relacionAspecto,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final pagina = _paginas[_actual];
                                return Stack(
                                  children: [
                                    Positioned.fill(
                                      child: Image.memory(
                                        pagina.png,
                                        fit: BoxFit.fill,
                                        gaplessPlayback: true,
                                      ),
                                    ),
                                    for (
                                      var i = 0;
                                      i < _bloques[_actual].length;
                                      i++
                                    )
                                      Positioned(
                                        left:
                                            _bloques[_actual][i].zona.left /
                                            pagina.ancho *
                                            constraints.maxWidth,
                                        top:
                                            _bloques[_actual][i].zona.top /
                                            pagina.alto *
                                            constraints.maxHeight,
                                        width:
                                            _bloques[_actual][i].zona.width /
                                            pagina.ancho *
                                            constraints.maxWidth,
                                        height:
                                            _bloques[_actual][i].zona.height /
                                            pagina.alto *
                                            constraints.maxHeight,
                                        child: Semantics(
                                          button: true,
                                          label:
                                              'Editar ${_cambios[_actual][i] ?? _bloques[_actual][i].texto}',
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => _editar(i),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                border: Border.all(
                                                  color: Colors.blueAccent
                                                      .withValues(alpha: 0.6),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_bloques[_actual].isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('No se detectó texto en esta página.'),
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          onPressed: _actual > 0
                              ? () => setState(() => _actual--)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text('${_actual + 1} / ${_paginas.length}'),
                        IconButton(
                          onPressed: _actual + 1 < _paginas.length
                              ? () => setState(() => _actual++)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                        IconButton(
                          tooltip: 'Copiar texto de la página',
                          onPressed: _bloques[_actual].isEmpty
                              ? null
                              : () async {
                                  await Clipboard.setData(
                                    ClipboardData(
                                      text: [
                                        for (
                                          var i = 0;
                                          i < _bloques[_actual].length;
                                          i++
                                        )
                                          _cambios[_actual][i] ??
                                              _bloques[_actual][i].texto,
                                      ].join('\n'),
                                    ),
                                  );
                                  _mensaje('Texto copiado');
                                },
                          icon: const Icon(Icons.copy),
                        ),
                        IconButton(
                          tooltip: 'Restaurar página',
                          onPressed: _cambios[_actual].isEmpty
                              ? null
                              : () => setState(() {
                                  _cambios[_actual].clear();
                                  _paginas[_actual] = _originales[_actual];
                                  _pendiente = true;
                                }),
                          icon: const Icon(Icons.undo),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: PixelButton(
                        label: 'GUARDAR PDF',
                        icon: Icons.save,
                        onPressed: _guardar,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
