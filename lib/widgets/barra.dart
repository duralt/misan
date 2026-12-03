import 'package:flutter/material.dart';

/// Barra inferior de acciones sobre papel alto, con raya arriba.
class BarraInferior extends StatelessWidget {
  const BarraInferior({super.key, required this.hijos});

  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Material(
      color: c.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.outlineVariant))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: hijos,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
