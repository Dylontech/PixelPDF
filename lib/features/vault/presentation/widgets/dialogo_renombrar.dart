import 'package:flutter/material.dart';
import 'package:pixel_pvr/core/theme/pixel_colors.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/core/widgets/pixel_box.dart';
import 'package:pixel_pvr/core/widgets/pixel_button.dart';

/// Pide un nombre nuevo. Devuelve `null` si el usuario cancela.
Future<String?> mostrarDialogoRenombrar(BuildContext context, String actual) =>
    showDialog<String>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _DialogoRenombrar(actual: actual),
    );

class _DialogoRenombrar extends StatefulWidget {
  const _DialogoRenombrar({required this.actual});

  final String actual;

  @override
  State<_DialogoRenombrar> createState() => _DialogoRenombrarState();
}

class _DialogoRenombrarState extends State<_DialogoRenombrar> {
  static const int _maxCaracteres = 80;

  // Empieza todo seleccionado: escribir sustituye el nombre automático.
  late final _controlador = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.actual,
      selection: TextSelection(
        baseOffset: 0,
        extentOffset: widget.actual.length,
      ),
    ),
  );

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_controlador.text.trim().isEmpty) return;
    Navigator.of(context).pop(_controlador.text);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: PixelBox(
        padding: const EdgeInsets.all(14),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'RENOMBRAR',
                style: PixelTheme.titulo(size: 12, color: PixelColors.amarillo),
              ),
              const SizedBox(height: 12),
              PixelBox(
                color: PixelColors.superficieAlta,
                pixel: 2,
                shadow: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: TextField(
                  controller: _controlador,
                  autofocus: true,
                  maxLength: _maxCaracteres,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _guardar(),
                  style: PixelTheme.cuerpo(size: 22),
                  cursorColor: PixelColors.cian,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                    hintText: 'Nombre del documento',
                    hintStyle: TextStyle(color: PixelColors.textoSuave),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  PixelButton(
                    label: 'CANCELAR',
                    color: PixelColors.superficieAlta,
                    textColor: PixelColors.texto,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _controlador,
                    builder: (_, valor, _) => PixelButton(
                      label: 'GUARDAR',
                      icon: Icons.check,
                      color: PixelColors.verde,
                      onPressed: valor.text.trim().isEmpty ? null : _guardar,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
