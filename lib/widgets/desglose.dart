import 'package:flutter/material.dart';

import '../ayudas.dart';
import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'ayuda.dart';

/// Lo que alguien cobra en su turno: «Te llegan» y de dónde sale, en frases en positivo.
/// Los montos van alineados a la derecha; el lector de pantalla oye una sola frase.
class DesgloseCobroTarjeta extends StatelessWidget {
  const DesgloseCobroTarjeta(this.d, {super.key});

  final DesgloseCobro d;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    final TextStyle base = t.textTheme.bodyMedium!;
    Widget fila(String texto, String monto, {bool fuerte = false}) {
      final TextStyle e = fuerte
          ? t.textTheme.titleMedium!.copyWith(color: col.sobrePrimarioClaro)
          : base;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: Text(texto, style: e)),
            const SizedBox(width: 12),
            Text(monto, textAlign: TextAlign.right, style: e),
          ],
        ),
      );
    }

    return Semantics(
      container: true,
      label: '${d.paraLector}${d.notaVia == null ? '' : '. ${d.notaVia}'}',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: col.tarjeta,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: col.borde),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // La tarjeta se lee de una vez con su etiqueta; solo el «?» queda como botón aparte.
            ExcludeSemantics(child: Text(d.etiquetaTurno, style: base.copyWith(color: t.colorScheme.onSurfaceVariant))),
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(
                color: col.primarioClaro,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: ExcludeSemantics(child: fila(tr('Te llegan'), d.moneda.escribe(d.neto), fuerte: true)),
                  ),
                  const BotonAyuda(Ayudas.teLlegan),
                ],
              ),
            ),
            for (final String l in textosDeDondeSale(neto: d.neto, ganancia: d.ganancia, moneda: d.moneda))
              ExcludeSemantics(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(l, style: base))),
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(notaCuotaPropia, style: base.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ),
            ),
            if (d.ganancia > 0)
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(DesgloseCobro.notaGanancia,
                      style: base.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              ),
            if (d.notaVia != null)
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(d.notaVia!,
                      style: base.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Abre el desglose en una hoja desde abajo.
Future<void> mostrarDesglose(BuildContext context, DesgloseCobro d, {String? titulo}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (titulo != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(header: true, child: Text(titulo, style: Theme.of(c).textTheme.titleLarge)),
              ),
            DesgloseCobroTarjeta(d),
          ],
        ),
      ),
    ),
  );
}
