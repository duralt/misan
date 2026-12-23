import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../idioma.dart';
import '../tema.dart';
import 'iconos.dart';

/// Los puntos del PIN: seis, llenos a medida que se escribe.
class PuntosPin extends StatelessWidget {
  const PuntosPin({super.key, required this.llenos, this.total = 6, this.color});

  final int llenos;
  final int total;

  /// Color de los puntos; sin color, el de sobre la banda.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color color = this.color ?? context.col.sobreBanda;
    return Semantics(
      label: tr('{llenos} de {total} dígitos', {'llenos': llenos, 'total': total}),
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

/// Las teclas de dígito del teclado físico: primero 0–9 de arriba, luego 0–9 del bloque numérico.
final List<LogicalKeyboardKey> _teclasDigito = <LogicalKeyboardKey>[
  LogicalKeyboardKey.digit0, LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6, LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
  LogicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad2,
  LogicalKeyboardKey.numpad3, LogicalKeyboardKey.numpad4, LogicalKeyboardKey.numpad5,
  LogicalKeyboardKey.numpad6, LogicalKeyboardKey.numpad7, LogicalKeyboardKey.numpad8,
  LogicalKeyboardKey.numpad9,
];

/// Teclado numérico propio de 3×4: teclas de 72 dp sin círculos, cifras de 28 sp.
/// Abajo a la izquierda va la huella (si hay [alHuella]) y a la derecha, borrar.
class TecladoPin extends StatelessWidget {
  const TecladoPin({
    super.key,
    required this.alDigito,
    required this.alBorrar,
    this.alHuella,
    this.color,
    this.activo = true,
  });

  /// Apagado (por ejemplo, sin intentos): no se toca y el lector no lo lee.
  final bool activo;

  final ValueChanged<String> alDigito;
  final VoidCallback alBorrar;

  /// Si es nulo, el lugar de la huella queda vacío.
  final VoidCallback? alHuella;
  final Color? color;

  Widget _tecla({required Widget hijo, required String etiqueta, VoidCallback? alTocar}) {
    return Expanded(
      child: Semantics(
        button: true,
        enabled: activo,
        label: etiqueta,
        excludeSemantics: true,
        child: InkWell(
          onTap: alTocar,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Center(child: hijo),
          ),
        ),
      ),
    );
  }

  /// Teclado físico (web, computadora): los dígitos y Retroceso, como las teclas de pantalla.
  KeyEventResult _alTeclaFisica(FocusNode _, KeyEvent evento) {
    if (evento is KeyUpEvent) return KeyEventResult.ignored;
    if (evento.logicalKey == LogicalKeyboardKey.backspace) {
      alBorrar();
      return KeyEventResult.handled;
    }
    if (evento is! KeyDownEvent) return KeyEventResult.ignored;
    final int i = _teclasDigito.indexOf(evento.logicalKey);
    if (i >= 0) {
      alDigito('${i % 10}');
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _digito(String d, Color color) {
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
    final Color color = this.color ?? context.col.sobreBanda;
    final Widget teclado = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 336),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final List<String> fila in const <List<String>>[
            <String>['1', '2', '3'],
            <String>['4', '5', '6'],
            <String>['7', '8', '9'],
          ])
            Row(children: <Widget>[for (final String d in fila) _digito(d, color)]),
          Row(
            children: <Widget>[
              if (huella != null)
                _tecla(
                  etiqueta: tr('Usar huella o rostro'),
                  alTocar: huella,
                  hijo: IconoMS(IconoMiSan.huella, tam: 30, color: color),
                )
              else
                Expanded(child: const SizedBox(height: 72)),
              _digito('0', color),
              _tecla(
                etiqueta: tr('Borrar'),
                alTocar: alBorrar,
                hijo: Icon(Icons.backspace_rounded, size: 26, color: color),
              ),
            ],
          ),
        ],
      ),
    );
    if (activo) return Focus(autofocus: true, onKeyEvent: _alTeclaFisica, child: teclado);
    // Apagado pero a la vista del lector: se lee como deshabilitado, no desaparece.
    return IgnorePointer(
      child: Opacity(opacity: 0.4, child: teclado),
    );
  }
}
