import 'package:flutter/material.dart';
import 'package:pixel_pvr/core/theme/pixel_colors.dart';
import 'package:pixel_pvr/core/theme/pixel_theme.dart';
import 'package:pixel_pvr/core/widgets/pixel_box.dart';

/// Campo para filtrar el vault por nombre.
class BuscadorDocumentos extends StatefulWidget {
  const BuscadorDocumentos({
    super.key,
    required this.consulta,
    required this.onBuscar,
  });

  final String consulta;
  final ValueChanged<String> onBuscar;

  @override
  State<BuscadorDocumentos> createState() => _BuscadorDocumentosState();
}

class _BuscadorDocumentosState extends State<BuscadorDocumentos> {
  late final _controlador = TextEditingController(text: widget.consulta);

  @override
  void didUpdateWidget(BuscadorDocumentos anterior) {
    super.didUpdateWidget(anterior);
    // La consulta también se vacía desde fuera, al recargar el vault.
    if (widget.consulta != _controlador.text) {
      _controlador.text = widget.consulta;
    }
  }

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PixelBox(
      color: PixelColors.superficieAlta,
      pixel: 2,
      shadow: 0,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: TextField(
        controller: _controlador,
        onChanged: widget.onBuscar,
        // Sin esto el teclado reaparece al cerrar el menú de un documento.
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        textInputAction: TextInputAction.search,
        style: PixelTheme.cuerpo(size: 22),
        cursorColor: PixelColors.cian,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: 'Buscar por nombre...',
          hintStyle: const TextStyle(color: PixelColors.textoSuave),
          icon: const Icon(Icons.search, color: PixelColors.cian),
          suffixIcon: widget.consulta.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Borrar busqueda',
                  icon: const Icon(Icons.close, color: PixelColors.textoSuave),
                  onPressed: () => widget.onBuscar(''),
                ),
        ),
      ),
    );
  }
}
