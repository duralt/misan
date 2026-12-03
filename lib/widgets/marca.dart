import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema.dart';

/// La marca de MiSan: el dibujo del ícono de la app. Un cuadro redondeado con la ronda
/// de 10 asientos (5 llenos, 1 de acento y 4 vacíos). Se dibuja sobre una rejilla de 192.
class MarcaMiSan extends StatelessWidget {
  const MarcaMiSan({super.key, this.tam = 44});

  final double tam;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MiSan',
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: tam,
          height: tam,
          child: CustomPaint(painter: _PintorMarca(tam)),
        ),
      ),
    );
  }
}

class _PintorMarca extends CustomPainter {
  const _PintorMarca(this.tam);

  final double tam;

  @override
  void paint(Canvas canvas, Size size) {
    final double k = size.width / 192;
    canvas.save();
    canvas.scale(k, k);
    // Fondo: radio 10 dp en el tamaño final.
    final double radioFondo = 10 / k;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 192, 192),
        Radius.circular(radioFondo),
      ),
      Paint()..color = Paleta.marcaFondo,
    );
    const double radioRonda = 58;
    const double lado = 26;
    final Paint lleno = Paint()..color = Paleta.marcaAsiento;
    final Paint acento = Paint()..color = Paleta.marcaAcento;
    final Paint contorno = Paint()
      ..color = Paleta.marcaContorno
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    for (int i = 0; i < 10; i++) {
      final double a = -math.pi / 2 + i * 2 * math.pi / 10;
      final Offset c = Offset(96 + radioRonda * math.cos(a), 96 + radioRonda * math.sin(a));
      final RRect asiento = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: lado, height: lado),
        const Radius.circular(6),
      );
      if (i < 5) {
        canvas.drawRRect(asiento, lleno);
      } else if (i == 5) {
        canvas.drawRRect(asiento, acento);
      } else {
        canvas.drawRRect(asiento.deflate(2.5), contorno);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PintorMarca viejo) => viejo.tam != tam;
}
