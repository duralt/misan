import 'package:flutter/material.dart';

import '../real/caja_negra.dart';
import '../real/sanes_reales.dart';
import '../tema.dart';

/// Pone abajo, sin tapar nada, el aviso «MiSan se cerró de golpe» cuando la app se reinició sola
/// y se reabrió donde estaba (o no se pudo). Es de la misma familia que la franja de fallo.
class ConAvisoDeCierre extends StatelessWidget {
  const ConAvisoDeCierre({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[avisoDeCierre, sanesReales]),
      builder: (BuildContext context, Widget? _) {
        if (avisoDeCierre.reapertura == null) return child;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: child),
            const _AvisoCierre(),
          ],
        );
      },
    );
  }
}

class _AvisoCierre extends StatelessWidget {
  const _AvisoCierre();

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    final bool enviado = avisoDeCierre.enviado;
    return Material(
      color: Color.alphaBlend(col.acento.withAlpha(64), col.tarjeta),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (enviado)
                  Text('Gracias. Ya lo recibimos.', style: t.textTheme.bodyMedium!.copyWith(color: col.tinta))
                else ...<Widget>[
                  Text('MiSan se cerró de golpe',
                      style: t.textTheme.titleSmall!.copyWith(color: col.tinta, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(avisoDeCierre.cuerpo(), style: t.textTheme.bodyMedium!.copyWith(color: col.tinta)),
                  Text('¿Quieres reportarlo para que lo revisemos?',
                      style: t.textTheme.bodyMedium!.copyWith(color: col.tinta)),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (enviado)
                      TextButton(
                        onPressed: avisoDeCierre.cerrar,
                        child: Text('Cerrar', style: TextStyle(color: col.tinta)),
                      )
                    else ...<Widget>[
                      TextButton(
                        onPressed: avisoDeCierre.cerrar,
                        child: Text('No', style: TextStyle(color: col.tinta)),
                      ),
                      FilledButton(onPressed: avisoDeCierre.reportar, child: const Text('Reportar')),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
