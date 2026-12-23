import 'package:flutter/material.dart';

import '../idioma.dart';
import '../tema.dart';

/// Flecha de volver de todas las pantallas: un solo nombre, «Volver», que el lector lee una vez.
/// Va siempre como `leading` (así el AppBar no pone la suya, que decía «Atrás»).
class BotonVolver extends StatelessWidget {
  const BotonVolver(this.destino, {super.key});

  /// Ruta a la que se va si no hay pantalla anterior.
  final String destino;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back_rounded),
      tooltip: tr('Volver'),
      onPressed: () => volver(context, destino),
    );
  }
}
