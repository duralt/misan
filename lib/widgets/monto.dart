import 'package:flutter/material.dart';
import '../tema.dart';

/// Monto grande: el «RD$» al 55% del tamaño del número.
class MontoRD extends StatelessWidget {
  const MontoRD(this.cifra, {super.key, this.tam = 40, this.color = Paleta.texto});

  final String cifra;
  final double tam;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: Estilos.cifras.copyWith(
          fontSize: tam,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: -tam * 0.02,
          height: 1.1,
        ),
        children: <InlineSpan>[
          TextSpan(text: 'RD\$', style: TextStyle(fontSize: tam * 0.55, fontWeight: FontWeight.w600)),
          TextSpan(text: cifra),
        ],
      ),
    );
  }
}
