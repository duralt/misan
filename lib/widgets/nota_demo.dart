import 'package:flutter/material.dart';

import '../idioma.dart';

/// La nota «Demostración: …» que la app pone donde dice que manda algo (un código, un correo,
/// una lista leída de una foto) y en esta maqueta no se manda ni se lee de verdad.
class NotaDemostracion extends StatelessWidget {
  const NotaDemostracion(this.texto, {super.key});

  /// Lo que sigue a «Demostración: ».
  final String texto;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Text(
      tr('Demostración: {texto}', {'texto': texto}),
      style: t.textTheme.bodyMedium!
          .copyWith(color: t.colorScheme.secondary, fontWeight: FontWeight.w600),
    );
  }
}
