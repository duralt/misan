import 'package:flutter/material.dart';

import 'iconos.dart';

/// Miniatura dibujada de una captura de transferencia (56×72).
class MiniaturaCaptura extends StatelessWidget {
  const MiniaturaCaptura({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: IconoMS(IconoMiSan.comprobante, tam: 28, color: c.onSurfaceVariant),
      ),
    );
  }
}
