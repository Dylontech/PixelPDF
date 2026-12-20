import 'package:flutter/material.dart';
import 'package:pixel_pvr/core/app_info.dart';
import 'package:pixel_pvr/core/theme/pixel_colors.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/core/widgets/pixel_box.dart';
import 'package:pixel_pvr/core/widgets/pixel_button.dart';
import 'package:pixel_pvr/features/about/presentation/pages/acerca_de_page.dart';

/// Información de la app y ayuda para configurar la apertura de PDF.
class AjustesPage extends StatelessWidget {
  const AjustesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AJUSTES')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PixelBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'INFORMACION',
                      style: PixelTheme.titulo(
                        size: 11,
                        color: PixelColors.amarillo,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${AppInfo.nombre} v${AppInfo.version}',
                      style: PixelTheme.cuerpo(size: 22),
                    ),
                    const SizedBox(height: 14),
                    PixelButton(
                      label: 'ACERCA DE',
                      icon: Icons.info_outline,
                      color: PixelColors.magenta,
                      expanded: true,
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AcercaDePage(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PixelBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'VISOR PDF',
                      style: PixelTheme.titulo(
                        size: 11,
                        color: PixelColors.textoSuave,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'En Android, abre un PDF desde Archivos o Descargas, '
                      'elige PixelPDF y pulsa Siempre si el telefono ofrece '
                      'esa opcion.',
                      style: PixelTheme.cuerpo(size: 22),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Si ya se abre con otra app, borra sus valores predeterminados '
                      'en Ajustes del telefono > Aplicaciones y vuelve a abrir el PDF. '
                      'Tambien puedes usar ABRIR PDF en el menu del vault.',
                      style: PixelTheme.cuerpo(
                        size: 20,
                        color: PixelColors.textoSuave,
                      ),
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
