import 'package:flutter/material.dart';
import 'package:pixel_pvr/core/theme/pixel_colors.dart';

import 'pixel_box.dart';

/// Botón flotante con forma de botón de consola (ícono de gamepad).
class PixelFab extends StatefulWidget {
  const PixelFab({
    super.key,
    required this.onPressed,
    this.icon = Icons.photo_camera,
    this.label = 'Escanear documento',
    this.color = PixelColors.magenta,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String label;
  final Color color;

  @override
  State<PixelFab> createState() => _PixelFabState();
}

class _PixelFabState extends State<PixelFab> {
  bool _abajo = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _abajo = true),
        onTapUp: (_) => setState(() => _abajo = false),
        onTapCancel: () => setState(() => _abajo = false),
        onTap: widget.onPressed,
        child: Transform.translate(
          offset: _abajo ? const Offset(4, 4) : Offset.zero,
          child: PixelBox(
            color: widget.color,
            pixel: 6,
            shadow: _abajo ? 2 : 6,
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: 52,
              height: 52,
              child: Center(
                child: Icon(widget.icon, size: 34, color: Colors.black),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
