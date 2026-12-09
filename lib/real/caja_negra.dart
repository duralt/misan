import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../almacen/almacen_base.dart';
import '../datos.dart' show San, puedeOrganizar, sanPorId;
import '../version/version.dart';
import 'acciones_reales.dart' show reportarProblemaReal;
import 'agente.dart';

/// Cómo arrancó la app respecto a la vez anterior.
enum TipoArranque {
  /// Primera vez, otra versión o hace mucho: no hay nada que devolver.
  ninguno,

  /// La página se reinició con la pestaña a la vista (sin que la persona la cerrara).
  deGolpe,

  /// La pestaña estaba oculta (la persona se fue y volvió): se reabre en silencio.
  alVolver,
}

/// Lo que dice la caja negra al arrancar.
class Arranque {
  const Arranque._(this.tipo, this.ruta, this.segundos, this.errorJs);

  const Arranque.ninguno() : this._(TipoArranque.ninguno, '', 0, null);

  /// [ruta]: la pantalla donde estaba; [segundos]: desde el último latido; [errorJs]: el último error
  /// de JavaScript de esos minutos, si hubo.
  const Arranque.deGolpe(String ruta, {int segundos = 0, String? errorJs})
      : this._(TipoArranque.deGolpe, ruta, segundos, errorJs);

  const Arranque.alVolver(String ruta, {int segundos = 0, String? errorJs})
      : this._(TipoArranque.alVolver, ruta, segundos, errorJs);

  final TipoArranque tipo;
  final String ruta;
  final int segundos;
  final String? errorJs;
}

/// La caja negra: apunta en el navegador (clave `misan_caja`) en qué pantalla está la persona y cuándo
/// fue la última señal de vida, para saber al arrancar si la página se reinició de golpe.
/// No guarda nombres, montos ni teléfonos: solo ruta, hora, versión y si la pestaña estaba oculta.
/// Cualquier fallo del almacén se ignora: nunca debe romper el arranque.
class CajaNegra {
  CajaNegra({AlmacenLocal? almacen, DateTime Function()? ahora, String? version, String Function()? navegador})
      : almacen = almacen ?? const AlmacenNulo(),
        ahora = ahora ?? DateTime.now,
        version = version ?? versionCompilada,
        navegador = navegador ?? agenteDelNavegador;

  AlmacenLocal almacen;
  DateTime Function() ahora;
  String version;
  String Function() navegador;

  static const String clave = 'misan_caja';
  static const String claveErrorJs = 'misan_error_js';

  /// Cada cuánto se apunta la señal de vida mientras la pestaña se ve.
  static const Duration entreLatidos = Duration(seconds: 20);

  /// Hasta cuándo un reinicio con la pestaña a la vista cuenta como «de golpe».
  static const Duration limiteDeGolpe = Duration(seconds: 90);

  /// Hasta cuándo se reabre lo que había (la hora más vieja que se tiene en cuenta).
  static const Duration limiteAlVolver = Duration(minutes: 30);

  String _ruta = '/';
  bool _oculto = false;
  Timer? _reloj;

  /// Lee cómo se cerró la vez anterior (y borra el último error de JavaScript, que ya se usó).
  /// Se llama una sola vez, antes de apuntar nada de esta vez.
  Arranque leerArranque() {
    try {
      final String? errorCrudo = almacen.leer(claveErrorJs);
      final String? crudo = almacen.leer(clave);
      if (errorCrudo != null && errorCrudo.isNotEmpty) almacen.guardar(claveErrorJs, '');
      if (crudo == null || crudo.isEmpty) return const Arranque.ninguno();
      final Object? m = jsonDecode(crudo);
      if (m is! Map<String, Object?>) return const Arranque.ninguno();
      final Object? ruta = m['ruta'];
      final Object? hora = m['hora'];
      if (ruta is! String || ruta.isEmpty || hora is! int || m['version'] != version) {
        return const Arranque.ninguno();
      }
      final DateTime cuando = DateTime.fromMillisecondsSinceEpoch(hora);
      final Duration edad = ahora().difference(cuando);
      if (edad.isNegative || edad > limiteAlVolver) return const Arranque.ninguno();
      final String? error = _errorReciente(errorCrudo, cuando);
      if (m['oculto'] == true) return Arranque.alVolver(ruta, segundos: edad.inSeconds, errorJs: error);
      if (edad <= limiteDeGolpe) return Arranque.deGolpe(ruta, segundos: edad.inSeconds, errorJs: error);
      return const Arranque.ninguno();
    } catch (_) {
      return const Arranque.ninguno();
    }
  }

  /// El error de JavaScript, solo si ocurrió en los 2 minutos antes del último latido (o después).
  String? _errorReciente(String? crudo, DateTime ultimoLatido) {
    if (crudo == null || crudo.isEmpty) return null;
    try {
      final Object? m = jsonDecode(crudo);
      if (m is! Map<String, Object?>) return null;
      final Object? msg = m['msg'];
      final Object? hora = m['hora'];
      if (msg is! String || msg.isEmpty || hora is! int) return null;
      final DateTime cuando = DateTime.fromMillisecondsSinceEpoch(hora);
      if (cuando.isBefore(ultimoLatido.subtract(const Duration(minutes: 2)))) return null;
      return msg.length <= 200 ? msg : msg.substring(0, 200);
    } catch (_) {
      return null;
    }
  }

  /// La persona cambió de pantalla.
  void rutaCambio(String? ruta) {
    if (ruta == null || ruta.isEmpty) return;
    _ruta = ruta;
    _escribir();
  }

  /// Señal de vida: solo si la pestaña se ve (una pestaña oculta no late).
  void latir() {
    if (_oculto) return;
    _escribir();
  }

  /// La pestaña se ocultó o se cerró la página.
  void ocultar() {
    _oculto = true;
    _escribir();
  }

  /// La pestaña volvió a verse.
  void mostrar() {
    _oculto = false;
    _escribir();
  }

  void _escribir() {
    try {
      almacen.guardar(
        clave,
        jsonEncode(<String, Object?>{
          'ruta': _ruta,
          'hora': ahora().millisecondsSinceEpoch,
          'version': version,
          'oculto': _oculto,
        }),
      );
    } catch (_) {}
  }

  /// Empieza a latir cada 20 s y a enterarse de cuándo la pestaña se oculta (solo la app real).
  void empezar() {
    _reloj?.cancel();
    _reloj = Timer.periodic(entreLatidos, (Timer _) => latir());
    WidgetsBinding.instance.addObserver(_VistaDeLaPestana(this));
    _escribir();
  }
}

class _VistaDeLaPestana with WidgetsBindingObserver {
  _VistaDeLaPestana(this.caja);

  final CajaNegra caja;

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    switch (estado) {
      case AppLifecycleState.resumed:
        caja.mostrar();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        caja.ocultar();
      case AppLifecycleState.inactive:
        break;
    }
  }
}

/// La caja de la app (la de las pruebas se cambia con [CajaNegra.almacen]).
final CajaNegra cajaNegra = CajaNegra();

/// Clave donde «Nuevo san» (modo real) deja lo escrito para recuperarlo tras un reinicio de la página.
const String claveBorradorNuevo = 'misan_borrador_nuevo';

/// Lo que se le dice a «/nuevo» para que recupere lo escrito antes del reinicio.
const String restaurarNuevoSan = 'restaurar';

/// Verdadero si «Nuevo san» dejó lo escrito para seguir.
bool borradorNuevoGuardado() => (cajaNegra.almacen.leer(claveBorradorNuevo) ?? '').isNotEmpty;

// ---------- Reabrir donde estaba ----------

/// A dónde se reabre una ruta en frío (sin argumentos de objeto) y cuál es el nombre legible de la pantalla.
/// Nulo si la ruta no se reconoce (entrar, invitaciones…: no se reabre ni se avisa).
String? rutaParaReabrir(String ruta) {
  if (ruta == '/sanes' || ruta == '/pagos' || ruta == '/perfil' || ruta == '/avisos' || ruta == '/inicio') return ruta;
  if (ruta == '/nuevo') return ruta;
  if (ruta.startsWith('/san/') && ruta.length > 5) return ruta;
  // Pantallas que piden un objeto (un san, una cuota): se vuelve a la lista de donde se llega.
  switch (ruta) {
    case '/armar':
    case '/asignar':
    case '/cuadre':
    case '/salida':
    case '/unirme':
    case '/invitacion':
      return '/sanes';
    case '/pagar':
    case '/validar':
      return '/pagos';
    case '/admin':
    case '/apariencia':
    case '/cuenta':
    case '/reportar':
    case '/perfil/celular':
    case '/perfil/borrar':
      return '/perfil';
  }
  return null;
}

/// El nombre de la pantalla en español, para decírselo a la persona. Nulo si no se reconoce.
String? nombreDePantalla(String ruta) {
  if (ruta.startsWith('/san/') && ruta.length > 5) {
    final San? s = sanPorId(ruta.substring(5));
    if (s == null) return 'un san';
    return puedeOrganizar(s) ? 'el san ${s.nombre} · organizas tú' : 'el san ${s.nombre}';
  }
  switch (ruta) {
    case '/inicio':
      return 'Inicio';
    case '/sanes':
      return 'Mis sanes';
    case '/pagos':
      return 'Pagos';
    case '/perfil':
      return 'Perfil';
    case '/avisos':
      return 'Avisos';
    case '/nuevo':
      return 'Nuevo san';
    case '/armar':
    case '/asignar':
      return 'Armar el san';
    case '/cuadre':
      return 'Cuadre del san';
    case '/salida':
      return 'Salida de un san';
    case '/unirme':
      return 'Unirme a un san';
    case '/invitacion':
      return 'Invitar a tu gente';
    case '/pagar':
      return 'Pagar una cuota';
    case '/validar':
      return 'Confirmar pagos';
    case '/admin':
      return 'Administración';
    case '/apariencia':
      return 'Apariencia';
    case '/cuenta':
      return 'Tu cuenta';
    case '/reportar':
      return 'Reportar un problema';
    case '/perfil/celular':
      return 'Tu celular';
    case '/perfil/borrar':
      return 'Borrar tu cuenta';
  }
  return null;
}

/// Lo que se reabre al arrancar: las rutas (Inicio debajo) y lo que se le dice a la persona.
class Reapertura {
  const Reapertura({required this.arranque, required this.destino, required this.conBorrador});

  final Arranque arranque;

  /// La ruta que se abre (la misma de antes o la más cercana que se puede abrir en frío).
  final String destino;

  /// Verdadero si estaba en «Nuevo san» y quedó lo escrito para seguir.
  final bool conBorrador;

  /// Se reabrió justo la misma pantalla.
  bool get mismaPantalla => destino == arranque.ruta;

  /// Las rutas que se ponen al arrancar: Inicio y encima el destino.
  List<String> get rutas => destino == '/inicio' ? const <String>['/inicio'] : <String>['/inicio', destino];

  /// Solo «de golpe» avisa; al volver se reabre en silencio.
  bool get avisa => arranque.tipo == TipoArranque.deGolpe;
}

/// Decide qué reabrir. Nulo si no hay que reabrir nada: arranque sin caja, enlace de invitación en
/// la dirección (siempre gana), sin sesión, o una pantalla que no se reconoce.
Reapertura? planearReapertura(Arranque a, {required bool haySesion, String? enlace, bool hayBorrador = false}) {
  if (a.tipo == TipoArranque.ninguno || enlace != null || !haySesion) return null;
  final String? destino = rutaParaReabrir(a.ruta);
  if (destino == null) return null;
  return Reapertura(arranque: a, destino: destino, conBorrador: destino == '/nuevo' && hayBorrador);
}

/// El aviso «MiSan se cerró de golpe» (uno solo por arranque).
class AvisoDeCierre extends ChangeNotifier {
  Reapertura? _reapertura;
  bool _enviado = false;

  /// Lo que se está avisando, o nulo si no hay aviso.
  Reapertura? get reapertura => _reapertura;

  /// Ya se mandó el reporte («Gracias. Ya lo recibimos.»).
  bool get enviado => _enviado;

  bool _yaSeMostro = false;

  void mostrar(Reapertura r) {
    if (_yaSeMostro) return;
    _yaSeMostro = true;
    _reapertura = r;
    _enviado = false;
    notifyListeners();
  }

  /// «No» o cerrar: no vuelve a salir.
  void cerrar() {
    _reapertura = null;
    notifyListeners();
  }

  /// Para las pruebas: deja todo como al abrir la app.
  void limpiar() {
    _reapertura = null;
    _enviado = false;
    _yaSeMostro = false;
  }

  /// El texto del cuerpo, con el nombre de la pantalla en español.
  String cuerpo() {
    final Reapertura? r = _reapertura;
    if (r == null) return '';
    if (r.conBorrador) return 'Lo que llevabas del san quedó guardado y lo abrimos para que sigas.';
    final String nombre = nombreDePantalla(r.arranque.ruta) ?? 'MiSan';
    return r.mismaPantalla ? 'Te devolvimos a donde estabas: $nombre.' : 'Estabas en: $nombre. No pudimos devolverte ahí.';
  }

  /// Lo que se manda como detalle: solo reinicio, ruta, segundos, navegador y el último error de JS.
  String detalle() {
    final Arranque? a = _reapertura?.arranque;
    if (a == null) return '';
    String ua = cajaNegra.navegador();
    if (ua.length > 120) ua = ua.substring(0, 120);
    final String d = <String>[
      'reinicio de golpe',
      'ruta: ${a.ruta}',
      'segundos desde el último latido: ${a.segundos}',
      'navegador: $ua',
      if (a.errorJs != null) 'último error de JavaScript: ${a.errorJs}',
    ].join('\n');
    return d.length <= 2000 ? d : d.substring(0, 2000);
  }

  /// «Reportar»: manda el detalle y da las gracias. Si el servidor lo rechaza (tope de reportes), no se muestra error.
  Future<void> reportar() async {
    final Arranque? a = _reapertura?.arranque;
    if (a == null) return;
    final String d = detalle();
    _enviado = true;
    notifyListeners();
    try {
      await reportarProblemaReal('', a.ruta, versionCompilada, detalle: d);
    } catch (_) {
      // Sin error a la vista: el aviso ya dio las gracias.
    }
  }
}

final AvisoDeCierre avisoDeCierre = AvisoDeCierre();
