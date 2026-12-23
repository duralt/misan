import 'package:flutter/material.dart';

import '../datos.dart' show Moneda;
import '../idioma.dart';
import '../tema.dart';
import 'iconos.dart';
import 'monto.dart';
import 'cerrar_hoja.dart';

/// Miniatura dibujada del comprobante de una transferencia (56×72 si no se dice otra cosa).
class MiniaturaCaptura extends StatelessWidget {
  const MiniaturaCaptura({super.key, this.ancho = 56, this.alto = 72});

  final double ancho;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: ancho,
        height: alto,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          // El borde la separa del fondo en modo oscuro.
          border: Border.all(color: c.outlineVariant),
        ),
        child: IconoMS(IconoMiSan.comprobante, tam: ancho < 40 ? 18 : 28, color: c.onSurfaceVariant),
      ),
    );
  }
}

/// El comprobante de una transferencia (de muestra), dibujado: el mismo en la ventana y en el visor.
class TarjetaComprobante extends StatelessWidget {
  const TarjetaComprobante({
    super.key,
    required this.monto,
    required this.moneda,
    required this.cuentaDestino,
    required this.referencia,
    required this.cuando,
  });

  final int monto;
  final Moneda moneda;
  final String cuentaDestino;
  final String referencia;
  final String cuando;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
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
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconoMS(IconoMiSan.verificado, tam: 22, color: cs.secondary),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('Transferencia realizada'), style: t.textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              MontoRD(monto, moneda: moneda, tam: 28),
              Text('.00', style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra)),
            ],
          ),
          dato(tr('Cuenta destino'), cuentaDestino),
          dato(tr('Referencia'), referencia),
          dato(tr('Fecha y hora'), cuando),
          const SizedBox(height: 12),
          Text(tr('Comprobante de ejemplo'),
              style: t.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Ventana con el comprobante de una transferencia (de muestra).
Future<void> mostrarCaptura(
  BuildContext context, {
  required int monto,
  required Moneda moneda,
  required String cuentaDestino,
  required String referencia,
  required String cuando,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => Dialog(
      backgroundColor: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TarjetaComprobante(
              monto: monto, moneda: moneda, cuentaDestino: cuentaDestino, referencia: referencia, cuando: cuando),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => cerrarUnaVez(ctx),
              child: Text(tr('Cerrar')),
            ),
          ),
        ],
      ),
    ),
  );
}
