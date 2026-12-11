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

class _EstadoSplash extends State<PantallaSplash> with TickerProviderStateMixin {
  static const Duration _llenado = Duration(milliseconds: 1000);
  static const Duration _fundido = Duration(milliseconds: 250);
  static const Duration _subida = Duration(milliseconds: 300);

  late final AnimationController _ctl;
  late final AnimationController _sube;
  Timer? _espera;
  bool _iniciado = false;

  /// Las dos marcas que se miden: la del splash y la de una copia de la bienvenida dibujada fuera de pantalla.
  final GlobalKey _claveMarca = GlobalKey();
  final GlobalKey _claveMarcaBienvenida = GlobalKey();

  /// Cuánto sube la marca (negativo) para quedar donde la pone la bienvenida.
  double _subeDy = -(PantallaBienvenida.altoAbajo - 16) / 2;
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
    _medir();
    _sube.forward().whenComplete(_pasar);
  }

  /// La distancia exacta entre la marca de aquí y la de la bienvenida (que cambia si su nota baja a dos líneas).
  void _medir() {
    final RenderObject? aqui = _claveMarca.currentContext?.findRenderObject();
    final RenderObject? alla = _claveMarcaBienvenida.currentContext?.findRenderObject();
    if (aqui is! RenderBox || alla is! RenderBox || !aqui.hasSize || !alla.hasSize) return;
    final double ya = aqui.localToGlobal(aqui.size.center(Offset.zero)).dy;
    final double destino = alla.localToGlobal(alla.size.center(Offset.zero)).dy;
    _subeDy = destino - ya;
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
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // La bienvenida, fuera de pantalla: solo para medir dónde pone la marca.
              Positioned.fill(
                child: ExcludeSemantics(
                  child: ExcludeFocus(
                    child: Offstage(
                      child: TickerMode(
                        enabled: false,
                        child: PantallaBienvenida(claveMarca: _claveMarcaBienvenida),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox.expand(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Center(
                  child: AnimatedBuilder(
                    animation: _sube,
                    child: BloqueMarca(key: _claveMarca, tam: 120, giro: _quieta ? null : _ctl),
                    builder: (BuildContext c, Widget? marca) => Transform.translate(
                      // Sube hasta donde la bienvenida pone la marca (arriba de sus botones).
                      offset: Offset(0, _subeDy * Curves.easeOutCubic.transform(_sube.value)),
                      child: marca,
                    ),
                  ),
                ),
              ),
            ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
