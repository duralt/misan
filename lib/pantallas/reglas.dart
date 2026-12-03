import 'package:flutter/material.dart';

import '../datos.dart';

/// Hoja «Cómo funciona este san».
Future<void> mostrarReglas(BuildContext context, San san) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaReglas(san: san),
  );
}

class _HojaReglas extends StatelessWidget {
  const _HojaReglas({required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final bool quincenal = san.frecuencia == 'quincenal';
    final List<String> reglas = <String>[
      quincenal
          ? 'Cada quincena, el 15 y el 30, cada miembro aporta ${rd(san.cuota)}.'
          : 'Cada viernes, cada miembro aporta ${rd(san.cuota)}.',
      'En cada fecha, el turno que toca recibe ${rd(san.entrega)}.',
      'El orden de los turnos se acordó al empezar. Dos miembros pueden cambiarlo si la administradora lo aprueba.',
      'MiSan no mueve dinero: cada quien transfiere y la administradora confirma.',
      'Sin ganancia: nadie cobra comisión.',
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Cómo funciona este san', style: t.textTheme.titleLarge),
            const SizedBox(height: 16),
            for (int i = 0; i < reglas.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 28,
                      child: Text('${i + 1}.', style: t.textTheme.titleMedium),
                    ),
                    Expanded(child: Text(reglas[i], style: t.textTheme.bodyLarge)),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendido'),
            ),
          ],
        ),
      ),
    );
  }
}
