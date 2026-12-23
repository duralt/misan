import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../real/textos_legales.dart';
import '../../widgets/boton_volver.dart';

/// Pantalla de lectura de un texto legal (términos de uso, aviso de privacidad). Se abre con o sin sesión.
class PantallaTextoLegalReal extends StatelessWidget {
  const PantallaTextoLegalReal({super.key, required this.privacidad});

  final bool privacidad;

  /// Divide «**negrita** normal» en tramos.
  static List<InlineSpan> _tramos(String linea, TextStyle base) {
    final List<InlineSpan> r = <InlineSpan>[];
    final List<String> partes = linea.split('**');
    for (int i = 0; i < partes.length; i++) {
      if (partes[i].isEmpty) continue;
      r.add(TextSpan(text: partes[i], style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w700) : base));
    }
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String texto = privacidad ? textoAvisoDePrivacidad : textoTerminosDeUso;
    final List<String> lineas = texto.split('\n');
    String titulo = privacidad ? tr('Aviso de privacidad') : tr('Términos de uso');
    final List<Widget> hijos = <Widget>[];
    final TextStyle cuerpo = t.textTheme.bodyLarge!.copyWith(height: 1.5);
    for (final String l in lineas) {
      if (l.trim().isEmpty) continue;
      if (l.startsWith('# ')) {
        hijos.add(Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Semantics(header: true, child: Text(l.substring(2), style: t.textTheme.titleLarge)),
        ));
      } else if (l.startsWith('- ')) {
        hijos.add(Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('•  ', style: cuerpo),
              Expanded(child: Text.rich(TextSpan(children: _tramos(l.substring(2), cuerpo)))),
            ],
          ),
        ));
      } else {
        hijos.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text.rich(TextSpan(children: _tramos(l, cuerpo))),
        ));
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(titulo), leading: BotonVolver('/perfil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
            ),
          ),
        ],
      ),
    );
  }
}
