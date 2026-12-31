import 'package:flutter/material.dart';
import 'package:pixel_pvr/core/services/archivos_service.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:pixel_pvr/core/services/compartir_service.dart';
import 'package:pixel_pvr/core/theme/pixel_colors.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/core/utils/formatters.dart';
import 'package:pixel_pvr/core/widgets/confirmar_salida.dart';
import 'package:pixel_pvr/core/widgets/pixel_box.dart';
import 'package:pixel_pvr/core/widgets/pixel_button.dart';
import 'package:pixel_pvr/core/widgets/pixel_dialog.dart';
import 'package:pixel_pvr/features/editor/data/services/image_processing_service.dart';
import 'package:pixel_pvr/features/editor/presentation/viewmodels/editor_viewmodel.dart';
import 'package:pixel_pvr/features/export/domain/usecases/exportar_documento.dart';
import 'package:pixel_pvr/features/scanner/data/services/escaner_service.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:provider/provider.dart';

class EditorPage extends StatelessWidget {
  const EditorPage({super.key, required this.rutasImagen, this.leerArchivo});

  /// Rutas de las páginas escaneadas, en orden. Siempre al menos una.
  final List<String> rutasImagen;

  /// Permite sustituir la lectura del disco (pruebas de UI).
  final LecturaArchivo? leerArchivo;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<EditorViewModel>(
      create: (c) => EditorViewModel(
        rutas: rutasImagen,
        exportarDocumento: c.read<ExportarDocumento>(),
        procesamiento: c.read<ImageProcessingService>(),
        leerArchivo: leerArchivo,
      )..iniciar(),
      child: const _EditorView(),
    );
  }
}

class _EditorView extends StatelessWidget {
  const _EditorView();

  Future<void> _recortar(BuildContext context, EditorViewModel vm) async {
    final recortado = await ImageCropper().cropImage(
      sourcePath: vm.rutaActual,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'AJUSTAR RECORTE',
          toolbarColor: PixelColors.fondo,
          toolbarWidgetColor: PixelColors.cian,
          backgroundColor: PixelColors.fondo,
          activeControlsWidgetColor: PixelColors.magenta,
          cropFrameColor: PixelColors.cian,
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: 'AJUSTAR RECORTE', aspectRatioLockEnabled: false),
      ],
    );
    // Al recortar, la imagen base cambia y hay que recalcular los filtros.
    if (recortado != null) await vm.cargarDesdeRuta(recortado.path);
  }

  /// Vuelve a abrir el escáner y agrega las nuevas páginas al final.
  Future<void> _agregar(BuildContext context, EditorViewModel vm) async {
    final messenger = ScaffoldMessenger.of(context);
    final escaner = context.read<EscanerService>();
    try {
      final nuevas = await escaner.capturar();
      if (nuevas == null || nuevas.isEmpty) return; // el usuario canceló
      await vm.agregarRutas(nuevas);
    } on EscanerExcepcion catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.permisoDenegado
                ? 'PERMISO DE CAMARA DENEGADO\nActivalo en Ajustes > Apps > '
                      'PixelPDF > Permisos'
                : 'NO SE PUDO ABRIR LA CAMARA\n${e.mensaje}',
          ),
        ),
      );
    } catch (e) {
      // El motivo real del fallo, no un mensaje genérico.
      messenger.showSnackBar(
        SnackBar(content: Text('NO SE PUDO ABRIR LA CAMARA\n$e')),
      );
    }
  }

  Future<void> _guardar(BuildContext context, EditorViewModel vm) async {
    final destino = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('GUARDAR EN'),
        content: const Text(
          'Elige donde guardar el archivo en el formato seleccionado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('VAULT'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('DISPOSITIVO'),
          ),
        ],
      ),
    );
    if (destino == null || !context.mounted) return;
    if (destino) {
      final archivos = context.read<ArchivosService>();
      final resultado = await vm.guardarDispositivo(
        (bytes, formato) => archivos.guardar(
          nombre: nombreAutomatico(DateTime.now()),
          bytes: bytes,
          extension: formato.extension,
        ),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resultado == true
                ? 'ARCHIVO GUARDADO EN EL DISPOSITIVO'
                : resultado == false
                ? 'GUARDADO CANCELADO'
                : vm.error ?? 'NO SE PUDO GUARDAR',
          ),
        ),
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final compartir = context.read<CompartirService>();
    final origen = origenDeCompartir(context);

    final doc = await vm.exportar();
    if (doc == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(vm.error ?? 'NO SE PUDO GUARDAR')),
      );
      return;
    }
    if (!context.mounted) return;

    await mostrarPixelDialogo(
      context,
      titulo: 'LEVEL CLEAR!',
      colorTitulo: PixelColors.verde,
      mensaje:
          'Guardado como ${doc.formato.etiqueta}\n${doc.nombre}\n${formatearTamano(doc.tamanoBytes)}',
      acciones: [
        PixelButton(
          label: 'COMPARTIR',
          icon: Icons.share,
          color: PixelColors.cian,
          onPressed: () => compartir.compartirArchivo(
            ruta: doc.rutaArchivo,
            nombre: doc.nombre,
            origen: origen,
          ),
        ),
        PixelButton(
          label: 'OK',
          color: PixelColors.verde,
          onPressed: () {
            Navigator.of(context).pop(); // cierra el diálogo
            navigator.pop(); // vuelve al vault
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EditorViewModel>();
    final ocupado = vm.procesando || vm.exportando;

    return ConfirmarSalida(
      cambiosSinGuardar: vm.cambiosSinGuardar,
      guardando: vm.exportando,
      child: Scaffold(
        appBar: AppBar(title: const Text('EDITOR')),
        body: SafeArea(
          child: Column(
            children: [
              // Vista previa
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: PixelBox(
                      color: Colors.black,
                      padding: const EdgeInsets.all(6),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (vm.vista != null)
                            InteractiveViewer(
                              maxScale: 5,
                              child: Image.memory(
                                vm.vista!,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                filterQuality:
                                    vm.filtro == FiltroImagen.pixelArt
                                    ? FilterQuality.none
                                    : FilterQuality.medium,
                              ),
                            ),
                          if (vm.error != null && vm.vista == null)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    vm.error!,
                                    textAlign: TextAlign.center,
                                    style: PixelTheme.titulo(
                                      size: 10,
                                      color: PixelColors.rojo,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      PixelButton(
                                        label: 'REINTENTAR',
                                        icon: Icons.refresh,
                                        onPressed: ocupado
                                            ? null
                                            : vm.reintentarPagina,
                                      ),
                                      if (vm.esMultipagina)
                                        PixelButton(
                                          label: 'QUITAR PAGINA',
                                          icon: Icons.delete,
                                          color: PixelColors.rojo,
                                          onPressed: ocupado
                                              ? null
                                              : vm.quitarPagina,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          if (ocupado)
                            Positioned.fill(
                              child: ColoredBox(
                                color: Colors.black54,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const CircularProgressIndicator(),
                                    const SizedBox(height: 12),
                                    Text(
                                      vm.exportando
                                          ? 'GUARDANDO...'
                                          : 'CARGANDO...',
                                      style: PixelTheme.titulo(
                                        size: 10,
                                        color: PixelColors.cian,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Navegación entre páginas: solo tiene sentido con varias.
              if (vm.esMultipagina)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Pagina anterior',
                        icon: const Icon(Icons.chevron_left),
                        color: PixelColors.cian,
                        onPressed: ocupado || !vm.hayAnterior
                            ? null
                            : () => vm.irPagina(vm.paginaActual - 1),
                      ),
                      Text(
                        'PAGINA ${vm.paginaActual + 1}/${vm.totalPaginas}',
                        style: PixelTheme.titulo(
                          size: 9,
                          color: PixelColors.amarillo,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Pagina siguiente',
                        icon: const Icon(Icons.chevron_right),
                        color: PixelColors.cian,
                        onPressed: ocupado || !vm.haySiguiente
                            ? null
                            : () => vm.irPagina(vm.paginaActual + 1),
                      ),
                    ],
                  ),
                ),

              // Filtros
              _Seccion(
                titulo: 'FILTRO',
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in FiltroImagen.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: _PixelChip(
                            label: f.etiqueta,
                            seleccionado: vm.filtro == f,
                            onTap: ocupado
                                ? null
                                : () => vm.seleccionarFiltro(f),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              TextButton.icon(
                icon: const Icon(Icons.tune),
                label: const Text('EDITAR FILTRO'),
                onPressed: ocupado || vm.vista == null
                    ? null
                    : () async {
                        var brillo = vm.brillo;
                        var contraste = vm.contraste;
                        final aplicar = await showDialog<bool>(
                          context: context,
                          builder: (c) => StatefulBuilder(
                            builder: (c, actualizar) => AlertDialog(
                              title: const Text('AJUSTAR FILTRO'),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('Brillo: ${(brillo * 100).round()}%'),
                                  Slider(
                                    value: brillo,
                                    min: 0.5,
                                    max: 1.5,
                                    divisions: 20,
                                    onChanged: (v) =>
                                        actualizar(() => brillo = v),
                                  ),
                                  Text(
                                    'Contraste: ${(contraste * 100).round()}%',
                                  ),
                                  Slider(
                                    value: contraste,
                                    min: 0.5,
                                    max: 2,
                                    divisions: 30,
                                    onChanged: (v) =>
                                        actualizar(() => contraste = v),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => actualizar(() {
                                    brillo = 1;
                                    contraste = 1;
                                  }),
                                  child: const Text('RESTABLECER'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: const Text('CANCELAR'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text('APLICAR'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (aplicar == true && context.mounted) {
                          await vm.ajustar(brillo, contraste);
                          if (context.mounted && vm.error != null) {
                            ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(vm.error!)));
                          }
                        }
                      },
              ),

              // Formato
              _Seccion(
                titulo: 'FORMATO',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (final f in FormatoExportacion.values)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: _PixelChip(
                                label: f.etiqueta,
                                seleccionado: vm.formato == f,
                                // Con varias páginas, JPG/PNG no pueden
                                // contenerlas todas: solo PDF está disponible.
                                onTap: ocupado || !vm.formatoDisponible(f)
                                    ? null
                                    : () => vm.seleccionarFormato(f),
                                expandido: true,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (vm.esMultipagina) ...[
                      const SizedBox(height: 6),
                      Text(
                        'VARIAS PAGINAS: SOLO PDF',
                        style: PixelTheme.titulo(
                          size: 8,
                          color: PixelColors.textoSuave,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Acciones
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  children: [
                    PixelButton(
                      label: 'AGREGAR ESCANEOS',
                      icon: Icons.add_a_photo,
                      color: PixelColors.cian,
                      expanded: true,
                      onPressed: ocupado ? null : () => _agregar(context, vm),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: PixelButton(
                            label: 'RECORTAR',
                            icon: Icons.crop,
                            color: PixelColors.amarillo,
                            expanded: true,
                            onPressed: ocupado
                                ? null
                                : () => _recortar(context, vm),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PixelButton(
                            label: 'GUARDAR',
                            icon: Icons.save,
                            color: PixelColors.magenta,
                            expanded: true,
                            onPressed: ocupado || vm.vista == null
                                ? null
                                : () => _guardar(context, vm),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.child});

  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: PixelTheme.titulo(size: 8, color: PixelColors.textoSuave),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _PixelChip extends StatelessWidget {
  const _PixelChip({
    required this.label,
    required this.seleccionado,
    required this.onTap,
    this.expandido = false,
  });

  final String label;
  final bool seleccionado;
  final VoidCallback? onTap;
  final bool expandido;

  @override
  Widget build(BuildContext context) {
    final fondo = seleccionado ? PixelColors.cian : PixelColors.superficie;
    final texto = seleccionado ? Colors.black : PixelColors.texto;

    return Semantics(
      button: true,
      selected: seleccionado,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: PixelBox(
          color: fondo,
          pixel: 3,
          shadow: seleccionado ? 0 : 3,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: expandido
              ? Center(
                  child: Text(
                    label,
                    style: PixelTheme.titulo(size: 9, color: texto),
                  ),
                )
              : Text(label, style: PixelTheme.titulo(size: 9, color: texto)),
        ),
      ),
    );
  }
}
