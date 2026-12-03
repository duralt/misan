import 'package:flutter/material.dart';

/// Burbuja de un mensaje de WhatsApp de MiSan (vista previa de recordatorios).
class BurbujaMensaje extends StatelessWidget {
  const BurbujaMensaje({super.key, required this.texto, this.hora = '9:00 a. m.'});

  final String texto;
  final String hora;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surfaceContainerLowest,
          border: Border.all(color: c.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(texto, style: t.textTheme.bodyMedium),
            ),
            const SizedBox(height: 4),
            Text(hora, style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
