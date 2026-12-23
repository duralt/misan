import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import 'grupo.dart';
import 'plus.dart';

/// El grupo «Por dónde»: notificación en la app y correo (gratis), WhatsApp y SMS (Plus).
class GrupoPorDonde extends StatelessWidget {
  const GrupoPorDonde({
    super.key,
    required this.marcados,
    required this.alCambiar,
    this.paraTi = false,
  });

  /// Avisos a ti: los títulos son los de tu teléfono («Notificación en el teléfono»).
  final bool paraTi;

  final List<bool> marcados;

  /// Se llama con la casilla y el valor que se quiere. Quien llama decide si hace falta Plus.
  final void Function(int, bool) alCambiar;

  static List<String> get _titulos => <String>[
    tr('Notificación en la app'),
    tr('Correo (a quien lo tenga)'),
    'WhatsApp',
    'SMS',
  ];
  static List<String> get _titulosParaTi => <String>[
    tr('Notificación en el teléfono'),
    tr('Correo'),
    'WhatsApp',
    'SMS',
  ];

  @override
  Widget build(BuildContext context) {
    return Grupo(
      titulo: tr('¿Por dónde?'),
      hijos: <Widget>[
        for (int i = 0; i < _titulos.length; i++)
          MergeSemantics(
            child: Fila(
              titulo: (paraTi ? _titulosParaTi : _titulos)[i],
              alTocar: () => alCambiar(i, !marcados[i]),
              fin: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (i >= 2) ...<Widget>[const EtiquetaPlus(), const SizedBox(width: 8)],
                  Checkbox(value: marcados[i], onChanged: (bool? v) => alCambiar(i, v ?? false)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
