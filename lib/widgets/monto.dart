import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';

/// Monto de un san: el símbolo de su moneda («RD$», «US$») en 500 al 60 % del tamaño, alineado a la base de la cifra.
class MontoRD extends StatelessWidget {
  const MontoRD(this.valor, {super.key, required this.moneda, this.tam = 28, this.color, this.peso = FontWeight.w600});

  final int valor;
  final Moneda moneda;
  final double tam;
  final Color? color;
  final FontWeight peso;

  @override
  Widget build(BuildContext context) {
    final Color tinta = color ?? Theme.of(context).colorScheme.onSurface;
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: tam,
          fontWeight: peso,
          color: tinta,
          height: 1.15,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
        children: <InlineSpan>[
          TextSpan(
            text: moneda.simbolo,
            style: TextStyle(fontSize: math.max(12.0, tam * 0.6), fontWeight: FontWeight.w500),
          ),
          TextSpan(text: miles(valor)),
        ],
      ),
    );
  }
}
