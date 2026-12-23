import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import 'cerrar_hoja.dart';

/// La etiqueta pequeña «Plus» de las funciones de MiSan Plus.
class EtiquetaPlus extends StatelessWidget {
  const EtiquetaPlus({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        tr('Plus'),
        style: t.textTheme.labelSmall!.copyWith(
          color: c.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Un texto con la etiqueta «Plus» al lado.
class TextoConPlus extends StatelessWidget {
  const TextoConPlus(this.texto, {super.key, this.estilo});

  final String texto;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(child: Text(texto, style: estilo)),
        const SizedBox(width: 8),
        const EtiquetaPlus(),
      ],
    );
  }
}

/// Abre la función si Plus está activo; si no, la hoja «Esto es de MiSan Plus». Con
/// «Activar Plus», sigue a la función que se tocó.
void requierePlus(BuildContext context, VoidCallback siguiente,
    {required String sanId, VoidCallback? alRechazar}) {
  if (estado.plusEn(sanId)) {
    siguiente();
    return;
  }
  showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) {
      final ThemeData t = Theme.of(hoja);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Semantics(header: true, child: Text(tr('Esto es de MiSan Plus'), style: t.textTheme.titleLarge)),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Excel y los mensajes que MiSan manda solo por WhatsApp o SMS. RD\$199 al mes por san.'),
              style: t.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                estado.activarPlus(sanId);
                if (!cerrarUnaVez(hoja, true)) return;
              },
              child: Text(tr('Activar Plus')),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => cerrarUnaVez(hoja, false),
              child: Text(tr('Ahora no')),
            ),
          ],
        ),
      );
    },
  ).then((bool? activo) {
    if (!context.mounted) return;
    if (activo == true) {
      siguiente();
    } else if (alRechazar != null) {
      alRechazar();
    }
  });
}

/// Los avisos a ti por WhatsApp o SMS vienen con Plus en cualquiera de tus sanes.
void ofrecerPlusParaTi(BuildContext context) {
  showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) {
      final ThemeData t = Theme.of(hoja);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Semantics(header: true, child: Text(tr('Esto es de MiSan Plus'), style: t.textTheme.titleLarge)),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Los avisos a ti por WhatsApp o SMS vienen con Plus en cualquiera de tus sanes.'),
              style: t.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => cerrarUnaVez(hoja, true),
              child: Text(tr('Ver MiSan Plus')),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => cerrarUnaVez(hoja, false),
              child: Text(tr('Ahora no')),
            ),
          ],
        ),
      );
    },
  ).then((bool? ver) {
    if (ver == true && context.mounted) Navigator.of(context).pushNamed('/plus');
  });
}
