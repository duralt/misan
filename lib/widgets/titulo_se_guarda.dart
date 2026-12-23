import 'package:flutter/material.dart';

import '../idioma.dart';

/// El título de la barra con «Se guarda solo» debajo, en pequeño. Con [pendiente] (hay cambios que el servidor
/// todavía no tiene en el san de verdad) dice lo que falta en vez de decir que se guarda solo.
class TituloSeGuarda extends StatelessWidget {
  const TituloSeGuarda(this.titulo, {this.pendiente = false});

  final String titulo;
  final bool pendiente;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(titulo),
        Text(
          pendiente ? tr('Falta tocar «Listo» para guardar') : tr('Se guarda solo'),
          style: t.textTheme.labelSmall!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
