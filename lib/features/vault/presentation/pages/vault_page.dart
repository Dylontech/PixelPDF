import 'package:pixel_pvr/features/viewer/presentation/visor_pdf_page.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pixel_pvr/core/pixel_assets.dart';
import 'package:pixel_pvr/core/services/archivos_service.dart';
import 'package:pixel_pvr/core/services/compartir_service.dart';
import 'package:pixel_pvr/core/theme/pixel_colors.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/core/utils/formatters.dart';
import 'package:pixel_pvr/core/widgets/pixel_box.dart';
import 'package:pixel_pvr/core/widgets/pixel_button.dart';
import 'package:pixel_pvr/core/widgets/pixel_dialog.dart';
import 'package:pixel_pvr/core/widgets/pixel_fab.dart';
import 'package:pixel_pvr/features/about/presentation/pages/acerca_de_page.dart';
import 'package:pixel_pvr/features/annotate/domain/entities/fuente_documento.dart';
import 'package:pixel_pvr/features/annotate/presentation/pages/anotar_page.dart';
import 'package:pixel_pvr/features/editor/presentation/pages/editor_page.dart';
import 'package:pixel_pvr/features/scanner/data/services/escaner_service.dart';
import 'package:pixel_pvr/features/settings/presentation/pages/ajustes_page.dart';
import 'package:pixel_pvr/features/vault/domain/entities/documento_escaneado.dart';
import 'package:pixel_pvr/features/vault/presentation/viewmodels/vault_viewmodel.dart';
import 'package:pixel_pvr/features/vault/presentation/widgets/buscador_documentos.dart';
import 'package:pixel_pvr/features/vault/presentation/widgets/dialogo_renombrar.dart';
import 'package:provider/provider.dart';
import 'package:pixel_pvr/features/ocr/presentation/ocr_page.dart';

class VaultPage extends StatelessWidget {
  const VaultPage({super.key});

  Future<void> _verPdf(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final archivo = await context.read<ArchivosService>().elegir(
        extensiones: ['pdf'],
        titulo: 'Abrir un PDF',
      );
      if (archivo == null || !navigator.mounted) return;
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => VisorPdfPage(
            fuente: FuenteDocumento.deBytes(
              nombre: archivo.nombre,
              formato: FormatoEntrada.pdf,
              bytes: archivo.bytes,
            ),
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('NO SE PUDO ABRIR EL ARCHIVO')),
      );
    }
  }

  /// Elige un PDF del teléfono y abre la pantalla de firma y texto.
  Future<void> _firmarPdf(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final archivos = context.read<ArchivosService>();

    try {
      final archivo = await archivos.elegir(
        extensiones: ['pdf'],
        titulo: 'Elige un PDF para firmar',
      );
      if (archivo == null) return; // el usuario canceló

      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => AnotarPage(
            fuente: FuenteDocumento.deBytes(
              nombre: archivo.nombre,
              formato: FormatoEntrada.pdf,
              bytes: archivo.bytes,
            ),
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('NO SE PUDO ABRIR EL SELECTOR DE ARCHIVOS\n$e')),
      );
    }
  }

  /// Menú de la cabecera: lo que no cabe en la pantalla del vault.
  Future<void> _abrirMenuPrincipal(BuildContext context) async {
    await mostrarPixelDialogo(
      context,
      titulo: 'MENU',
      colorTitulo: PixelColors.cian,
      mensaje:
          'Abre o firma un PDF del telefono, revisa los ajustes o la informacion de '
          'la app.',
      acciones: [
        PixelButton(
          label: 'ABRIR PDF',
          icon: Icons.picture_as_pdf,
          color: PixelColors.cian,
          onPressed: () {
            Navigator.of(context).pop();
            _verPdf(context);
          },
        ),
        PixelButton(
          label: 'FIRMAR UN PDF',
          icon: Icons.draw,
          color: PixelColors.verde,
          onPressed: () {
            Navigator.of(context).pop();
            _firmarPdf(context);
          },
        ),
        PixelButton(
          label: 'AJUSTES',
          icon: Icons.settings,
          color: PixelColors.amarillo,
          onPressed: () {
            final navigator = Navigator.of(context);
            navigator.pop();
            navigator.push(
              MaterialPageRoute<void>(builder: (_) => const AjustesPage()),
            );
          },
        ),
        PixelButton(
          label: 'ACERCA DE',
          icon: Icons.info_outline,
          color: PixelColors.cian,
          onPressed: () {
            final navigator = Navigator.of(context);
            navigator.pop();
            navigator.push(
              MaterialPageRoute<void>(builder: (_) => const AcercaDePage()),
            );
          },
        ),
        PixelButton(
          label: 'CERRAR',
          color: PixelColors.superficieAlta,
          textColor: PixelColors.texto,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Future<void> _escanear(BuildContext context) async {
    // Se capturan antes del await: el context puede haberse desmontado cuando
    // el escáner nativo devuelve el control.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final escaner = context.read<EscanerService>();
    final vault = context.read<VaultViewModel>();

    try {
      final rutas = await escaner.capturar();
      if (rutas == null || rutas.isEmpty) return; // el usuario canceló
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => EditorPage(rutasImagen: rutas)),
      );
      await vault.cargar();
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
      // Se muestra el motivo real: un mensaje genérico deja el fallo
      // indiagnosticable (ni el usuario ni yo podemos saber qué pasó).
      messenger.showSnackBar(
        SnackBar(content: Text('NO SE PUDO ABRIR LA CAMARA\n$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VaultViewModel>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('PIXEL VAULT'),
        // El logo provisional, pequeño, siempre visible en la cabecera.
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Image.asset(
            PixelAssets.logo,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu),
            onPressed: () => _abrirMenuPrincipal(context),
          ),
        ],
      ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Extraer y editar texto',
            child: PixelFab(
              icon: Icons.document_scanner_outlined,
              label: 'Extraer y editar texto',
              color: PixelColors.cian,
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => const OcrPage())),
            ),
          ),
          const SizedBox(width: 16),
          PixelFab(onPressed: () => _escanear(context)),
        ],
      ),
      body: SafeArea(
        child: vm.cargando
            ? const Center(child: CircularProgressIndicator())
            : vm.error != null
            ? _MensajeError(mensaje: vm.error!)
            : vm.documentos.isEmpty
            ? const _EstadoVacio()
            : const _ListaDocumentos(),
      ),
    );
  }
}

class _ListaDocumentos extends StatelessWidget {
  const _ListaDocumentos();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VaultViewModel>();
    final visibles = vm.visibles;
    final total = vm.documentos.length;

    // Todo se desplaza junto: con el teclado abierto en horizontal, una
    // cabecera fija no dejaría sitio para los resultados.
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      visibles.length == total
                          ? 'DOCS x$total'
                          : 'DOCS ${visibles.length}/$total',
                      style: PixelTheme.titulo(
                        size: 10,
                        color: PixelColors.amarillo,
                      ),
                    ),
                    Text(
                      'HI-SCORE: ${total * 100}',
                      style: PixelTheme.cuerpo(
                        size: 20,
                        color: PixelColors.verde,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                BuscadorDocumentos(consulta: vm.consulta, onBuscar: vm.buscar),
              ],
            ),
          ),
        ),
        if (visibles.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.all(32),
            sliver: SliverToBoxAdapter(
              child: Text(
                'Ningun documento coincide con la busqueda.',
                textAlign: TextAlign.center,
                style: PixelTheme.cuerpo(size: 22),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 0.72,
              ),
              itemCount: visibles.length,
              itemBuilder: (_, i) => _TarjetaDocumento(doc: visibles[i]),
            ),
          ),
      ],
    );
  }
}

class _MensajeError extends StatelessWidget {
  const _MensajeError({required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: PixelBox(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'GAME OVER',
                style: PixelTheme.titulo(size: 14, color: PixelColors.rojo),
              ),
              const SizedBox(height: 12),
              Text(
                mensaje,
                textAlign: TextAlign.center,
                style: PixelTheme.cuerpo(size: 20),
              ),
              const SizedBox(height: 16),
              PixelButton(
                label: 'REINTENTAR',
                icon: Icons.refresh,
                onPressed: () => context.read<VaultViewModel>().cargar(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EstadoVacio extends StatelessWidget {
  const _EstadoVacio();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: PixelBox(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'INSERT COIN',
                style: PixelTheme.titulo(size: 14, color: PixelColors.amarillo),
              ),
              const SizedBox(height: 16),
              // Logo provisional: al ser un JPG con fondo blanco se enmarca
              // como una "pegatina" sobre el panel oscuro.
              PixelBox(
                color: PixelColors.superficieAlta,
                pixel: 3,
                shadow: 3,
                padding: const EdgeInsets.all(6),
                child: Image.asset(
                  PixelAssets.logo,
                  width: 88,
                  height: 88,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tu vault esta vacio.\nPulsa el boton de abajo para\nescanear tu primer documento.',
                textAlign: TextAlign.center,
                style: PixelTheme.cuerpo(size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TarjetaDocumento extends StatelessWidget {
  const _TarjetaDocumento({required this.doc});

  final DocumentoEscaneado doc;

  Future<void> _abrirMenu(BuildContext context) async {
    final vault = context.read<VaultViewModel>();
    final compartir = context.read<CompartirService>();
    final origen = origenDeCompartir(context);

    await mostrarPixelDialogo(
      context,
      titulo: 'OPCIONES',
      colorTitulo: PixelColors.cian,
      mensaje:
          '${doc.nombre}\n'
          '${doc.formato.etiqueta} · ${formatearTamano(doc.tamanoBytes)}'
          '${doc.paginas > 1 ? ' · ${doc.paginas} PAG' : ''}',
      acciones: [
        if (doc.formato == FormatoExportacion.pdf)
          PixelButton(
            label: 'VER PDF',
            icon: Icons.picture_as_pdf,
            color: PixelColors.cian,
            onPressed: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              navigator.push(
                MaterialPageRoute<void>(
                  builder: (_) => VisorPdfPage(
                    fuente: FuenteDocumento.deRuta(
                      nombre: doc.nombre,
                      ruta: doc.rutaArchivo,
                      formato: FormatoEntrada.pdf,
                    ),
                  ),
                ),
              );
            },
          ),
        PixelButton(
          label: 'ANOTAR',
          icon: Icons.draw,
          color: PixelColors.verde,
          onPressed: () async {
            final navigator = Navigator.of(context);
            navigator.pop();
            await navigator.push(
              MaterialPageRoute<void>(
                builder: (_) => AnotarPage(
                  fuente: FuenteDocumento.deRuta(
                    nombre: doc.nombre,
                    ruta: doc.rutaArchivo,
                    formato: doc.formato == FormatoExportacion.pdf
                        ? FormatoEntrada.pdf
                        : FormatoEntrada.imagen,
                  ),
                ),
              ),
            );
          },
        ),
        PixelButton(
          label: 'RENOMBRAR',
          icon: Icons.edit,
          color: PixelColors.amarillo,
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            Navigator.of(context).pop();
            final nombre = await mostrarDialogoRenombrar(context, doc.nombre);
            if (nombre == null) return;
            try {
              await vault.renombrar(doc, nombre);
            } catch (_) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('NO SE PUDO RENOMBRAR EL DOCUMENTO'),
                ),
              );
            }
          },
        ),
        PixelButton(
          label: 'GUARDAR EN DISPOSITIVO',
          icon: Icons.download,
          color: PixelColors.amarillo,
          onPressed: () async {
            final archivos = context.read<ArchivosService>();
            final messenger = ScaffoldMessenger.of(context);
            Navigator.of(context).pop();
            try {
              final guardado = await archivos.guardar(
                nombre: doc.nombre,
                bytes: await File(doc.rutaArchivo).readAsBytes(),
                extension: doc.formato.extension,
              );
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    guardado
                        ? 'ARCHIVO GUARDADO EN EL DISPOSITIVO'
                        : 'GUARDADO CANCELADO',
                  ),
                ),
              );
            } catch (_) {
              messenger.showSnackBar(
                const SnackBar(content: Text('NO SE PUDO GUARDAR EL ARCHIVO')),
              );
            }
          },
        ),
        PixelButton(
          label: 'COMPARTIR',
          icon: Icons.share,
          color: PixelColors.cian,
          onPressed: () async {
            Navigator.of(context).pop();
            await compartir.compartirArchivo(
              ruta: doc.rutaArchivo,
              nombre: doc.nombre,
              origen: origen,
            );
          },
        ),
        PixelButton(
          label: 'BORRAR',
          icon: Icons.delete,
          color: PixelColors.rojo,
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            Navigator.of(context).pop();
            final borrar = await confirmarPixelDialogo(
              context,
              titulo: 'BORRAR DOCUMENTO?',
              mensaje: '${doc.nombre}\nEsta accion no se puede deshacer.',
              confirmar: 'BORRAR',
            );
            if (!borrar) return;
            try {
              await vault.eliminar(doc);
            } catch (_) {
              messenger.showSnackBar(
                const SnackBar(content: Text('NO SE PUDO BORRAR EL DOCUMENTO')),
              );
            }
          },
        ),
        PixelButton(
          label: 'CERRAR',
          color: PixelColors.superficieAlta,
          textColor: PixelColors.texto,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = switch (doc.formato) {
      FormatoExportacion.pdf => PixelColors.magenta,
      FormatoExportacion.jpg => PixelColors.amarillo,
      FormatoExportacion.png => PixelColors.verde,
    };

    return GestureDetector(
      onTap: () => _abrirMenu(context),
      child: PixelBox(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                color: Colors.black,
                child: Image.file(
                  File(doc.rutaMiniatura),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.none,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image,
                    color: PixelColors.textoSuave,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              doc.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: PixelTheme.titulo(size: 8),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  color: color,
                  child: Text(
                    doc.formato.etiqueta,
                    style: PixelTheme.cuerpo(size: 16, color: Colors.black),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    formatearFecha(doc.creadoEn).split(' ').first,
                    overflow: TextOverflow.ellipsis,
                    style: PixelTheme.cuerpo(
                      size: 16,
                      color: PixelColors.textoSuave,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
