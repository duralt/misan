import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../idioma.dart';
import '../../real/sesion_real.dart';
import '../../servidor/modo.dart';
import '../../servidor/servidor.dart';
import '../../servidor/servidor_supabase.dart';
import '../../tema.dart';
import '../bienvenida.dart';

/// Conecta con Supabase y deja lista la sesión. Lo usa `main()` en el modo real.
Future<void> iniciarModoReal() async {
  await ServidorSupabase.iniciar(misanUrl, misanAnon);
  servidor = ServidorSupabase();
  sesionReal.iniciar();
}

/// Arranque del modo real: intenta [iniciar] y, si sale bien, muestra [app]. Si falla, la app no se
/// queda en blanco: enseña la marca, «No pudimos conectar. Revisa tu conexión.» y «Reintentar».
class ArranqueReal extends StatefulWidget {
  const ArranqueReal({super.key, required this.iniciar, required this.app});

  final Future<void> Function() iniciar;
  final Widget app;

  @override
  State<ArranqueReal> createState() => _EstadoArranqueReal();
}

class _EstadoArranqueReal extends State<ArranqueReal> {
  bool _listo = false;
  bool _fallo = false;

  @override
  void initState() {
    super.initState();
    _intentar();
  }

  Future<void> _intentar() async {
    setState(() => _fallo = false);
    try {
      await widget.iniciar();
      if (mounted) setState(() => _listo = true);
    } catch (_) {
      if (mounted) setState(() => _fallo = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_listo) return widget.app;
    return MaterialApp(
      title: 'MiSan',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const <Locale>[Locale('es')],
      locale: const Locale('es'),
      theme: construirTema(paletaMarca, Brightness.light),
      home: Builder(builder: (BuildContext context) {
        final ColoresMiSan k = context.col;
        final TextTheme tt = Theme.of(context).textTheme;
        return Scaffold(
          backgroundColor: k.bandaDe,
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[k.bandaDe, k.bandaA],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Expanded(child: Center(child: BloqueMarca(tam: 120))),
                    if (_fallo) ...<Widget>[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          tr('No pudimos conectar. Revisa tu conexión.'),
                          textAlign: TextAlign.center,
                          style: tt.bodyLarge!.copyWith(color: k.sobreBanda),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: k.sobreBanda,
                          foregroundColor: k.secundario,
                        ),
                        onPressed: _intentar,
                        child: Text(tr('Reintentar')),
                      ),
                    ] else
                      const SizedBox(height: 56),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
