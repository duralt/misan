import '../../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../archivos/archivos.dart';
import '../../paises.dart' show celularBonito, urlWhatsApp;
import '../../real/acciones_reales.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';

/// Abre WhatsApp con el número de la persona y su invitación (su enlace personal); sin número,
/// copia el enlace. Anota que ya se le mandó.
void invitarPorWhatsApp(BuildContext context, PorInvitar p, String san) {
  invitacionesEnviadas.add(p.fila);
  final String enlace = p.enlace;
  if (p.telefono.trim().isEmpty) {
    Clipboard.setData(ClipboardData(text: enlace));
    avisar(context, 'Copiamos el enlace de ${p.nombre}');
    return;
  }
  abrirEnlaceUnaVez(urlWhatsApp(p.telefono, texto: mensajeDeInvitacion(nombre: p.nombre, san: san, enlace: enlace)));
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
      label: Text(conCelular ? 'Invitar por WhatsApp' : 'Copiar su enlace'),
      onPressed: () => unaVez('invitar-${persona.fila}', () async {
        invitarPorWhatsApp(context, persona, san);
        alTocar();
      }),
    );
  }
}

/// Al terminar de armar: una fila por persona con la app, para mandarle su invitación.
Future<void> mostrarInvitaALosQueTienenApp(BuildContext context, List<PorInvitar> gente, String san) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext d) => StatefulBuilder(
      builder: (BuildContext d, StateSetter set) {
        final ThemeData t = Theme.of(d);
        return AlertDialog(
          title: const Text('Invita a quienes tienen la app'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final PorInvitar p in gente)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(p.nombre, style: t.textTheme.titleSmall),
                          if (p.telefono.trim().isNotEmpty)
                            Text(celularBonito(p.telefono),
                                style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                          if (invitacionesEnviadas.contains(p.fila))
                            Text('Invitación enviada',
                                style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.primary)),
                          BotonInvitar(persona: p, san: san, alTocar: () => set(() {})),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            FilledButton(onPressed: () => cerrarUnaVez(d), child: const Text('Listo')),
          ],
        );
      },
    ),
  );
}
