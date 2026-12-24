import 'dart:async';

import 'package:flutter/foundation.dart';

import '../almacen/almacen_base.dart';
import '../idioma.dart';
import '../servidor/servidor.dart';
import 'fallos.dart';

/// Estado de la sesión del modo real. Las pantallas lo escuchan; las acciones van por aquí.
class EstadoSesion extends ChangeNotifier {
  SesionReal? actual;
  bool cargando = false;
  String? error;

  /// Aviso en «Entrar» cuando la sesión venció (no es un error de lo que la persona hizo).
  String? aviso;

  /// Correo al que se pidió el último código (la pantalla del código lo usa).
  String? correoPedido;

  StreamSubscription<SesionReal?>? _suscripcion;

  /// Lee la sesión que ya hubiera y se queda atento a los cambios (sesión vencida o cerrada).
  /// Se llama una vez al arrancar el modo real, con [servidor] ya puesto.
  void iniciar() {
    _suscripcion?.cancel();
    actual = servidor.sesion;
    cargando = false;
    error = null;
    aviso = null;
    correoPedido = null;
    _suscripcion = servidor.cambiosDeSesion.listen((SesionReal? s) {
      if (identical(s, actual)) return;
      actual = s;
      notifyListeners();
    });
    notifyListeners();
  }

  static final RegExp _correoValido = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  void _poner({bool? cargandoNuevo, String? errorNuevo, bool limpiarError = false}) {
    if (cargandoNuevo != null) cargando = cargandoNuevo;
    if (limpiarError) error = null;
    if (errorNuevo != null) error = errorNuevo;
    notifyListeners();
  }

  /// Manda el código al correo. Falso si el correo no vale, si ya hay una llamada en curso o si falla.
  Future<bool> pedir(String correo) async {
    if (cargando) return false;
    final String limpio = correo.trim();
    if (limpio.isEmpty || !_correoValido.hasMatch(limpio)) {
      _poner(errorNuevo: tr('Escribe un correo válido.'));
      return false;
    }
    aviso = null;
    _poner(cargandoNuevo: true, limpiarError: true);
    try {
      await servidor.pedirCodigo(limpio, idioma: idiomaEnUso.value.codigo);
      correoPedido = limpio;
      _poner(cargandoNuevo: false);
      return true;
    } on ErrorDeServidor catch (e) {
      _poner(cargandoNuevo: false, errorNuevo: e.mensaje);
      // Solo un fallo de verdad se le ofrece a la persona; un código malo, la falta de red o el freno no.
      if (esFalloDelServidor(e)) fallos.alErrorDelServidor(e);
      return false;
    }
  }

  /// Entra con el código del correo pedido. Falso si ya hay una llamada en curso o si falla.
  Future<bool> entrar(String codigo) async {
    if (cargando) return false;
    final String? correo = correoPedido;
    if (correo == null) {
      _poner(errorNuevo: tr('Pide primero el código.'));
      return false;
    }
    _poner(cargandoNuevo: true, limpiarError: true);
    try {
      actual = await servidor.entrarConCodigo(correo, codigo.trim());
      aviso = null;
      _poner(cargandoNuevo: false);
      return true;
    } on ErrorDeServidor catch (e) {
      _poner(cargandoNuevo: false, errorNuevo: e.mensaje);
      // Solo un fallo de verdad se le ofrece a la persona; un código malo, la falta de red o el freno no.
      if (esFalloDelServidor(e)) fallos.alErrorDelServidor(e);
      return false;
    }
  }

  Future<void> salir() async {
    if (cargando) return;
    _poner(cargandoNuevo: true, limpiarError: true);
    try {
      await servidor.salir();
      actual = null;
      correoPedido = null;
      _poner(cargandoNuevo: false);
    } on ErrorDeServidor catch (e) {
      if (e.sesionVencida) {
        // Ya estaba cerrada del lado del servidor: queda cerrada también aquí.
        actual = null;
        correoPedido = null;
        _poner(cargandoNuevo: false);
        return;
      }
      _poner(cargandoNuevo: false, errorNuevo: e.mensaje);
    }
  }

  /// `borrar_mi_cuenta`. Si el servidor dice que no, el error sube tal cual. Si sale bien, se cierra la
  /// sesión local (sin pedirle nada más a la cuenta que ya no existe) y queda el aviso para Entrar.
  Future<void> borrarMiCuenta() async {
    await servidor.rpc('borrar_mi_cuenta');
    actual = null;
    correoPedido = null;
    cargando = false;
    error = null;
    aviso = tr('Tu cuenta se borró.');
    // La sesión del navegador ya no vale: se cierra sin esperar y sin importar si falla.
    servidor.salir().then<void>((_) {}, onError: (Object _) {});
    notifyListeners();
  }

  /// La sesión ya no vale: se cierra la local y las pantallas llevan a «Entrar» con el aviso.
  void vencida() {
    if (actual == null && aviso != null) return;
    actual = null;
    correoPedido = null;
    cargando = false;
    aviso = tr('Tu sesión venció. Entra otra vez.');
    // Se intenta cerrar también en el servidor; si ya no vale, da igual.
    servidor.salir().then<void>((_) {}, onError: (Object _) {});
    notifyListeners();
  }

  /// Borra el error que se estaba enseñando. Con [avisar] falso no repinta (para initState).
  void olvidarError({bool avisar = true}) {
    if (error == null) return;
    error = null;
    if (avisar) notifyListeners();
  }

  @override
  void dispose() {
    _suscripcion?.cancel();
    super.dispose();
  }
}

/// La clave de la invitación que se estaba viendo sin sesión: al entrar se vuelve a ella.
String? invitacionPendiente;

AlmacenLocal _almacenInvitacion = const AlmacenNulo();

/// Dónde se guarda el código de una invitación sin terminar (el almacenamiento del navegador).
void usarAlmacenDeInvitacion(AlmacenLocal a) => _almacenInvitacion = a;

const String _claveInvitacionGuardada = 'misan.real.invitacion';

/// El código (o la clave) de una invitación abierta y sin terminar, guardado en el navegador. Solo
/// el código: nada del san. Nulo si no hay.
String? get invitacionGuardada {
  final String? c = _almacenInvitacion.leer(_claveInvitacionGuardada);
  return c == null || c.isEmpty ? null : c;
}

/// Guarda (o borra, con nulo) la invitación sin terminar.
void guardarInvitacion(String? codigo) => _almacenInvitacion.guardar(_claveInvitacionGuardada, codigo ?? '');

/// La sesión del modo real (global, como `estado` en la maqueta).
final EstadoSesion sesionReal = EstadoSesion();

/// Llama al servidor; si la sesión venció, cierra la local (la app va a «Entrar») y deja pasar el error.
Future<T> vigilarSesion<T>(Future<T> Function() llamada) async {
  try {
    return await llamada();
  } on ErrorDeServidor catch (e) {
    if (e.sesionVencida) sesionReal.vencida();
    fallos.alErrorDelServidor(e);
    rethrow;
  }
}
