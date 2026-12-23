import 'dart:async';

import 'package:flutter/material.dart';

import '../../real/idioma_cuenta.dart';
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
    // Después del cuadro: las lecturas de la pantalla van primero y el idioma no estorba.
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => unawaited(ponerIdiomaAlDia()));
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
      // Si venía de una invitación, Inicio vuelve a ella cuando ya sabe el nombre de la persona
      // (una cuenta nueva pasa antes por «Tus datos»): ver `invitacionPendiente`.
      Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
