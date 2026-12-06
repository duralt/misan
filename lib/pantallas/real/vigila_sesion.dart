import 'package:flutter/material.dart';

import '../../real/sesion_real.dart';

/// Envuelve cada pantalla del modo real y reacciona a la sesión:
/// si se cierra o vence, la pantalla de arriba lleva a «Entrar»; si se abre estando en «Entrar», a Inicio.
class VigilaSesion extends StatefulWidget {
  const VigilaSesion({super.key, required this.sinSesion, required this.child});

  /// Verdadero en las pantallas de entrar (las que se ven sin sesión).
  final bool sinSesion;
  final Widget child;

  @override
  State<VigilaSesion> createState() => _EstadoVigilaSesion();
}

class _EstadoVigilaSesion extends State<VigilaSesion> {
  @override
  void initState() {
    super.initState();
    sesionReal.addListener(_revisar);
  }

  @override
  void dispose() {
    sesionReal.removeListener(_revisar);
    super.dispose();
  }

  void _revisar() {
    if (!mounted) return;
    // Solo la pantalla de arriba decide, para no mandar al navegador dos veces.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final bool haySesion = sesionReal.actual != null;
    if (!haySesion && !widget.sinSesion) {
      Navigator.of(context).pushNamedAndRemoveUntil('/entrar', (Route<dynamic> _) => false);
    } else if (haySesion && widget.sinSesion) {
      final NavigatorState nav = Navigator.of(context);
      nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
      // Venía de una invitación: vuelve a ella.
      final String? clave = invitacionPendiente;
      if (clave != null) {
        invitacionPendiente = null;
        nav.pushNamed('/u/${clave.replaceAll('-', '')}');
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
