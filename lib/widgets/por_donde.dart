import 'package:flutter/material.dart';

import 'grupo.dart';
import 'plus.dart';

/// Cómo se nombran los cuatro canales en una frase: «notificación y correo».
String textoCanales(List<bool> marcados) {
  const List<String> nombres = <String>['notificación', 'correo', 'WhatsApp', 'SMS'];
  final List<String> activos = <String>[
    for (int i = 0; i < nombres.length; i++)
      if (marcados[i]) nombres[i],
  ];
  if (activos.isEmpty) return '';
  if (activos.length == 1) return activos.first;
  return '${activos.sublist(0, activos.length - 1).join(', ')} y ${activos.last}';
}

/// El grupo «Por dónde»: notificación en la app y correo (gratis), WhatsApp y SMS (Plus).
class GrupoPorDonde extends StatelessWidget {
  const GrupoPorDonde({super.key, required this.marcados, required this.alCambiar});

  final List<bool> marcados;

  /// Se llama con la casilla y el valor que se quiere. Quien llama decide si hace falta Plus.
  final void Function(int, bool) alCambiar;

  static const List<String> _titulos = <String>[
    'Notificación en la app',
    'Correo (a quien lo tenga)',
    'WhatsApp',
    'SMS',
  ];

  @override
  Widget build(BuildContext context) {
    return Grupo(
      titulo: 'Por dónde',
      hijos: <Widget>[
        for (int i = 0; i < _titulos.length; i++)
          MergeSemantics(
            child: Fila(
              titulo: _titulos[i],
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
