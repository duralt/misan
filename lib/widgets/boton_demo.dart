import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../tema.dart';

/// Botón de demostración: borde punteado y el texto «Demo: …». No es parte del producto.
class BotonDemo extends StatelessWidget {
  const BotonDemo({super.key, required this.texto, required this.alTocar});

  final String texto;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: alTocar,
        borderRadius: BorderRadius.circular(8),
        child: CustomPaint(
          painter: _PintorPunteado(context.col.contorno),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                child: Text(
                  texto,
                  style: t.textTheme.labelLarge!.copyWith(color: t.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PintorPunteado extends CustomPainter {
  const _PintorPunteado(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final Path path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5),
        const Radius.circular(8),
      ));
    for (final PathMetric m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 3), trazo);
        d += 6;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorPunteado viejo) => viejo.color != color;
}
