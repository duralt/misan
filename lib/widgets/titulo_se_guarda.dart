import 'package:flutter/material.dart';

/// El título de la barra con «Se guarda solo» debajo, en pequeño.
class TituloSeGuarda extends StatelessWidget {
  const TituloSeGuarda(this.titulo);

  final String titulo;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(titulo),
        Text(
          'Se guarda solo',
          style: t.textTheme.labelSmall!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
