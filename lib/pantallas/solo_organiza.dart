import 'package:flutter/material.dart';

import '../idioma.dart';

/// Lo que se ve al abrir un san con un id que ya no existe.
class PantallaSanNoExiste extends StatelessWidget {
  const PantallaSanNoExiste({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('MiSan')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(tr('Ese san ya no existe.'), textAlign: TextAlign.center, style: t.textTheme.titleMedium),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  final NavigatorState nav = Navigator.of(context);
                  if (nav.canPop()) {
                    nav.pop();
                  } else {
                    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
                  }
                },
                child: Text(tr('Volver')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lo que sale cuando alguien abre, por un enlace directo, algo que solo hace quien organiza
/// el san. No guarda ni cambia nada.
class PantallaSoloOrganiza extends StatelessWidget {
  const PantallaSoloOrganiza({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('MiSan')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                tr('Esto lo hace quien organiza este san.'),
                textAlign: TextAlign.center,
                style: t.textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  final NavigatorState nav = Navigator.of(context);
                  if (nav.canPop()) {
                    nav.pop();
                  } else {
                    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
                  }
                },
                child: Text(tr('Volver')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
