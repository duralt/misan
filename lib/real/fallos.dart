import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';

/// Un fallo que se le puede ofrecer reportar a la persona.
class FalloApp {
  const FalloApp({required this.mensaje, required this.pantalla, this.funcion, this.codigo, this.deLaApp = false});

  /// El mensaje del fallo (cortado a 2000).
  final String mensaje;

  /// La ruta donde pasó.
  final String pantalla;

  /// La función del servidor que falló y su código, si se saben.
  final String? funcion;
  final String? codigo;

  /// Verdadero si es una excepción de la app (no un error del servidor).
  final bool deLaApp;

  /// Lo que se manda como detalle: solo ruta, función, código y mensaje (sin datos personales ni montos).
  // idiomas: fuera (lo lee quien revisa los reportes, no la persona)
  String detalle(String version) {
    final String d = <String>[
      'pantalla: $pantalla',
      'versión: $version',
      if (funcion != null) 'función: $funcion',
      if (codigo != null) 'código: $codigo',
      'mensaje: $mensaje',
    ].join('\n');
    return d.length <= 2000 ? d : d.substring(0, 2000);
  }

  /// El detalle para quien todavía no entró: igual que [detalle], pero sin ningún correo ni código de entrada
  /// que el mensaje haya podido arrastrar (la persona los estaba escribiendo en «Entrar»).
  String detalleSinSesion(String version) => detalle(version)
      .replaceAll(RegExp(r'\S*(@|%40)\S*', caseSensitive: false), '[correo]')
      .replaceAll(RegExp(r'(?<!\d)\d{6,}(?!\d)'), '[código]');

  // idiomas: dentro
  /// Dos fallos son «el mismo» si fallan en la misma función con el mismo mensaje.
  String get clave => '${funcion ?? (deLaApp ? 'app' : 'servidor')}|$mensaje'; // idiomas: no
}

/// Verdadero si un error del servidor cuenta como fallo que se ofrece reportar: no es de red, ni sesión
/// vencida, ni función que no existe, y no es una regla del san.
bool esFalloDelServidor(ErrorDeServidor e) => !e.sinRed && !e.sesionVencida && !e.funcionNoExiste && !e.frenado && !e.esRegla;

/// Recibe los fallos (del servidor y de la app), decide si se le pregunta a la persona y guarda el último.
/// Una franja discreta, como máximo una por minuto y nunca dos a la vez.
class Fallos extends ChangeNotifier {
  /// Apagado por defecto; la app lo enciende en la versión conectada.
  bool activo = false;

  /// De dónde sale la hora (las pruebas la cambian).
  DateTime Function() ahora = DateTime.now;

  /// De dónde sale la ruta actual.
  String Function() pantalla = () => '/';

  /// El fallo que se está ofreciendo reportar (nulo si no hay franja).
  FalloApp? pendiente;

  /// El último fallo recibido, ofrecido o no.
  FalloApp? ultimo;

  DateTime? _ultimaFranja;
  String? _claveAnterior;
  final Set<String> _descartados = <String>{};

  static const Duration entreFranjas = Duration(minutes: 1);

  /// Cuánto se queda la franja si nadie la toca.
  static const Duration duraFranja = Duration(seconds: 12);

  /// Verdadero mientras se manda un reporte sin sesión: lo que falle ahí no abre otra franja (sería un bucle).
  bool _enviandoReporte = false;

  /// Corre [envio] (el reporte de un fallo) sin que sus propios fallos se registren ni se ofrezcan.
  Future<T> sinRegistrar<T>(Future<T> Function() envio) async {
    _enviandoReporte = true;
    try {
      return await envio();
    } finally {
      _enviandoReporte = false;
    }
  }

  /// Un error del servidor llegó a la app.
  void alErrorDelServidor(ErrorDeServidor e) {
    if (!activo || _enviandoReporte || e.sinRed || e.frenado || e.sesionVencida || e.funcionNoExiste) return;
    final FalloApp f = FalloApp(
      mensaje: _cortar(e.original),
      pantalla: pantalla(),
      funcion: e.funcion,
      codigo: e.codigo,
    );
    final bool repetido = _claveAnterior == f.clave;
    _claveAnterior = f.clave;
    ultimo = f;
    // Un fallo, o la misma acción fallando dos veces seguidas aunque sea por una regla.
    if (esFalloDelServidor(e) || repetido) _ofrecer(f);
  }

  /// Una excepción que nadie atrapó.
  void alExcepcion(Object error) {
    if (!activo || _enviandoReporte) return;
    final FalloApp f = FalloApp(mensaje: _cortar('$error'), pantalla: pantalla(), deLaApp: true);
    _claveAnterior = f.clave;
    ultimo = f;
    _ofrecer(f);
  }

  void _ofrecer(FalloApp f) {
    if (pendiente != null || _descartados.contains(f.clave)) return;
    final DateTime t = ahora();
    final DateTime? u = _ultimaFranja;
    if (u != null && t.difference(u) < entreFranjas) return;
    _ultimaFranja = t;
    pendiente = f;
    notifyListeners();
  }

  /// «No»: se cierra y ese mismo fallo no vuelve a salir.
  void descartar() {
    final FalloApp? f = pendiente;
    if (f == null) return;
    _descartados.add(f.clave);
    pendiente = null;
    notifyListeners();
  }

  /// La franja se fue sola (nadie la tocó): no cuenta como «No», así que ese fallo puede volver a ofrecerse.
  void alIrseSola() {
    if (pendiente == null) return;
    pendiente = null;
    notifyListeners();
  }

  /// Se cambió de pantalla: la franja de un fallo de otra pantalla ya no tiene sentido.
  void alCambiarDePantalla(String? ruta) {
    final FalloApp? f = pendiente;
    if (f == null || ruta == null || ruta == f.pantalla) return;
    alIrseSola();
  }

  /// «Reportar»: la franja se va (el reporte lo arma la pantalla de reportes).
  FalloApp? tomar() {
    final FalloApp? f = pendiente;
    pendiente = null;
    if (f != null) _descartados.add(f.clave);
    notifyListeners();
    return f;
  }

  /// ¿Se ofreció una franja hace menos de [minutos]? (la hoja de opinión no se pone encima de un fallo).
  bool franjaReciente([int minutos = 10]) {
    final DateTime? u = _ultimaFranja;
    return pendiente != null || (u != null && ahora().difference(u) < Duration(minutes: minutos));
  }

  void limpiar() {
    pendiente = null;
    ultimo = null;
    _ultimaFranja = null;
    _claveAnterior = null;
    _descartados.clear();
    notifyListeners();
  }

  static String _cortar(String s) => s.length <= 2000 ? s : s.substring(0, 2000);
}

final Fallos fallos = Fallos();
