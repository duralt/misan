import 'package:flutter/material.dart';

import '../tema.dart';
import 'iconos.dart';
import 'monto.dart';

/// Miniatura dibujada de una captura de transferencia (56×72).
class MiniaturaCaptura extends StatelessWidget {
  const MiniaturaCaptura({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          // El borde la separa del fondo en modo oscuro.
          border: Border.all(color: c.outlineVariant),
        ),
        child: IconoMS(IconoMiSan.comprobante, tam: 28, color: c.onSurfaceVariant),
      ),
    );
  }
}

/// Ventana con la captura de una transferencia (de muestra).
Future<void> mostrarCaptura(
  BuildContext context, {
  required int monto,
  required String cuentaDestino,
  required String referencia,
  required String cuando,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) {
      final ThemeData t = Theme.of(ctx);
      final ColorScheme cs = t.colorScheme;
      Widget dato(String etiqueta, String valor) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text(etiqueta,
                      style: t.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                ),
                const SizedBox(width: 8),
                Text(valor, style: t.textTheme.bodyMedium),
              ],
            ),
          );
      return Dialog(
        backgroundColor: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: cs.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconoMS(IconoMiSan.verificado, tam: 22, color: cs.secondary),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Transferencia realizada', style: t.textTheme.titleMedium)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  MontoRD(monto, tam: 28),
                  Text('.00', style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra)),
                ],
              ),
              dato('Cuenta destino', cuentaDestino),
              dato('Referencia', referencia),
              dato('Fecha y hora', cuando),
              const SizedBox(height: 12),
              Text('Captura de ejemplo',
                  style: t.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cerrar'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
