import 'package:flutter/material.dart';

import '../../idioma.dart';

/// El argumento de la ruta `/nuevo` para abrir directo «¿Dónde lo llevas hoy?» (Inicio: «Pasar un san que ya empezó»).
const String argumentoPasarSan = 'pasar_un_san';

/// F40: la etiqueta «NUEVO» solo sale unas semanas después de la 0.41.0; luego la fila queda sin etiqueta.
bool etiquetaNuevoVisible(DateTime hoy) => hoy.isBefore(DateTime(2027, 2, 1));

/// La etiqueta «NUEVO» junto a «Pasar un san que ya empezó» (maqueta 1).
class EtiquetaNuevo extends StatelessWidget {
  const EtiquetaNuevo({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(8)),
      child: Text(tr('NUEVO'),
          style: Theme.of(context)
              .textTheme
              .labelSmall!
              .copyWith(color: c.onPrimary, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
    );
  }
}
