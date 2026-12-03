import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';

/// Estado de una cuota o del turno que sigue. «Pagado» no lleva color: solo
/// lo que requiere acción se destaca.
class EstadoTexto extends StatelessWidget {
  const EstadoTexto.cuota(EstadoCuota this.cuota, {super.key, this.texto}) : esProximo = false;

  const EstadoTexto.proximo({super.key})
      : cuota = null,
        texto = null,
        esProximo = true;

  final EstadoCuota? cuota;
  final String? texto;
  final bool esProximo;

  Widget _etiqueta(String letra, Color fondo, Color tinta) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
      child: Text(
        letra,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tinta,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (esProximo) {
      return _etiqueta('Próximo', Paleta.doradoFondo, Paleta.dorado);
    }
    final ColorScheme c = Theme.of(context).colorScheme;
    switch (cuota!) {
      case EstadoCuota.pagado:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.check_rounded, size: 18, color: c.onSurface),
            const SizedBox(width: 4),
            Text(
              texto ?? 'Pagó',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: c.onSurfaceVariant),
            ),
          ],
        );
      case EstadoCuota.pendiente:
        return _etiqueta(texto ?? 'Pendiente', Paleta.pendienteFondo, Paleta.pendiente);
      case EstadoCuota.atrasado:
        return _etiqueta(texto ?? 'Atrasado', Paleta.atrasadoFondo, Paleta.atrasado);
    }
  }
}
