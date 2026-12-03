import 'dart:math' as math;
import 'package:flutter/material.dart';

class AnilloProgreso extends StatelessWidget {
  const AnilloProgreso({
    super.key,
    required this.valor,
    required this.tam,
    required this.grosor,
    required this.colorPista,
    required this.colorBarra,
    this.child,
  });

  final double valor;
  final double tam;
  final double grosor;
  final Color colorPista;
  final Color colorBarra;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: tam,
      height: tam,
      child: CustomPaint(
        painter: _PintorAnillo(valor, grosor, colorPista, colorBarra),
        child: Center(child: child),
      ),
    );
  }
}

class _PintorAnillo extends CustomPainter {
  _PintorAnillo(this.valor, this.grosor, this.colorPista, this.colorBarra);

  final double valor;
  final double grosor;
  final Color colorPista;
  final Color colorBarra;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = (size.shortestSide - grosor) / 2;
    final Paint p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..color = colorPista;
    canvas.drawCircle(c, r, p);
    p.color = colorBarra;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * valor, false, p);
  }

  @override
  bool shouldRepaint(covariant _PintorAnillo old) =>
      old.valor != valor ||
      old.grosor != grosor ||
      old.colorPista != colorPista ||
      old.colorBarra != colorBarra;
}
