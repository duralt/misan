import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import 'bienvenida.dart';

/// Pantalla de carga (`/`): los asientos de la marca giran (al menos una vuelta, 1 s) y pasa a la bienvenida.
class PantallaSplash extends StatefulWidget {
  const PantallaSplash({super.key});

  @override
  State<PantallaSplash> createState() => _EstadoSplash();
}

class _EstadoSplash extends State<PantallaSplash> with SingleTickerProviderStateMixin {
  static const Duration _llenado = Duration(milliseconds: 1000);
  static const Duration _fundido = Duration(milliseconds: 250);

  late final AnimationController _ctl;
  Timer? _espera;
  bool _iniciado = false;
  bool _quieta = false;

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
      // Sin animación: marca quieta y completa, espera 800 ms y pasa.
      _quieta = true;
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
          const TemaMarca(child: PantallaBienvenida()),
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
    final ColoresMiSan k = context.col;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros,
      child: Scaffold(
        backgroundColor: k.bandaDe,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[k.bandaDe, k.bandaA],
            ),
          ),
          child: SizedBox.expand(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(
                  children: <Widget>[
                    Expanded(child: Center(child: BloqueMarca(tam: 120, giro: _quieta ? null : _ctl))),
                    // El mismo alto que los botones de la bienvenida, vacío.
                    const SizedBox(height: PantallaBienvenida.altoAbajo - 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
