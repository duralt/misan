import '../../idioma.dart';
import '../../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../archivos/archivos.dart';
import '../../paises.dart' show urlWhatsApp;
import '../../real/recibo.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';

/// La hoja «Recibo» de un pago confirmado, para mandarla por WhatsApp o copiarla.
Future<void> mostrarRecibo(BuildContext context, String pagoId) {
  final Recibo? r = reciboDe(pagoId);
  if (r == null) return Future<void>.value();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaRecibo(recibo: r, avisarEn: context),
  );
}

/// «Ver recibo»: solo sale si el pago está confirmado y quien mira es parte del pago u organiza.
class BotonVerRecibo extends StatelessWidget {
  const BotonVerRecibo({super.key, required this.pagoId});

  final String? pagoId;

  @override
  Widget build(BuildContext context) {
    final String? id = pagoId;
    if (id == null || reciboDe(id) == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(onPressed: () => mostrarRecibo(context, id), child: Text(tr('Ver recibo'))),
    );
  }
}

class _HojaRecibo extends StatelessWidget {
  const _HojaRecibo({required this.recibo, required this.avisarEn});

  final Recibo recibo;
  final BuildContext avisarEn;

  void _enviar(BuildContext context) {
    final Recibo r = recibo;
    if (!cerrarUnaVez(context)) return;
    final String? tel = r.cobraQuienLoAbre ? r.telefonoDeQuienPago : null;
    abrirEnlaceUnaVez(tel != null
        ? urlWhatsApp(tel, texto: r.texto)
        : 'https://wa.me/?text=${Uri.encodeComponent(r.texto)}');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final Recibo r = recibo;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Semantics(header: true, child: Text(tr('Recibo N.º {numero}', {'numero': r.numero}), style: t.textTheme.titleLarge)),
          const SizedBox(height: 4),
          Text(r.san, style: t.textTheme.bodyLarge),
          const SizedBox(height: 16),
          Text(r.linea, style: t.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(r.concepto, style: t.textTheme.bodyLarge),
          const SizedBox(height: 4),
          Text(r.lineaDeQuien, style: t.textTheme.bodyMedium),
          const SizedBox(height: 16),
          Text(
            tr('MiSan no mueve dinero. Este recibo deja constancia de que {quienCobro} confirmó que le llegó.', {'quienCobro': r.quienCobro}),
            style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _enviar(context),
            icon: const Icon(Icons.chat_rounded),
            label: Text(tr('Enviar por WhatsApp')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: r.texto));
              avisar(avisarEn, tr('Recibo copiado'));
            },
            icon: const Icon(Icons.copy_rounded),
            label: Text(tr('Copiar')),
          ),
        ],
      ),
    );
  }
}
