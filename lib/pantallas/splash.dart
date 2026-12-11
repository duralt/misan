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
  static const Duration _subida = Duration(milliseconds: 300);

  late final AnimationController _ctl;
  late final AnimationController _sube;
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
    _sube = AnimationController(vsync: this, duration: _subida);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // Sin animación: marca quieta y completa, espera 800 ms y pasa.
      _quieta = true;
      _espera = Timer(const Duration(milliseconds: 800), _terminar);
    } else {
      _ctl.forward().whenComplete(_terminar);
    }
  }

  /// Mientras carga, la marca está en el centro de la pantalla. Al terminar sube hasta donde la pone la
  /// bienvenida (que reserva abajo el sitio de sus botones) y entonces se pasa de pantalla. Con «reducir
  /// movimiento» pasa directo.
  void _terminar() {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pasar();
      return;
    }
    _sube.forward().whenComplete(_pasar);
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
    _sube.dispose();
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
                child: Center(
                  child: AnimatedBuilder(
                    animation: _sube,
                    child: BloqueMarca(tam: 120, giro: _quieta ? null : _ctl),
                    builder: (BuildContext c, Widget? marca) => Transform.translate(
                      // Sube la mitad de lo que la bienvenida reserva abajo para sus botones.
                      offset: Offset(
                          0, -(PantallaBienvenida.altoAbajo - 16) / 2 * Curves.easeOutCubic.transform(_sube.value)),
                      child: marca,
                    ),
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
