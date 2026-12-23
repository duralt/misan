import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema.dart';

/// Íconos propios de MiSan, dibujados sobre una rejilla de 24.
enum IconoMiSan {
  ronda,
  cuota,
  libreta,
  cambio,
  recordatorio,
  cuenta,
  comprobante,
  sorteo,
  candado,
  persona,
  ayuda,
  verificado,
  campana,
  huella,
  invitacion,
  documento,
  telefono,
  paleta,
  contrato,
  programado,
  gente,
  mundo,
}

class IconoMS extends StatelessWidget {
  const IconoMS(this.icono, {super.key, this.tam = 22, this.color});

  final IconoMiSan icono;
  final double tam;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color tinta = color ?? Theme.of(context).colorScheme.secondary;
    return SizedBox(
      width: tam,
      height: tam,
      child: CustomPaint(painter: _PintorIcono(icono, tinta)),
    );
  }
}

/// Cuadrito de 40 con el ícono en larimar hondo sobre larimar claro.
class CuadritoIcono extends StatelessWidget {
  const CuadritoIcono(this.icono, {super.key});

  final IconoMiSan icono;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: k.secundarioClaro,
          borderRadius: BorderRadius.circular(10),
        ),
        child: IconoMS(icono, tam: 22, color: k.sobreSecundarioClaro),
      ),
    );
  }
}

class _PintorIcono extends CustomPainter {
  _PintorIcono(this.icono, this.color);

  final IconoMiSan icono;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint lleno = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    RRect caja(double l, double t, double r, double b, double radio) =>
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radio));
    void linea(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), trazo);
    void punto(double x, double y, double r) => canvas.drawCircle(Offset(x, y), r, lleno);

    switch (icono) {
      case IconoMiSan.ronda:
        for (int i = 0; i < 6; i++) {
          final double a = -math.pi / 2 + i * math.pi / 3;
          final Offset c = Offset(12 + 7 * math.cos(a), 12 + 7 * math.sin(a));
          final RRect r = RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 3.6, height: 3.6),
            const Radius.circular(1),
          );
          if (i < 2) canvas.drawRRect(r, lleno);
          canvas.drawRRect(r, trazo);
        }
        break;
      case IconoMiSan.cuota:
        canvas.drawRRect(caja(3, 6, 21, 18, 2), trazo);
        canvas.drawCircle(const Offset(12, 12), 2.6, trazo);
        linea(5, 12, 6.5, 12);
        linea(17.5, 12, 19, 12);
        break;
      case IconoMiSan.libreta:
        canvas.drawRRect(caja(5, 3, 19, 21, 2), trazo);
        linea(8.5, 3, 8.5, 21);
        linea(11.5, 9, 16, 9);
        linea(11.5, 13, 16, 13);
        break;
      case IconoMiSan.cambio:
        final Path p = Path()
          ..moveTo(8, 19)
          ..lineTo(8, 5)
          ..moveTo(5, 8)
          ..lineTo(8, 5)
          ..lineTo(11, 8)
          ..moveTo(16, 5)
          ..lineTo(16, 19)
          ..moveTo(13, 16)
          ..lineTo(16, 19)
          ..lineTo(19, 16);
        canvas.drawPath(p, trazo);
        break;
      case IconoMiSan.recordatorio:
        final Path campana = Path()
          ..moveTo(6, 16)
          ..lineTo(6, 11)
          ..arcToPoint(const Offset(18, 11), radius: const Radius.circular(6), clockwise: true)
          ..lineTo(18, 16)
          ..lineTo(19.5, 18)
          ..lineTo(4.5, 18)
          ..close();
        canvas.drawPath(campana, trazo);
        final Path badajo = Path()
          ..moveTo(10, 20.5)
          ..arcToPoint(const Offset(14, 20.5), radius: const Radius.circular(2), clockwise: false);
        canvas.drawPath(badajo, trazo);
        punto(18.5, 5.5, 2);
        break;
      case IconoMiSan.cuenta:
        final RRect tarjeta = caja(10, 11, 21, 18, 1.5);
        canvas.save();
        // La libreta se recorta donde va la tarjeta, sin depender del fondo.
        final Path fuera = Path.combine(
          PathOperation.difference,
          Path()..addRect(const Rect.fromLTWH(-2, -2, 28, 28)),
          Path()..addRRect(tarjeta),
        );
        canvas.clipPath(fuera);
        canvas.drawRRect(caja(4, 4, 15, 20, 2), trazo);
        canvas.restore();
        canvas.drawRRect(tarjeta, trazo);
        linea(10, 13.5, 21, 13.5);
        break;
      case IconoMiSan.comprobante:
        final Path recibo = Path()
          ..moveTo(6, 3)
          ..lineTo(18, 3)
          ..lineTo(18, 21)
          ..lineTo(16, 19.5)
          ..lineTo(14, 21)
          ..lineTo(12, 19.5)
          ..lineTo(10, 21)
          ..lineTo(8, 19.5)
          ..lineTo(6, 21)
          ..close();
        canvas.drawPath(recibo, trazo);
        final Path cotejo = Path()
          ..moveTo(9, 11.5)
          ..lineTo(11, 13.5)
          ..lineTo(15, 9.5);
        canvas.drawPath(cotejo, trazo);
        break;
      case IconoMiSan.sorteo:
        final Path bolsa = Path()
          ..moveTo(7, 10)
          ..lineTo(17, 10)
          ..lineTo(19, 19)
          ..arcToPoint(const Offset(17, 21), radius: const Radius.circular(2), clockwise: true)
          ..lineTo(7, 21)
          ..arcToPoint(const Offset(5, 19), radius: const Radius.circular(2), clockwise: true)
          ..close();
        canvas.drawPath(bolsa, trazo);
        linea(9, 10, 8, 7);
        linea(15, 10, 16, 7);
        void papelito(double cx, double cy, double grados) {
          canvas.save();
          canvas.translate(cx, cy);
          canvas.rotate(grados * math.pi / 180);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: 3, height: 3.6),
              const Radius.circular(0.6),
            ),
            trazo,
          );
          canvas.restore();
        }
        papelito(10.5, 4.2, -15);
        papelito(14, 3.8, 12);
        break;
      case IconoMiSan.candado:
        canvas.drawRRect(caja(5, 11, 19, 21, 2), trazo);
        final Path asa = Path()
          ..moveTo(8, 11)
          ..lineTo(8, 8)
          ..arcToPoint(const Offset(16, 8), radius: const Radius.circular(4), clockwise: true)
          ..lineTo(16, 11);
        canvas.drawPath(asa, trazo);
        punto(12, 16, 1.2);
        break;
      case IconoMiSan.persona:
        canvas.drawCircle(const Offset(12, 8), 3.5, trazo);
        final Path hombros = Path()
          ..moveTo(5, 20)
          ..arcToPoint(const Offset(19, 20), radius: const Radius.circular(7), clockwise: true);
        canvas.drawPath(hombros, trazo);
        break;
      case IconoMiSan.mundo:
        canvas.drawCircle(const Offset(12, 12), 9, trazo);
        linea(3, 12, 21, 12);
        final Path meridiano = Path()
          ..moveTo(12, 3)
          ..cubicTo(17.2, 8, 17.2, 16, 12, 21)
          ..cubicTo(6.8, 16, 6.8, 8, 12, 3);
        canvas.drawPath(meridiano, trazo);
        break;
      case IconoMiSan.gente:
        // Dos personas: la de atrás, un poco arriba y a la derecha, se recorta donde pasa la de delante.
        final Path fueraGente = Path.combine(
          PathOperation.difference,
          Path()..addRect(const Rect.fromLTWH(-2, -2, 28, 28)),
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(9, 9), radius: 5.2))
            ..addRect(const Rect.fromLTWH(1, 14.5, 16, 8)),
        );
        canvas.save();
        canvas.clipPath(fueraGente);
        canvas.drawCircle(const Offset(15.5, 7.5), 3, trazo);
        final Path hombrosAtras = Path()
          ..moveTo(10.5, 19)
          ..arcToPoint(const Offset(21, 19), radius: const Radius.circular(5.5), clockwise: true);
        canvas.drawPath(hombrosAtras, trazo);
        canvas.restore();
        canvas.drawCircle(const Offset(9, 9), 3.2, trazo);
        final Path hombrosDelante = Path()
          ..moveTo(2.5, 20.5)
          ..arcToPoint(const Offset(15.5, 20.5), radius: const Radius.circular(6.5), clockwise: true);
        canvas.drawPath(hombrosDelante, trazo);
        break;
      case IconoMiSan.ayuda:
        canvas.drawCircle(const Offset(12, 12), 9, trazo);
        final Path signo = Path()
          ..moveTo(9.5, 9.5)
          ..arcToPoint(const Offset(13, 11.8), radius: const Radius.circular(2.6), clockwise: true)
          ..cubicTo(13, 12.8, 12.2, 13.2, 12, 13.8);
        canvas.drawPath(signo, trazo);
        punto(12, 16.8, 0.9);
        break;
      case IconoMiSan.verificado:
        final Path escudo = Path()
          ..moveTo(12, 3)
          ..lineTo(19, 6)
          ..lineTo(19, 11)
          ..cubicTo(19, 15.5, 16, 19, 12, 21)
          ..cubicTo(8, 19, 5, 15.5, 5, 11)
          ..lineTo(5, 6)
          ..close();
        canvas.drawPath(escudo, trazo);
        final Path cot = Path()
          ..moveTo(9, 12)
          ..lineTo(11, 14)
          ..lineTo(15, 10);
        canvas.drawPath(cot, trazo);
        break;
      case IconoMiSan.campana:
        final Path cuerpo = Path()
          ..moveTo(6, 16)
          ..lineTo(6, 11)
          ..arcToPoint(const Offset(18, 11), radius: const Radius.circular(6), clockwise: true)
          ..lineTo(18, 16)
          ..lineTo(19.5, 18)
          ..lineTo(4.5, 18)
          ..close();
        canvas.drawPath(cuerpo, trazo);
        final Path lengua = Path()
          ..moveTo(10, 20.5)
          ..arcToPoint(const Offset(14, 20.5), radius: const Radius.circular(2), clockwise: false);
        canvas.drawPath(lengua, trazo);
        linea(12, 3.5, 12, 5);
        break;
      case IconoMiSan.huella:
        // Tres cúpulas de crestas, cada una con sus dos patas.
        void cresta(double r, double cy, double pataIzq, double pataDer) {
          canvas.drawArc(
            Rect.fromCircle(center: Offset(12, cy), radius: r),
            math.pi,
            math.pi,
            false,
            trazo,
          );
          linea(12 - r, cy, 12 - r, cy + pataIzq);
          linea(12 + r, cy, 12 + r, cy + pataDer);
        }
        cresta(8, 11, 3, 1.5);
        cresta(5, 12, 5.5, 3.5);
        cresta(2, 13, 6, 3);
        break;
      case IconoMiSan.invitacion:
        // El sobre se recorta donde va el enlace, sin depender del fondo.
        final Path sobreFuera = Path.combine(
          PathOperation.difference,
          Path()..addRect(const Rect.fromLTWH(-2, -2, 28, 28)),
          Path()..addOval(Rect.fromCircle(center: const Offset(18, 17), radius: 5.2)),
        );
        canvas.save();
        canvas.clipPath(sobreFuera);
        canvas.drawRRect(caja(3, 5, 21, 18, 2), trazo);
        final Path solapa = Path()
          ..moveTo(3.5, 6.5)
          ..lineTo(12, 12.5)
          ..lineTo(20.5, 6.5);
        canvas.drawPath(solapa, trazo);
        canvas.restore();
        canvas.save();
        canvas.translate(18, 17);
        canvas.rotate(-math.pi / 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: const Offset(-2, 0), width: 5.2, height: 3.2),
            const Radius.circular(1.6),
          ),
          trazo,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: const Offset(2, 0), width: 5.2, height: 3.2),
            const Radius.circular(1.6),
          ),
          trazo,
        );
        canvas.restore();
        break;
      case IconoMiSan.documento:
        final Path hoja = Path()
          ..moveTo(6, 3)
          ..lineTo(14, 3)
          ..lineTo(19, 8)
          ..lineTo(19, 21)
          ..lineTo(6, 21)
          ..close();
        canvas.drawPath(hoja, trazo);
        final Path esquina = Path()
          ..moveTo(14, 3)
          ..lineTo(14, 8)
          ..lineTo(19, 8);
        canvas.drawPath(esquina, trazo);
        linea(9, 13, 16, 13);
        linea(9, 17, 16, 17);
        break;
      case IconoMiSan.telefono:
        canvas.drawRRect(caja(7, 2.5, 17, 21.5, 2.5), trazo);
        linea(10.5, 5.5, 13.5, 5.5);
        linea(11, 18.5, 13, 18.5);
        break;
      case IconoMiSan.paleta:
        // Paleta de pintor con el hueco del pulgar y tres gotas de color.
        final Path tabla = Path()
          ..moveTo(12, 3.5)
          ..cubicTo(6.5, 3.5, 3, 7.2, 3, 12)
          ..cubicTo(3, 17, 7, 20.5, 12, 20.5)
          ..cubicTo(14, 20.5, 14.6, 19, 14, 17.6)
          ..cubicTo(13.3, 16, 14.2, 14.8, 16, 14.8)
          ..lineTo(18, 14.8)
          ..cubicTo(19.8, 14.8, 21, 13.6, 21, 12)
          ..cubicTo(21, 7.2, 17.2, 3.5, 12, 3.5)
          ..close();
        canvas.drawPath(tabla, trazo);
        punto(8, 11, 1.3);
        punto(11.5, 7.8, 1.3);
        punto(16, 9, 1.3);
        break;
      case IconoMiSan.contrato:
        // Hoja con renglones y una firma abajo.
        canvas.drawRRect(caja(5, 3, 19, 21, 2), trazo);
        linea(8.5, 7.5, 15.5, 7.5);
        linea(8.5, 11, 15.5, 11);
        final Path firma = Path()
          ..moveTo(8.5, 17)
          ..cubicTo(9.5, 14.6, 10.8, 14.6, 11.2, 16.4)
          ..cubicTo(11.6, 18, 12.6, 17.8, 13.2, 16.6)
          ..lineTo(15.5, 16.6);
        canvas.drawPath(firma, trazo);
        break;
      case IconoMiSan.programado:
        // Campana con un reloj pequeño: el aviso sale solo a su hora.
        final Path fuera = Path.combine(
          PathOperation.difference,
          Path()..addRect(const Rect.fromLTWH(-2, -2, 28, 28)),
          Path()..addOval(Rect.fromCircle(center: const Offset(17.5, 17.5), radius: 5.6)),
        );
        canvas.save();
        canvas.clipPath(fuera);
        final Path cuerpo = Path()
          ..moveTo(5.5, 16)
          ..lineTo(5.5, 10.5)
          ..arcToPoint(const Offset(17.5, 10.5), radius: const Radius.circular(6), clockwise: true)
          ..lineTo(17.5, 16)
          ..lineTo(19, 18)
          ..lineTo(4, 18)
          ..close();
        canvas.drawPath(cuerpo, trazo);
        final Path lengua = Path()
          ..moveTo(9.5, 20.5)
          ..arcToPoint(const Offset(13.5, 20.5), radius: const Radius.circular(2), clockwise: false);
        canvas.drawPath(lengua, trazo);
        linea(11.5, 3, 11.5, 4.5);
        canvas.restore();
        canvas.drawCircle(const Offset(17.5, 17.5), 4, trazo);
        linea(17.5, 15.4, 17.5, 17.5);
        linea(17.5, 17.5, 19, 18.4);
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PintorIcono viejo) =>
      viejo.icono != icono || viejo.color != color;
}
