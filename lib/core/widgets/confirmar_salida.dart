import 'package:flutter/material.dart';

import 'pixel_dialog.dart';

/// Pregunta antes de volver atrás si hay cambios sin guardar.
///
/// Solo intercepta el gesto o botón de volver: un `Navigator.pop()` explícito
/// (por ejemplo, el OK tras guardar) sale sin preguntar.
class ConfirmarSalida extends StatelessWidget {
  const ConfirmarSalida({
    super.key,
    required this.cambiosSinGuardar,
    required this.guardando,
    required this.child,
  });

  final bool cambiosSinGuardar;

  /// Mientras se guarda no se puede salir.
  final bool guardando;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !cambiosSinGuardar && !guardando,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || guardando) return;
        final salir = await confirmarPixelDialogo(
          context,
          titulo: 'SALIR SIN GUARDAR?',
          mensaje: 'Se perderan los cambios que no hayas guardado.',
          confirmar: 'DESCARTAR',
        );
        if (salir && context.mounted) Navigator.of(context).pop();
      },
      child: child,
    );
  }
}
