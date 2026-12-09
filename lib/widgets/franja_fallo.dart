import 'dart:async';

import 'package:flutter/material.dart';

import '../real/fallos.dart';
import '../tema.dart';

/// El navegador de la app (para abrir pantallas desde fuera de ella, como la franja de fallo).
final GlobalKey<NavigatorState> claveNavegador = GlobalKey<NavigatorState>();

/// Lo que lleva «/reportar» cuando se abre desde la franja de un fallo.
class ArgumentosReportar {
  const ArgumentosReportar({required this.pantalla, this.fallo});

  final String pantalla;
  final FalloApp? fallo;
}

/// Pone abajo, sin tapar nada, la franja «Parece que algo falló. ¿Quieres reportarlo?» cuando hay un fallo.
class ConFranjaDeFallo extends StatelessWidget {
  const ConFranjaDeFallo({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: fallos,
      builder: (BuildContext context, Widget? _) {
        final FalloApp? f = fallos.pendiente;
        if (f == null) return child;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: child),
            _Franja(key: ObjectKey(f)),
          ],
        );
      },
    );
  }
}

class _Franja extends StatefulWidget {
  const _Franja({super.key});

  @override
  State<_Franja> createState() => _EstadoFranja();
}

class _EstadoFranja extends State<_Franja> {
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    // Si nadie la toca, se va sola (sin contar como «No»).
    _reloj = Timer(Fallos.duraFranja, fallos.alIrseSola);
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    return Material(
      color: Color.alphaBlend(col.acento.withAlpha(64), col.tarjeta),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text('Parece que algo falló. ¿Quieres reportarlo?',
                      style: t.textTheme.bodyMedium!.copyWith(color: col.tinta)),
                ),
              ),
              TextButton(
                onPressed: fallos.descartar,
                child: Text('No', style: TextStyle(color: col.tinta)),
              ),
              FilledButton(
                onPressed: () {
                  final FalloApp? f = fallos.tomar();
                  if (f == null) return;
                  claveNavegador.currentState?.pushNamed(
                    '/reportar',
                    arguments: ArgumentosReportar(pantalla: f.pantalla, fallo: f),
                  );
                },
                child: const Text('Reportar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
