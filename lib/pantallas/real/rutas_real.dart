import 'package:flutter/widgets.dart';

import '../../real/sesion_real.dart';
import 'datos_real.dart';
import 'entrar_real.dart';
import 'inicio_real.dart';
import 'vigila_sesion.dart';

/// Rutas del modo real (solo se usan si `modoReal`). Devuelve null para las públicas
/// («/invitacion» y «/u»), que siguen con las pantallas de siempre.
/// Devuelve también el nombre de la ruta que de verdad se abre.
({Widget pantalla, String nombre})? pantallaDelModoReal(String ruta) {
  if (ruta == '/invitacion' || ruta == '/u' || ruta.startsWith('/u/')) return null;
  final bool haySesion = sesionReal.actual != null;
  if (!haySesion) {
    // Sin sesión, cualquier ruta lleva a Entrar (el código solo si ya se pidió uno).
    if (ruta == '/entrar/codigo' && sesionReal.correoPedido != null) {
      return (pantalla: const VigilaSesion(sinSesion: true, child: PantallaCodigoReal()), nombre: '/entrar/codigo');
    }
    return (pantalla: const VigilaSesion(sinSesion: true, child: PantallaEntrarReal()), nombre: '/entrar');
  }
  switch (ruta) {
    case '/entrar/datos':
      return (pantalla: const VigilaSesion(sinSesion: false, child: PantallaDatosReal()), nombre: '/entrar/datos');
    case '/perfil':
      return (pantalla: const VigilaSesion(sinSesion: false, child: PantallaPerfilReal()), nombre: '/perfil');
    default:
      // Con sesión, todo lo demás es Inicio (las pantallas de muestra no existen en el modo real).
      return (pantalla: const VigilaSesion(sinSesion: false, child: PantallaInicioReal()), nombre: '/inicio');
  }
}
