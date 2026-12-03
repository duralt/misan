import 'package:flutter/material.dart';

import '../tema.dart';

/// Círculo neutro con las iniciales. Un solo tinte para todos.
class Iniciales extends StatelessWidget {
  const Iniciales(this.texto, {super.key, this.tam = 36});

  final String texto;
  final double tam;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: tam,
        height: tam,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.surfaceContainerHigh, shape: BoxShape.circle),
        child: Text(
          texto,
          style: TextStyle(
            fontFamily: familiaLetra,
            fontSize: tam >= 56 ? 18 : 13,
            fontWeight: FontWeight.w600,
            color: c.onSurface,
          ),
        ),
      ),
    );
  }
}
