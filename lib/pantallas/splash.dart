import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import 'bienvenida.dart';
import '../widgets/marca.dart';

/// Pantalla de carga (`/`): la marca llena sus asientos y pasa a la bienvenida.
class PantallaSplash extends StatefulWidget {
  const PantallaSplash({super.key});

  @override
  State<PantallaSplash> createState() => _EstadoSplash();
}

class _EstadoSplash extends State<PantallaSplash> with SingleTickerProviderStateMixin {
  static const Duration _llenado = Duration(milliseconds: 1400);
  static const Duration _fundido = Duration(milliseconds: 250);

  late final AnimationController _ctl;
  Timer? _espera;
  bool _iniciado = false;

  static const SystemUiOverlayStyle _iconosClaros = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: _llenado);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // Sin animación: marca completa, espera 800 ms y pasa.
      _ctl.value = 1;
      _espera = Timer(const Duration(milliseconds: 800), _pasar);
    } else {
      _ctl.forward().whenComplete(_pasar);
    }
  }

  void _pasar() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      settings: const RouteSettings(name: '/bienvenida'),
      transitionDuration: _fundido,
      reverseTransitionDuration: _fundido,
      pageBuilder: (BuildContext c, Animation<double> a, Animation<double> b) =>
          const PantallaBienvenida(),
      transitionsBuilder: (BuildContext c, Animation<double> a, Animation<double> b, Widget hijo) =>
          FadeTransition(opacity: a, child: hijo),
    ));
  }

  @override
  void dispose() {
    _espera?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros,
      child: Scaffold(
        backgroundColor: Paleta.bandaInicio,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[Paleta.bandaInicio, Paleta.bandaFin],
            ),
          ),
          child: SizedBox.expand(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      MarcaMiSan(tam: 96, navidad: temporadaNavidad, avance: _ctl),
                      const SizedBox(height: 20),
                      Semantics(
                        header: true,
                        child: Text('MiSan', style: estiloTitulo(34, color: Paleta.blanco)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'La libreta de tu san',
                        style: tt.bodyLarge!.copyWith(color: Paleta.sobreLarimar),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
