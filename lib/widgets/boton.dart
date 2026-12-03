import 'package:flutter/material.dart';
import '../tema.dart';

class Boton extends StatelessWidget {
  const Boton({
    super.key,
    required this.texto,
    required this.onTap,
    this.primario = true,
    this.icono,
    this.alto = 48,
    this.compacto = false,
  });

  final String texto;
  final VoidCallback? onTap;
  final bool primario;
  final IconData? icono;
  final double alto;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    final Color fondo = primario ? Paleta.esmeralda : const Color(0xCCFFFFFF);
    final Color fg = primario ? Colors.white : Paleta.texto;
    final Widget t = Text(texto, maxLines: 1, style: Estilos.boton.copyWith(color: fg));
    final Widget cuerpo = compacto ? t : Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: t));
    return Semantics(
      button: true,
      label: texto,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: alto,
          padding: EdgeInsets.symmetric(horizontal: compacto ? 14 : 12),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(14),
            border: primario ? null : Border.all(color: Paleta.separador),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icono != null) ...<Widget>[
                Icon(icono, size: 20, color: fg),
                const SizedBox(width: 8),
              ],
              cuerpo,
            ],
          ),
        ),
      ),
    );
  }
}
