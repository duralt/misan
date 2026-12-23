import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'iniciales.dart';

/// Nombres de los ocho avatares, en el orden de sus índices.
List<String> get nombresAvatar => <String>[
  tr('control de videojuego'),
  tr('avión'),
  tr('casco de construcción'),
  tr('birrete'),
  tr('casita'),
  tr('bate con pelota'),
  tr('carro'),
  tr('maletín'),
];

/// Lo que se ve de una persona: su foto, si hubiera; si no, su avatar; si no, sus iniciales.
/// En la maqueta no hay fotos reales, así que solo cuentan el avatar y las iniciales.
class AvatarPersona extends StatelessWidget {
  const AvatarPersona(this.miembro, {super.key, this.tam = 36});

  final Miembro miembro;
  final double tam;

  @override
  Widget build(BuildContext context) {
    // La persona de la sesión toma su avatar del estado, que puede cambiar en Perfil.
    if (identical(miembro, yo)) {
      return ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) =>
            _dibujo(estado.avatarYo ?? miembro.avatar),
      );
    }
    return _dibujo(miembro.avatar);
  }

  Widget _dibujo(int? avatar) {
    if (avatar == null) return Iniciales(miembro.iniciales, tam: tam);
    return AvatarGlifo(avatar, tam: tam);
  }
}

/// Un avatar: trazo fino sobre un círculo de color suave. Pares en larimar, impares en barro.
class AvatarGlifo extends StatelessWidget {
  const AvatarGlifo(this.indice, {super.key, this.tam = 36});

  final int indice;
  final double tam;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final bool larimar = indice.isEven;
    final Color fondoLarimar = k.secundarioClaro;
    final Color trazoLarimar = k.sobreSecundarioClaro;
    final Color fondoBarro = k.primarioClaro;
    final Color trazoBarro = k.sobrePrimarioClaro;
    return ExcludeSemantics(
      child: Container(
        width: tam,
        height: tam,
        decoration: BoxDecoration(
          color: larimar ? fondoLarimar : fondoBarro,
          shape: BoxShape.circle,
        ),
        child: CustomPaint(
          painter: _PintorAvatar(indice, larimar ? trazoLarimar : trazoBarro),
        ),
      ),
    );
  }
}

/// Dibuja el motivo en una rejilla de 24 con el mismo trazo de los íconos propios.
class _PintorAvatar extends CustomPainter {
  const _PintorAvatar(this.indice, this.color);

  final int indice;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // El motivo ocupa el 56 % del círculo, centrado.
    final double lado = size.width * 0.56;
    final double k = lado / 24;
    canvas.translate((size.width - lado) / 2, (size.height - lado) / 2);
    canvas.scale(k, k);
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint lleno = Paint()..color = color;
    switch (indice) {
      case 0: // control de videojuego
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(3.5, 8, 20.5, 17), const Radius.circular(4.5)),
            trazo);
        canvas.drawLine(const Offset(7, 12.5), const Offset(10.5, 12.5), trazo);
        canvas.drawLine(const Offset(8.75, 10.75), const Offset(8.75, 14.25), trazo);
        canvas.drawCircle(const Offset(15, 11.5), 0.9, lleno);
        canvas.drawCircle(const Offset(17.25, 13.75), 0.9, lleno);
      case 1: // avión
        final Path p = Path()
          ..moveTo(20.5, 4.5)
          ..lineTo(3.5, 11)
          ..lineTo(10, 13.5)
          ..lineTo(13, 20)
          ..close();
        canvas.drawPath(p, trazo);
        canvas.drawLine(const Offset(10, 13.5), const Offset(20.5, 4.5), trazo);
      case 2: // casco de construcción
        final Path p = Path()
          ..moveTo(5, 15.5)
          ..arcToPoint(const Offset(19, 15.5), radius: const Radius.circular(7), clockwise: true);
        canvas.drawPath(p, trazo);
        canvas.drawLine(const Offset(3, 15.5), const Offset(21, 15.5), trazo);
        canvas.drawLine(const Offset(12, 8.5), const Offset(12, 15.5), trazo);
        canvas.drawLine(const Offset(5, 18.5), const Offset(19, 18.5), trazo);
      case 3: // birrete
        final Path p = Path()
          ..moveTo(12, 5.5)
          ..lineTo(21.5, 10.5)
          ..lineTo(12, 15.5)
          ..lineTo(2.5, 10.5)
          ..close();
        canvas.drawPath(p, trazo);
        final Path base = Path()
          ..moveTo(6.5, 12.9)
          ..lineTo(6.5, 16.5)
          ..quadraticBezierTo(12, 20, 17.5, 16.5)
          ..lineTo(17.5, 12.9);
        canvas.drawPath(base, trazo);
        canvas.drawLine(const Offset(21.5, 10.5), const Offset(21.5, 15.5), trazo);
      case 4: // casita
        final Path techo = Path()
          ..moveTo(3.5, 11.5)
          ..lineTo(12, 4.5)
          ..lineTo(20.5, 11.5);
        canvas.drawPath(techo, trazo);
        final Path paredes = Path()
          ..moveTo(5.5, 10)
          ..lineTo(5.5, 19.5)
          ..lineTo(18.5, 19.5)
          ..lineTo(18.5, 10);
        canvas.drawPath(paredes, trazo);
        final Path puerta = Path()
          ..moveTo(10, 19.5)
          ..lineTo(10, 14)
          ..lineTo(14, 14)
          ..lineTo(14, 19.5);
        canvas.drawPath(puerta, trazo);
      case 5: // bate con pelota
        final Paint bate = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(const Offset(4.5, 19.5), const Offset(14.5, 9.5), bate);
        canvas.drawLine(const Offset(14.5, 9.5), const Offset(18, 6), trazo);
        canvas.drawCircle(const Offset(17.5, 17.5), 2.6, trazo);
      case 6: // carro
        final Path cuerpo = Path()
          ..moveTo(3.5, 16)
          ..lineTo(3.5, 12.5)
          ..lineTo(6.5, 8.5)
          ..lineTo(17.5, 8.5)
          ..lineTo(20.5, 12.5)
          ..lineTo(20.5, 16)
          ..close();
        canvas.drawPath(cuerpo, trazo);
        canvas.drawLine(const Offset(3.5, 12.5), const Offset(20.5, 12.5), trazo);
        canvas.drawCircle(const Offset(7.75, 16.5), 2, trazo);
        canvas.drawCircle(const Offset(16.25, 16.5), 2, trazo);
      case 7: // maletín
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTRB(3.5, 8, 20.5, 19.5), const Radius.circular(2.5)),
            trazo);
        final Path asa = Path()
          ..moveTo(9, 8)
          ..lineTo(9, 5.5)
          ..lineTo(15, 5.5)
          ..lineTo(15, 8);
        canvas.drawPath(asa, trazo);
        canvas.drawLine(const Offset(3.5, 13.5), const Offset(20.5, 13.5), trazo);
        canvas.drawLine(const Offset(12, 12), const Offset(12, 15), trazo);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorAvatar viejo) =>
      viejo.indice != indice || viejo.color != color;
}

/// Pequeño botón de cámara para la esquina del círculo de Perfil.
class InsigniaCamara extends StatelessWidget {
  const InsigniaCamara({super.key, this.tam = 28});

  final double tam;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return ExcludeSemantics(
      child: Container(
        width: tam,
        height: tam,
        decoration: BoxDecoration(
          color: k.secundario,
          shape: BoxShape.circle,
          border: Border.all(color: k.superficie, width: 2),
        ),
        child: CustomPaint(painter: _PintorCamara(k.tarjeta)),
      ),
    );
  }
}

class _PintorCamara extends CustomPainter {
  const _PintorCamara(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double lado = size.width * 0.58;
    final double k = lado / 24;
    canvas.translate((size.width - lado) / 2, (size.height - lado) / 2);
    canvas.scale(k, k);
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path cuerpo = Path()
      ..moveTo(3, 8.5)
      ..lineTo(7.5, 8.5)
      ..lineTo(9, 6)
      ..lineTo(15, 6)
      ..lineTo(16.5, 8.5)
      ..lineTo(21, 8.5)
      ..lineTo(21, 19)
      ..lineTo(3, 19)
      ..close();
    canvas.drawPath(cuerpo, trazo);
    canvas.drawCircle(const Offset(12, 13.5), 3.2, trazo);
  }

  @override
  bool shouldRepaint(covariant _PintorCamara viejo) => viejo.color != color;
}
