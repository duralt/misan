import '../../idioma.dart';
import '../../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../archivos/archivos.dart';
import '../../paises.dart' show urlWhatsApp;
import '../../real/acciones_reales.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';

/// Abre WhatsApp con el número de la persona y su invitación (el motivo y su enlace personal); sin
/// número, copia ese mismo mensaje. Anota que ya se le mandó.
void invitarPorWhatsApp(BuildContext context, PorInvitar p, String san) {
  marcarEnviada(p.fila);
  if (p.telefono.trim().isEmpty) {
    // Sin celular no hay a quién abrirle WhatsApp: se copia el mismo mensaje, con su motivo.
    Clipboard.setData(ClipboardData(text: p.mensaje));
    avisar(context, tr('Copiamos el mensaje con el enlace.'));
    return;
  }
  abrirEnlaceUnaVez(urlWhatsApp(p.telefono, texto: p.mensaje));
}

/// El botón de cada persona: «Invitar por WhatsApp» (con celular) o «Copiar su enlace» (sin él).
class BotonInvitar extends StatelessWidget {
  const BotonInvitar({super.key, required this.persona, required this.san, required this.alTocar});

  final PorInvitar persona;
  final String san;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final bool conCelular = persona.telefono.trim().isNotEmpty;
    return TextButton.icon(
      icon: Icon(conCelular ? Icons.chat_rounded : Icons.link_rounded),
      label: Text(conCelular ? tr('Invitar por WhatsApp') : tr('Copiar su mensaje')),
      onPressed: () => unaVez('invitar-${persona.fila}', () async {
        invitarPorWhatsApp(context, persona, san);
        alTocar();
      }),
    );
  }
}
