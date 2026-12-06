import 'package:flutter/widgets.dart';

import '../../real/sesion_real.dart';
import 'datos_real.dart';
import 'entrar_real.dart';
import '../apariencia.dart';
import '../../real/persona_real.dart';
import 'principal_real.dart';
import 'vigila_sesion.dart';

/// Rutas del modo real (solo se usan si `modoReal`). Ninguna ruta lleva a una pantalla de la
/// maqueta (ni siquiera «/invitacion» y «/u»: hasta la fase C2 se tratan como cualquier otra).
/// Devuelve también el nombre de la ruta que de verdad se abre.
({Widget pantalla, String nombre}) pantallaDelModoReal(String ruta, [Object? argumentos]) {
  final bool haySesion = sesionReal.actual != null;
  if (!haySesion) {
    // Sin sesión, cualquier ruta lleva a Entrar (el código solo si ya se pidió uno).
    if (ruta == '/entrar/codigo' && sesionReal.correoPedido != null) {
      return (pantalla: const VigilaSesion(sinSesion: true, child: PantallaCodigoReal()), nombre: '/entrar/codigo');
    }
    return (pantalla: const VigilaSesion(sinSesion: true, child: PantallaEntrarReal()), nombre: '/entrar');
  }
  VigilaSesion con(Widget w) => VigilaSesion(sinSesion: false, child: w);
  switch (ruta) {
    case '/entrar/datos':
      return (
        pantalla: con(PantallaDatosReal(persona: argumentos is PersonaReal ? argumentos : null)),
        nombre: '/entrar/datos'
      );
    case '/apariencia':
      return (pantalla: con(const PantallaApariencia()), nombre: '/apariencia');
    case '/sanes':
      return (pantalla: con(const PantallaPrincipalReal(pestana: 1)), nombre: '/sanes');
    case '/pagos':
      return (pantalla: con(const PantallaPrincipalReal(pestana: 2)), nombre: '/pagos');
    case '/perfil':
      return (pantalla: con(const PantallaPrincipalReal(pestana: 3)), nombre: '/perfil');
    default:
      // Con sesión, todo lo demás es Inicio (las pantallas de muestra no existen en el modo real).
      return (pantalla: con(const PantallaPrincipalReal()), nombre: '/inicio');
  }
}
