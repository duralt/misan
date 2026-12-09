import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../almacen/almacen_base.dart';
import '../datos.dart' show San, sanPorId;
import '../version/version.dart';
import '../widgets/franja_fallo.dart' show claveNavegador;
import 'acciones_reales.dart' show buscarBorradorArmar;
import 'sanes_reales.dart';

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
  const Arranque._(this.tipo, this.ruta, this.san);

  const Arranque.ninguno() : this._(TipoArranque.ninguno, '', null);

  /// [ruta]: la pantalla donde estaba la persona; [san]: el san que estaba armando (solo en `/armar`).
  const Arranque.deGolpe(String ruta, {String? san}) : this._(TipoArranque.deGolpe, ruta, san);

  const Arranque.alVolver(String ruta, {String? san}) : this._(TipoArranque.alVolver, ruta, san);

  final TipoArranque tipo;
  final String ruta;
  final String? san;
}

/// La caja negra: apunta en el navegador (clave `misan_caja`) en qué pantalla está la persona y cuándo
/// fue la última señal de vida, para saber al arrancar si la página se reinició de golpe.
/// No guarda nombres, montos ni teléfonos: solo ruta, hora, versión y si la pestaña estaba oculta.
/// Cualquier fallo del almacén se ignora: nunca debe romper el arranque.
class CajaNegra {
  CajaNegra({AlmacenLocal? almacen, DateTime Function()? ahora, String? version})
      : almacen = almacen ?? const AlmacenNulo(),
        ahora = ahora ?? DateTime.now,
        version = version ?? versionCompilada;

  AlmacenLocal almacen;
  DateTime Function() ahora;
  String version;

  static const String clave = 'misan_caja';

  /// Cada cuánto se apunta la señal de vida mientras la pestaña se ve.
  static const Duration entreLatidos = Duration(seconds: 20);

  /// Hasta cuándo un reinicio con la pestaña a la vista cuenta como «de golpe».
  static const Duration limiteDeGolpe = Duration(seconds: 90);

  /// Hasta cuándo se reabre lo que había (la hora más vieja que se tiene en cuenta).
  static const Duration limiteAlVolver = Duration(minutes: 30);

  String _ruta = '/';
  String? _san;
  bool _oculto = false;
  Timer? _reloj;

  /// Lee cómo se cerró la vez anterior.
  /// Se llama una sola vez, antes de apuntar nada de esta vez.
  Arranque leerArranque() {
    try {
      final String? crudo = almacen.leer(clave);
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
      final Object? sanCrudo = m['san'];
      final String? san = sanCrudo is String && sanCrudo.isNotEmpty ? sanCrudo : null;
      if (m['oculto'] == true) return Arranque.alVolver(ruta, san: san);
      if (edad <= limiteDeGolpe) return Arranque.deGolpe(ruta, san: san);
      return const Arranque.ninguno();
    } catch (_) {
      return const Arranque.ninguno();
    }
  }

  /// Armar avisa qué san está armando la persona (nulo al salir).
  void armando(String? sanId) {
    _san = sanId;
    _escribir();
  }

  /// La persona cambió de pantalla.
  void rutaCambio(String? ruta) {
    if (ruta == null || ruta.isEmpty) return;
    _ruta = ruta;
    // El san de Armar solo vale mientras se está en Armar.
    if (ruta != '/armar') _san = null;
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
          if (_san != null) 'san': _san,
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

/// Clave donde «Nuevo san» deja lo escrito para recuperarlo tras recargar la página.
const String claveBorradorNuevo = 'misan_borrador_nuevo';

/// Lo que se le dice a «/nuevo» para que recupere lo escrito antes de recargar.
const String restaurarNuevoSan = 'restaurar';

/// La caja de la app (la de las pruebas se cambia con [CajaNegra.almacen]).
final CajaNegra cajaNegra = CajaNegra();

// ---------- Reabrir donde estaba ----------

/// A dónde se reabre una ruta en frío (sin argumentos de objeto): ella misma o la más cercana que sí se
/// puede abrir sola. Nulo si no se reconoce (entrar, invitaciones…: no se reabre nada).
String? rutaParaReabrir(String ruta) {
  if (ruta == '/nuevo') return ruta;
  if (ruta == '/sanes' || ruta == '/pagos' || ruta == '/perfil' || ruta == '/avisos' || ruta == '/inicio') return ruta;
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

/// Lo que se reabre al arrancar: las rutas (Inicio debajo).
class Reapertura {
  const Reapertura({required this.arranque, required this.destino, this.sanId});

  final Arranque arranque;

  /// Estaba armando este san: Armar se abre con Inicio debajo cuando se sabe si el san sigue en formación.
  final String? sanId;

  /// La ruta que se abre (la misma de antes o la más cercana que se puede abrir en frío).
  final String destino;

  /// Las rutas que se ponen al arrancar: Inicio y encima el destino.
  List<String> get rutas =>
      destino == '/inicio' || sanId != null ? const <String>['/inicio'] : <String>['/inicio', destino];
}

/// Decide qué reabrir. Nulo si no hay nada que reabrir: arranque sin caja, enlace de invitación en
/// la dirección (siempre gana), sin sesión, o una pantalla que no se reconoce. De golpe o al volver,
/// se reabre igual y en silencio.
Reapertura? planearReapertura(Arranque a, {required bool haySesion, String? enlace}) {
  if (a.tipo == TipoArranque.ninguno || enlace != null || !haySesion) return null;
  final String? destino = rutaParaReabrir(a.ruta);
  if (destino == null) return null;
  // Armar de un san conocido: se reabre Armar de ese san (si el san ya no sirve, Mis sanes).
  if (a.ruta == '/armar' && a.san != null) return Reapertura(arranque: a, destino: '/armar', sanId: a.san);
  return Reapertura(arranque: a, destino: destino);
}

/// Reabre Armar del san [sanId] sobre Inicio, igual que «Seguir» en «Sin terminar»: lee los sanes, busca
/// su borrador y abre Armar con lo guardado. Si el san ya no existe o ya no está en formación, abre Mis sanes.
Future<void> reabrirArmar(String sanId) async {
  NavigatorState? nav() => claveNavegador.currentState;
  try {
    if (!sanesReales.cargado) await sanesReales.cargar();
    final San? san = sanPorId(sanId);
    if (san == null || sanesReales.estadoDe[san.id] != 'formando') {
      nav()?.pushNamed('/sanes');
      return;
    }
    await buscarBorradorArmar(san);
    nav()?.pushNamed('/armar', arguments: san);
  } catch (_) {
    nav()?.pushNamed('/sanes');
  }
}
