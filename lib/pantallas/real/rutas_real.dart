import 'package:flutter/widgets.dart';

import '../../datos.dart' show Frecuencia, Moneda, San, puedeOrganizar;
import '../../real/sanes_reales.dart';
import '../../calculadora.dart' show DatosCalculadora, numerosMaximos, numerosMinimos;
import '../../main.dart' show rutaDeLaDireccion;
import '../armar.dart';
import '../calculadora.dart';
import '../nuevo.dart';
import '../reparto.dart';
import '../importar.dart';
import '../../excel.dart' show DatosExcel;
import '../../real/caja_negra.dart' show restaurarNuevoSan;

import '../../real/conectado.dart';
import '../../real/sesion_real.dart';
import 'datos_real.dart';
import 'entrar_real.dart';
import '../apariencia.dart';
import '../../real/persona_real.dart';
import 'invitacion_real.dart';
import 'invitaciones_real.dart';
import 'llenar_san_real.dart';
import 'mi_fecha_real.dart';
import 'migrar_san_real.dart';
import 'tomar_mas_real.dart';
import 'editar_san_real.dart';
import 'unirme_real.dart';
import 'avisos_real.dart';
import 'avisos_ti_real.dart';
import '../../widgets/franja_fallo.dart' show ArgumentosReportar;
import 'texto_legal_real.dart';
import 'celular_real.dart';
import 'cuenta_borrar_real.dart';
import 'cuadre_real.dart';
import 'pagos_real.dart';
import 'salida_real.dart';
import 'division_real.dart';
import 'forma_cobro_real.dart';
import 'principal_real.dart';
import 'san_real.dart';
import 'vigila_sesion.dart';

/// F7: lo que traía el enlace de «Nuevo san» de la portada (`#/nuevo?cuota=…&numeros=…&frecuencia=…&primero=…`) cuando
/// se abrió sin sesión: al entrar se llega a «Nuevo san» con esos datos (igual que `invitacionPendiente`).
DatosCalculadora? nuevoPendiente;

/// F7: los datos de «Nuevo san» que vienen en la dirección: `#/nuevo?cuota=<RD$ entero>&numeros=<n>&frecuencia=
/// <semanal|quincenal|mensual>&primero=<AAAA-MM-DD>`. Sirve la dirección entera o la ruta («/nuevo?cuota=…»). Si falta
/// algo o algo es raro, no hay datos (nulo) y «Nuevo san» abre vacío como siempre: nada se rompe.
DatosCalculadora? datosDeNuevoEnLaDireccion(String? direccion) {
  if (direccion == null || direccion.isEmpty) return null;
  try {
    final String ruta = rutaDeLaDireccion(direccion);
    final int q = ruta.indexOf('?');
    if (q < 0 || ruta.substring(0, q) != '/nuevo') return null;
    final Map<String, String> p = Uri.splitQueryString(ruta.substring(q + 1));
    final String? c = p['cuota'];
    final String? n = p['numeros'];
    final String? f = p['frecuencia'];
    final String? d = p['primero'];
    if (c == null || n == null || f == null || d == null) return null;
    if (!RegExp(r'^\d{1,7}$').hasMatch(c) || !RegExp(r'^\d{1,3}$').hasMatch(n)) return null;
    final int cuota = int.parse(c);
    final int numeros = int.parse(n);
    if (cuota <= 0 || numeros < numerosMinimos || numeros > numerosMaximos) return null;
    final Frecuencia? frecuencia = switch (f) {
      'semanal' => Frecuencia.semanal,
      'quincenal' => Frecuencia.quincenal,
      'mensual' => Frecuencia.mensual,
      _ => null,
    };
    if (frecuencia == null) return null;
    final RegExpMatch? m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(d);
    if (m == null) return null;
    final int a = int.parse(m.group(1)!);
    final int mes = int.parse(m.group(2)!);
    final int dia = int.parse(m.group(3)!);
    final DateTime fecha = DateTime(a, mes, dia);
    if (fecha.year != a || fecha.month != mes || fecha.day != dia) return null;
    return DatosCalculadora(numeros: numeros, cuota: cuota, frecuencia: frecuencia, primerCobro: fecha, comision: 0, moneda: Moneda.dop);
  } catch (_) {
    return null;
  }
}

/// Rutas del modo real (solo se usan si `modoReal`). Las pantallas de la maqueta solo se abren
/// si su ruta está en la lista blanca ([rutaConectada]); las demás rutas de la maqueta abren la
/// hoja «Esto llega en la próxima entrega» ([hoja] verdadero). Devuelve también el nombre de la
/// ruta que de verdad se abre.
({Widget pantalla, String nombre, bool hoja}) pantallaDelModoReal(String ruta,
    [Object? argumentos, List<String> rutasDeLaMaqueta = const <String>[]]) {
  final ({Widget pantalla, String nombre}) r = _pantalla(ruta, argumentos);
  final bool esDeLaMaqueta = rutasDeLaMaqueta.contains(ruta) || ruta.startsWith('/u/') || ruta.startsWith('/d/') || ruta.startsWith('/recordatorios/');
  final bool hoja = sesionReal.actual != null && esDeLaMaqueta && !rutaConectada(ruta);
  return (pantalla: r.pantalla, nombre: hoja ? ruta : r.nombre, hoja: hoja);
}

({Widget pantalla, String nombre}) _pantalla(String ruta, Object? argumentos) {
  final bool haySesion = sesionReal.actual != null;
  // El enlace de invitación se ve con o sin sesión.
  if (ruta.startsWith('/u/') && ruta.length > 3) {
    final Widget w = PantallaInvitacionReal(clave: ruta.substring(3));
    return (pantalla: haySesion ? VigilaSesion(sinSesion: false, child: w) : w, nombre: ruta);
  }
  // El enlace de una división de número: con sesión se ve y se responde; sin ella se recuerda y se pide entrar.
  if (ruta.startsWith('/d/') && ruta.length > 3) {
    final Widget w = PantallaDivisionClaveReal(clave: ruta.substring(3));
    return (pantalla: haySesion ? VigilaSesion(sinSesion: false, child: w) : w, nombre: ruta);
  }
  // Términos y privacidad se leen con o sin sesión.
  if (ruta == '/terminos' || ruta == '/privacidad') {
    final Widget w = PantallaTextoLegalReal(privacidad: ruta == '/privacidad');
    return (pantalla: haySesion ? VigilaSesion(sinSesion: false, child: w) : w, nombre: ruta);
  }
  if (!haySesion) {
    // F7: «Nuevo san» con datos del enlace: se recuerdan y, al entrar, se llega a ellos.
    if (ruta == '/nuevo' && argumentos is DatosCalculadora) nuevoPendiente = argumentos;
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
    case '/pagar':
      // Sin cuota elegida, a Pagos (allí se escoge cuál).
      if (argumentos is ArgumentosPagarReal) {
        return (pantalla: con(PantallaPagarReal(args: argumentos)), nombre: '/pagar');
      }
      return (pantalla: con(const PantallaPrincipalReal(pestana: 2)), nombre: '/pagos');
    case '/validar':
      return (pantalla: con(const PantallaConfirmarReal()), nombre: '/validar');
    case '/cuenta':
      return (pantalla: con(const PantallaCuentaReal()), nombre: '/cuenta');
    case '/salida':
      if (argumentos is String) {
        return (pantalla: con(PantallaSalidaReal(id: argumentos)), nombre: '/salida');
      }
      return (pantalla: con(const PantallaPrincipalReal()), nombre: '/inicio');
    case '/cuadre':
      // Sin san elegido, a Mis sanes.
      if (argumentos is String) {
        return (pantalla: con(PantallaCuadreReal(sanId: argumentos)), nombre: '/cuadre');
      }
      return (pantalla: con(const PantallaPrincipalReal(pestana: 1)), nombre: '/sanes');
    case '/reparto':
      // Sin san elegido, a Mis sanes.
      if (argumentos is String) {
        return (pantalla: con(PantallaReparto(sanId: argumentos)), nombre: '/reparto');
      }
      return (pantalla: con(const PantallaPrincipalReal(pestana: 1)), nombre: '/sanes');
    case '/invitacion':
      return (pantalla: con(const PantallaInvitacionesReal()), nombre: '/invitacion');
    case '/perfil/celular':
      return (pantalla: con(const PantallaCelularReal()), nombre: '/perfil/celular');
    case '/perfil/borrar':
      return (pantalla: con(const PantallaBorrarCuentaReal()), nombre: '/perfil/borrar');
    case '/reportar':
      return (
        pantalla: con(argumentos is ArgumentosReportar
            ? PantallaReportarReal(pantalla: argumentos.pantalla, fallo: argumentos.fallo)
            : PantallaReportarReal(pantalla: argumentos is String ? argumentos : '/perfil')),
        nombre: '/reportar'
      );
    case '/como-te-avisamos':
      return (pantalla: con(const PantallaAvisosTiReal()), nombre: '/como-te-avisamos');
    case '/avisos':
      return (pantalla: con(const PantallaAvisosReal()), nombre: '/avisos');
    case '/unirme':
      return (pantalla: con(const PantallaUnirmeReal()), nombre: '/unirme');
    case '/nuevo':
      return (
        pantalla: con(PantallaNuevoSan(
            restaurar: argumentos == restaurarNuevoSan,
            pasar: argumentos == argumentoPasarSan,
            inicial: argumentos is DatosCalculadora ? argumentos : null,
            excel: argumentos is DatosExcel ? argumentos : null)),
        nombre: '/nuevo'
      );
    case '/importar':
      return (pantalla: con(PantallaImportar(migrar: argumentos == argumentoMigrar)), nombre: '/importar');
    case '/calculadora':
      return (pantalla: con(PantallaCalculadora(primerCobroInicial: argumentos is DateTime ? argumentos : null)), nombre: '/calculadora');
    case '/armar':
    case '/asignar':
      {
        // Armar es de quien organiza, con el san tal como está en el servidor.
        final San? s = argumentos is San ? sanesReales.sanParaArmar(argumentos.id) : null;
        if (s != null && puedeOrganizar(s)) {
          return (pantalla: con(PantallaArmar(san: s)), nombre: '/armar');
        }
        return (pantalla: con(const PantallaPrincipalReal()), nombre: '/inicio');
      }
    case '/migrar':
      {
        // Solo de quien organiza, con un san por migrar y tal como está en el servidor.
        final San? s = argumentos is San ? sanesReales.sanParaArmar(argumentos.id) : null;
        if (s != null && puedeOrganizar(s) && s.porMigrar) {
          return (pantalla: con(PantallaMigrarSan(san: s)), nombre: '/migrar');
        }
        return (pantalla: con(const PantallaPrincipalReal()), nombre: '/inicio');
      }
    case '/llenar':
    case '/invita-enlace':
      {
        // Solo de quien organiza, con el san tal como está en el servidor.
        final Object? a = argumentos;
        final San? base = a is San ? a : (a is ArgumentosInvitaEnlace ? a.san : null);
        final San? s = base == null ? null : sanesReales.sanParaArmar(base.id);
        if (s != null && puedeOrganizar(s)) {
          return ruta == '/llenar'
              ? (pantalla: con(PantallaComoLlenar(san: s)), nombre: '/llenar')
              : (
                  pantalla: con(PantallaInvitaConEnlace(
                      args: ArgumentosInvitaEnlace(s, desdeArmar: a is ArgumentosInvitaEnlace && a.desdeArmar))),
                  nombre: '/invita-enlace'
                );
        }
        return (pantalla: con(const PantallaPrincipalReal()), nombre: '/inicio');
      }
    case '/apariencia':
      return (pantalla: con(const PantallaApariencia()), nombre: '/apariencia');
    case '/sanes':
      return (pantalla: con(const PantallaPrincipalReal(pestana: 1)), nombre: '/sanes');
    case '/pagos':
      return (pantalla: con(const PantallaPrincipalReal(pestana: 2)), nombre: '/pagos');
    case '/perfil':
      return (pantalla: con(const PantallaPrincipalReal(pestana: 3)), nombre: '/perfil');
    default:
      if (ruta.startsWith('/forma-cobro/') && ruta.length > 13) {
        return (pantalla: con(PantallaFormaCobroReal(sanId: ruta.substring(13))), nombre: ruta);
      }
      if (ruta.startsWith('/mi-fecha/') && ruta.length > 10) {
        return (pantalla: con(PantallaMiFechaReal(sanId: ruta.substring(10))), nombre: ruta);
      }
      if (ruta.startsWith('/editar-san/') && ruta.length > 12) {
        return (pantalla: con(PantallaEditarSanReal(sanId: ruta.substring(12))), nombre: ruta);
      }
      if (ruta.startsWith('/tomar-mas/') && ruta.length > 11) {
        return (pantalla: con(PantallaTomarMasReal(sanId: ruta.substring(11))), nombre: ruta);
      }
      if (ruta.startsWith('/division/') && ruta.length > 10) {
        return (pantalla: con(PantallaDivisionReal(id: ruta.substring(10))), nombre: ruta);
      }
      if (ruta.startsWith('/invitaciones/') && ruta.length > 14) {
        return (pantalla: con(PantallaInvitacionesDelSan(sanId: ruta.substring(14))), nombre: ruta);
      }
      if (ruta.startsWith('/san/') && ruta.length > 5) {
        return (pantalla: con(PantallaSanReal(id: ruta.substring(5))), nombre: ruta);
      }
      // Con sesión, todo lo demás es Inicio (las pantallas de muestra no existen en el modo real).
      return (pantalla: con(const PantallaPrincipalReal()), nombre: '/inicio');
  }
}
