import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema.dart';

/// Verdad del 1 de diciembre al 6 de enero (Día de Reyes), con la fecha como parámetro.
bool esTemporadaNavidad(DateTime fecha) =>
    fecha.month == 12 || (fecha.month == 1 && fecha.day <= 6);

/// Si hoy es temporada navideña, la marca lleva gorrito.
bool get temporadaNavidad => esTemporadaNavidad(DateTime.now());

/// La marca de MiSan: el dibujo del ícono de la app. Un cuadro redondeado con la ronda
/// de 10 asientos (5 llenos, 1 de acento y 4 vacíos). Se dibuja sobre una rejilla de 192.
class MarcaMiSan extends StatelessWidget {
  const MarcaMiSan({super.key, this.tam = 44, this.navidad = false, this.avance});

  final double tam;

  /// Dibuja un gorrito de Santa en la esquina superior derecha.
  final bool navidad;

  /// De 0 a 1: los asientos aparecen uno a uno. Nulo los muestra todos (el splash lo anima).
  final Animation<double>? avance;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MiSan',
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: tam,
          height: tam,
          child: CustomPaint(painter: _PintorMarca(tam, navidad, avance)),
        ),
      ),
    );
  }
}

class _PintorMarca extends CustomPainter {
  _PintorMarca(this.tam, this.navidad, this.avance) : super(repaint: avance);

  final double tam;
  final bool navidad;
  final Animation<double>? avance;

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
    final double t = avance?.value ?? 1;
    for (int i = 0; i < 10; i++) {
      // Cada asiento aparece en su turno: crece desde el centro y se aclara.
      final double local = (t * 11 - i).clamp(0.0, 1.0).toDouble();
      if (local <= 0) continue;
      final double a = -math.pi / 2 + i * 2 * math.pi / 10;
      final Offset c = Offset(96 + radioRonda * math.cos(a), 96 + radioRonda * math.sin(a));
      final RRect asiento = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: lado * local, height: lado * local),
        const Radius.circular(6),
      );
      if (i < 5) {
        canvas.drawRRect(asiento, lleno);
      } else if (i == 5) {
        canvas.drawRRect(asiento, acento);
      } else {
        canvas.drawRRect(asiento.deflate(2.5 * local), contorno);
      }
    }
    if (navidad) _gorrito(canvas);
    canvas.restore();
  }

  /// Gorrito de Santa inclinado 20° sobre la esquina superior derecha (rejilla de 192).
  void _gorrito(Canvas canvas) {
    canvas.save();
    canvas.translate(166, 48);
    canvas.rotate(20 * math.pi / 180);
    canvas.scale(0.74, 0.74);
    const Color carmin = Color(0xFFA4243B);
    const Color sombra = Color(0xFF7E1B2E);
    const Color blanco = Color(0xFFFFFFFF);
    final Path cuerpo = Path()
      ..moveTo(-23, -6)
      ..quadraticBezierTo(-21, -33, 12, -39)
      ..quadraticBezierTo(27, -31, 23, -6)
      ..close();
    canvas.drawPath(cuerpo, Paint()..color = carmin);
    // Sombra fina en el pliegue, justo sobre el borde.
    canvas.drawRect(const Rect.fromLTRB(-22.5, -9, 22.5, -5), Paint()..color = sombra);
    // Borde blanco.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(-25, -8, 25, 6), const Radius.circular(7)),
      Paint()..color = blanco,
    );
    // Pompón.
    canvas.drawCircle(const Offset(12, -41), 7, Paint()..color = blanco);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PintorMarca viejo) =>
      viejo.tam != tam || viejo.navidad != navidad;
}
