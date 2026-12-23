import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'iconos.dart';

/// Estado de una cuota o del turno que sigue. Lo confirmado no lleva color:
/// solo lo que requiere acción se destaca.
class EstadoTexto extends StatelessWidget {
  const EstadoTexto.cuota(this.cuota, {super.key, this.texto}) : esProximo = false;

  const EstadoTexto.proximo({super.key})
      : cuota = null,
        texto = null,
        esProximo = true;

  final EstadoCuota? cuota;
  final String? texto;
  final bool esProximo;

  Widget _etiqueta(String letra, Color fondo, Color tinta, {bool conIcono = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (conIcono) ...<Widget>[
            Icon(Icons.error_outline_rounded, size: 14, color: tinta),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              letra,
              style: TextStyle(
                fontFamily: familiaLetra,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tinta,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    if (esProximo) {
      return _etiqueta(tr('Próximo'), k.primarioClaro, k.sobrePrimarioClaro);
    }
    final ColorScheme c = Theme.of(context).colorScheme;
    switch (cuota!) {
      case EstadoCuota.confirmado:
      case EstadoCuota.propia:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconoMS(IconoMiSan.verificado, tam: 18, color: c.onSurface),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                texto ?? (cuota == EstadoCuota.propia ? tr('Tu cuota') : tr('Confirmado')),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: c.onSurfaceVariant),
              ),
            ),
          ],
        );
      case EstadoCuota.porConfirmar:
        return _etiqueta(texto ?? tr('Por confirmar'), k.pendienteFondo, k.pendiente);
      case EstadoCuota.pendiente:
        return _etiqueta(texto ?? tr('Pendiente'), k.pendienteFondo, k.pendiente);
      case EstadoCuota.atrasado:
        return _etiqueta(texto ?? tr('Atrasado'), k.errorFondo, k.error,
            conIcono: true);
      case EstadoCuota.noLlego:
        return _etiqueta(texto ?? tr('No llegó'), k.errorFondo, k.error,
            conIcono: true);
    }
  }
}
