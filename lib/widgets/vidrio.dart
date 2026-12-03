import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../tema.dart';

/// Cristal: desenfoque + blanco 62% + borde blanco 70% + sombra suave.
class Vidrio extends StatelessWidget {
  const Vidrio({
    super.key,
    required this.child,
    this.radio = const BorderRadius.all(Radius.circular(20)),
    this.padding,
  });

  final Widget child;
  final BorderRadius radio;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radio,
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x1A111418), blurRadius: 30, offset: Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: radio,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Paleta.vidrio,
              borderRadius: radio,
              border: Border.all(color: Paleta.vidrioBorde),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class BotonVidrio extends StatelessWidget {
  const BotonVidrio({super.key, required this.icono, required this.etiqueta, required this.onTap});

  final IconData icono;
  final String etiqueta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: etiqueta,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Vidrio(
          radio: BorderRadius.circular(22),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icono, size: 22, color: Paleta.texto),
          ),
        ),
      ),
    );
  }
}

/// Barra de acción flotante de cristal.
class BarraAccion extends StatelessWidget {
  const BarraAccion({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Vidrio(
      radio: BorderRadius.circular(24),
      padding: const EdgeInsets.all(8),
      child: child,
    );
  }
}
