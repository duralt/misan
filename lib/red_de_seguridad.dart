import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';

import 'idioma.dart';
import 'real/fallos.dart';
import 'real/registro_errores.dart';
import 'tema.dart' show claveAvisos;
import 'package:flutter/material.dart';

/// Una excepción que nadie atrapó dentro de un toque no puede dejar la pantalla muda: se dice con un aviso
/// y la pantalla sigue usable. Además se ofrece reportarla ([fallos]) y se anota sola ([registroErrores]); las
/// dos cosas están apagadas fuera de la versión conectada. Se encadena con lo que ya hubiera (la consola).
void instalarRedDeSeguridad() {
  final FlutterExceptionHandler? alErrorAnterior = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    fallos.alExcepcion(d.exception);
    if (!d.silent) registroErrores.anotar(d.exception, d.stack);
    _avisarFallo();
    if (alErrorAnterior != null) {
      alErrorAnterior(d);
    } else {
      FlutterError.presentError(d);
    }
  };
  final bool Function(Object, StackTrace)? alErrorDePlataforma = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (Object e, StackTrace pila) {
    fallos.alExcepcion(e);
    registroErrores.anotar(e, pila);
    _avisarFallo();
    return alErrorDePlataforma?.call(e, pila) ?? false;
  };
}

DateTime? _ultimoAviso;

void _avisarFallo() {
  final DateTime ahora = DateTime.now();
  final DateTime? antes = _ultimoAviso;
  // Un error que se repite en cada cuadro no llena la pantalla de avisos.
  if (antes != null && ahora.difference(antes) < const Duration(seconds: 4)) return;
  _ultimoAviso = ahora;
  final ScaffoldMessengerState? m = claveAvisos.currentState;
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(tr('Algo salió mal. Inténtalo de nuevo.')), duration: const Duration(seconds: 4)));
}

/// Para las pruebas.
void olvidarAvisoDeFallo() => _ultimoAviso = null;
