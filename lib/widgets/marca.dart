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
  const MarcaMiSan({super.key, this.tam = 44, this.navidad = false, this.avance, this.giro});

  final double tam;

  /// Dibuja un gorrito de Santa en la esquina superior derecha.
  final bool navidad;

  /// De 0 a 1: los asientos aparecen uno a uno. Nulo los muestra todos (el splash lo anima).
  final Animation<double>? avance;

  /// De 0 a 1, una vuelta: los asientos giran como un cargador (ver [CargandoRonda]).
  final Animation<double>? giro;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MiSan',
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: tam,
          height: tam,
          child: CustomPaint(painter: _PintorMarca(tam, navidad, avance, giro, context.col)),
        ),
      ),
    );
  }
}

class _PintorMarca extends CustomPainter {
  _PintorMarca(this.tam, this.navidad, this.avance, this.giro, this.col)
      : super(repaint: Listenable.merge(<Listenable?>[avance, giro]));

  final double tam;
  final bool navidad;
  final Animation<double>? avance;
  final Animation<double>? giro;
  final ColoresMiSan col;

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
      Paint()..color = col.marcaCuadro,
    );
    const double radioRonda = 58;
    const double lado = 26;
    final Paint lleno = Paint()..color = col.marcaLleno;
    final Paint acento = Paint()..color = col.marcaAcento;
    final Paint contorno = Paint()
      ..color = col.marcaVacio
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final double t = avance?.value ?? 1;
    if (giro != null) {
      _giro(canvas, radioRonda, lado);
      if (navidad) _gorrito(canvas);
      canvas.restore();
      return;
    }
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

  /// Cargador: una «cabeza» de acento avanza un asiento cada 100 ms en el sentido del reloj;
  /// detrás van llenos los últimos 4 con opacidad 1, 0.75, 0.5 y 0.25. El resto, solo borde.
  void _giro(Canvas canvas, double radioRonda, double lado) {
    final int cabeza = (giro!.value * 10).floor() % 10;
    const List<double> estela = <double>[1, 0.75, 0.5, 0.25];
    final Paint contorno = Paint()
      ..color = col.marcaVacio
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    for (int i = 0; i < 10; i++) {
      final double a = -math.pi / 2 + i * 2 * math.pi / 10;
      final Offset c = Offset(96 + radioRonda * math.cos(a), 96 + radioRonda * math.sin(a));
      final RRect asiento = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: lado, height: lado),
        const Radius.circular(6),
      );
      final int d = (cabeza - i) % 10;
      if (d == 0) {
        canvas.drawRRect(asiento, Paint()..color = col.marcaAcento);
      } else if (d <= 4) {
        canvas.drawRRect(
            asiento, Paint()..color = col.marcaLleno.withAlpha((estela[d - 1] * 255).round()));
      } else {
        canvas.drawRRect(asiento.deflate(2.5), contorno);
      }
    }
  }

  /// Gorrito de Santa puesto sobre la esquina superior derecha del cuadro (rejilla de 192).
  /// Se pinta por fuera del cuadro, sin recortarse. Geometría en fracciones del lado `s`.
  void _gorrito(Canvas canvas) {
    const double s = 192;
    final Color carmin = col.gorroCuerpo;
    final HSLColor hsl = HSLColor.fromColor(carmin);
    final Color sombra = hsl.withLightness((hsl.lightness * 0.75).clamp(0.0, 1.0)).toColor();
    final Color blanco = col.gorroBorde;
    // Copa: sale del ala hacia arriba y se dobla hacia la derecha.
    final Path copa = Path()
      ..moveTo(0.72 * s, 0.03 * s)
      ..cubicTo(0.72 * s, -0.20 * s, 0.85 * s, -0.26 * s, 0.97 * s, -0.19 * s)
      ..quadraticBezierTo(1.03 * s, -0.14 * s, 1.02 * s, -0.06 * s)
      ..quadraticBezierTo(1.04 * s, 0.03 * s, 1.035 * s, 0.125 * s)
      ..close();
    canvas.drawPath(copa, Paint()..color = carmin);
    // Borde fino (1.2 dp): rojo sobre rojo, el borde claro separa el gorro del fondo.
    canvas.drawPath(
      copa,
      Paint()
        ..color = blanco
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * 192 / tam
        ..strokeJoin = StrokeJoin.round,
    );
    // Ala blanca de 0.46s x 0.11s centrada en (0.86s, 0.12s), girada 22° con el reloj.
    canvas.save();
    canvas.translate(0.86 * s, 0.12 * s);
    canvas.rotate(22 * math.pi / 180);
    // Pliegue justo sobre el borde del ala.
    canvas.drawRect(
        const Rect.fromLTRB(-0.17 * s, -0.085 * s, 0.17 * s, -0.05 * s), Paint()..color = sombra);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 0.46 * s, height: 0.11 * s),
        const Radius.circular(0.055 * s),
      ),
      Paint()..color = blanco,
    );
    canvas.restore();
    // Pompón (puede quedar fuera del cuadro).
    canvas.drawCircle(const Offset(1.02 * s, -0.06 * s), 0.06 * s, Paint()..color = blanco);
  }

  @override
  bool shouldRepaint(covariant _PintorMarca viejo) =>
      viejo.tam != tam || viejo.navidad != navidad || viejo.giro != giro || viejo.col != col;
}
