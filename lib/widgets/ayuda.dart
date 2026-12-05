import 'package:flutter/material.dart';

import '../ayudas.dart';
import 'iconos.dart';

/// El «?» de una función: un circulito con blanco de toque de 48×48 que abre una hoja corta
/// con qué hace, un ejemplo y un solo botón «Entendido». Todo el texto sale de `ayudas.dart`.
class BotonAyuda extends StatelessWidget {
  const BotonAyuda(this.ayuda, {super.key});

  final TextoAyuda ayuda;

  @override
  Widget build(BuildContext context) {
    final String nombre = 'Qué es ${ayuda.titulo}';
    return Semantics(
      container: true,
      button: true,
      label: nombre,
      onTap: () => mostrarAyuda(context, ayuda),
      excludeSemantics: true,
      child: IconButton(
        icon: const IconoMS(IconoMiSan.ayuda, tam: 20),
        tooltip: nombre,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: () => mostrarAyuda(context, ayuda),
      ),
    );
  }
}

Future<void> mostrarAyuda(BuildContext context, TextoAyuda ayuda) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaAyuda(ayuda: ayuda),
  );
}

class _HojaAyuda extends StatelessWidget {
  const _HojaAyuda({required this.ayuda});

  final TextoAyuda ayuda;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String? ejemplo = ayuda.ejemplo;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(header: true, child: Text(ayuda.titulo, style: t.textTheme.titleLarge)),
          const SizedBox(height: 12),
          Text(ayuda.texto, style: t.textTheme.bodyLarge),
          if (ejemplo != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              ejemplo,
              style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }
}
