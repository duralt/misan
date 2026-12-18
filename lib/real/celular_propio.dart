import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';
import 'sesion_real.dart';

// El celular de la persona de la sesión (versión conectada): se lee una vez al cargar Inicio y
// al guardar. Armar lo usa para no dejar que se ponga el mismo número a otra persona.

class CelularPropio extends ChangeNotifier {
  /// El celular en E.164, o nulo si no hay (o todavía no se leyó).
  String? telefono;
  bool validado = false;

  /// Ya se leyó del servidor (con o sin celular).
  bool leido = false;

  /// El servidor respondió `mi_celular` con una lista (conoce la función): solo entonces el registro pide el celular.
  bool servidorLoDa = false;

  /// El servidor todavía no tiene las funciones del celular: se enseña «Esto llega en la próxima entrega».
  bool noDisponible = false;

  Future<void>? _enCurso;
  bool _vigilando = false;

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  /// Lee el celular. Sin llamadas dobles; los errores no se enseñan (Perfil sigue sin celular).
  Future<void> cargar() => _enCurso ??= _leer().whenComplete(() => _enCurso = null);

  Future<void> _leer() async {
    if (!_vigilando) {
      _vigilando = true;
      sesionReal.addListener(_alCambiarSesion);
    }
    try {
      final Object? r = await vigilarSesion(() => servidor.rpc('mi_celular'));
      final List<Object?> filas = r is List ? r : const <Object?>[];
      final Object? f = filas.isEmpty ? null : filas.first;
      if (f is Map && f['telefono'] != null && '${f['telefono']}'.isNotEmpty) {
        telefono = '${f['telefono']}';
        validado = validadoPorWa ?? f['validado'] == true;
      } else {
        telefono = null;
        validado = false;
      }
      noDisponible = false;
      servidorLoDa = r is List;
      leido = true;
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) noDisponible = true;
    }
    notifyListeners();
  }

  /// Guarda [e164] (vacío lo borra). Devuelve el error para enseñar, o nulo si salió bien.
  /// Con `funcionNoExiste` deja `noDisponible` y devuelve nulo (la pantalla enseña la hoja).
  Future<String?> guardar(String e164) async {
    try {
      final Object? r = await vigilarSesion(
          () => servidor.rpc('guardar_mi_telefono', <String, Object?>{'p_telefono': e164}));
      final String guardado = r == null ? '' : '$r';
      telefono = guardado.isEmpty ? null : guardado;
      validado = false;
      validadoPorWa = null;
      leido = true;
      noDisponible = false;
      notifyListeners();
      return null;
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) {
        noDisponible = true;
        notifyListeners();
        return null;
      }
      return e.sesionVencida ? null : e.mensaje;
    }
  }

  /// Lo último que dijo `wa_estado` del celular (0.38.1); nulo si no lo dijo. Manda sobre `mi_celular` aunque llegue
  /// antes que él.
  bool? validadoPorWa;

  /// Lo que dice `wa_estado` del celular (0.38.1). Solo se ve si hay un celular guardado.
  void fijarValidado(bool v) {
    validadoPorWa = v;
    if (telefono == null || validado == v) return;
    validado = v;
    notifyListeners();
  }

  void limpiar() {
    telefono = null;
    validado = false;
    validadoPorWa = null;
    leido = false;
    servidorLoDa = false;
    noDisponible = false;
    notifyListeners();
  }
}

/// El celular propio del modo real (global, como `sanesReales`).
final CelularPropio celularPropio = CelularPropio();
