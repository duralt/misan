import 'dart:async';

import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';

/// Estado de la sesión del modo real. Las pantallas lo escuchan; las acciones van por aquí.
class EstadoSesion extends ChangeNotifier {
  SesionReal? actual;
  bool cargando = false;
  String? error;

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
      _poner(errorNuevo: 'Escribe un correo válido.');
      return false;
    }
    _poner(cargandoNuevo: true, limpiarError: true);
    try {
      await servidor.pedirCodigo(limpio);
      correoPedido = limpio;
      _poner(cargandoNuevo: false);
      return true;
    } on ErrorDeServidor catch (e) {
      _poner(cargandoNuevo: false, errorNuevo: e.mensaje);
      return false;
    }
  }

  /// Entra con el código del correo pedido. Falso si ya hay una llamada en curso o si falla.
  Future<bool> entrar(String codigo) async {
    if (cargando) return false;
    final String? correo = correoPedido;
    if (correo == null) {
      _poner(errorNuevo: 'Pide primero el código.');
      return false;
    }
    _poner(cargandoNuevo: true, limpiarError: true);
    try {
      actual = await servidor.entrarConCodigo(correo, codigo.trim());
      _poner(cargandoNuevo: false);
      return true;
    } on ErrorDeServidor catch (e) {
      _poner(cargandoNuevo: false, errorNuevo: e.mensaje);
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
      _poner(cargandoNuevo: false, errorNuevo: e.mensaje);
    }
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

/// La sesión del modo real (global, como `estado` en la maqueta).
final EstadoSesion sesionReal = EstadoSesion();
