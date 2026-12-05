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

  /// Gorrito de Santa: la geometría del dibujo de referencia (caja de 200 × 200), puesta sobre la
  /// esquina superior derecha y girada 14°. Sobresale por arriba y por la derecha: no se recorta.
  /// Sin contorno alrededor del cono; el doblez es el rojo del gorro oscurecido un 20 %.
  void _gorrito(Canvas canvas) {
    final Color carmin = col.gorroCuerpo;
    final HSLColor hsl = HSLColor.fromColor(carmin);
    final Color doblez = hsl.withLightness((hsl.lightness * 0.8).clamp(0.0, 1.0)).toColor();
    canvas.save();
    // La rejilla de la marca es de 192; el dibujo del gorro, de 200.
    canvas.scale(192 / 200);
    canvas.translate(104, -50);
    canvas.translate(50, 60);
    canvas.rotate(14 * math.pi / 180);
    canvas.translate(-50, -60);
    final Path cono = Path()
      ..moveTo(12, 62)
      ..cubicTo(12, 28, 34, 4, 60, 6)
      ..cubicTo(86, 8, 104, 30, 108, 62)
      ..cubicTo(100, 50, 90, 44, 80, 44)
      ..cubicTo(82, 50, 82, 56, 82, 62)
      ..close();
    canvas.drawPath(cono, Paint()..color = carmin);
    final Path pliegue = Path()
      ..moveTo(80, 44)
      ..cubicTo(90, 44, 100, 50, 108, 62)
      ..cubicTo(106, 46, 100, 34, 92, 26)
      ..cubicTo(90, 32, 86, 38, 80, 44)
      ..close();
    canvas.drawPath(pliegue, Paint()..color = doblez);
    final Paint blanco = Paint()..color = col.gorroBorde;
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 56, 94, 24), const Radius.circular(12)),
      blanco,
    );
    canvas.drawCircle(const Offset(110, 68), 12, blanco);
    // El borde y el pompón son blancos: sobre una superficie clara (la pantalla de carga) llevan un
    // contorno fino del color de contorno del tema para que se vean.
    final Paint linea = Paint()
      ..color = col.contorno
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 56, 94, 24), const Radius.circular(12)),
      linea,
    );
    canvas.drawCircle(const Offset(110, 68), 12, linea);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PintorMarca viejo) =>
      viejo.tam != tam || viejo.navidad != navidad || viejo.giro != giro || viejo.col != col;
}
