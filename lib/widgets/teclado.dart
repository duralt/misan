import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../tema.dart';
import 'iconos.dart';

/// Los puntos del PIN: seis, llenos a medida que se escribe.
class PuntosPin extends StatelessWidget {
  const PuntosPin({super.key, required this.llenos, this.total = 6, this.color = Paleta.blanco});

  final int llenos;
  final int total;

  /// Color de los puntos (blanco sobre larimar, tinta sobre papel).
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$llenos de $total dígitos',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < total; i++)
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < llenos ? color : const Color(0x00000000),
                  border: Border.all(color: color, width: 1.75),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Teclado numérico propio de 3×4: teclas de 72 dp sin círculos, cifras de 28 sp.
/// Abajo a la izquierda va la huella (si hay [alHuella]) y a la derecha, borrar.
class TecladoPin extends StatelessWidget {
  const TecladoPin({
    super.key,
    required this.alDigito,
    required this.alBorrar,
    this.alHuella,
    this.color = Paleta.blanco,
  });

  final ValueChanged<String> alDigito;
  final VoidCallback alBorrar;

  /// Si es nulo, el lugar de la huella queda vacío.
  final VoidCallback? alHuella;
  final Color color;

  Widget _tecla({required Widget hijo, required String etiqueta, VoidCallback? alTocar}) {
    return Expanded(
      child: Semantics(
        button: true,
        label: etiqueta,
        excludeSemantics: true,
        child: InkWell(
          onTap: alTocar,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(height: 72, child: Center(child: hijo)),
        ),
      ),
    );
  }

  Widget _digito(String d) {
    return _tecla(
      etiqueta: d,
      alTocar: () => alDigito(d),
      hijo: Text(
        d,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: 28,
          fontWeight: FontWeight.w500,
          color: color,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback? huella = alHuella;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 336),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final List<String> fila in const <List<String>>[
            <String>['1', '2', '3'],
            <String>['4', '5', '6'],
            <String>['7', '8', '9'],
          ])
            Row(children: <Widget>[for (final String d in fila) _digito(d)]),
          Row(
            children: <Widget>[
              if (huella != null)
                _tecla(
                  etiqueta: 'Usar huella o rostro',
                  alTocar: huella,
                  hijo: IconoMS(IconoMiSan.huella, tam: 30, color: color),
                )
              else
                Expanded(child: const SizedBox(height: 72)),
              _digito('0'),
              _tecla(
                etiqueta: 'Borrar',
                alTocar: alBorrar,
                hijo: Icon(Icons.backspace_rounded, size: 26, color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
