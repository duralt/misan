import 'dart:js_interop';

@JS('navigator.userAgent')
external String? get _agente;

/// El texto con que el navegador se presenta (userAgent); vacío si no se puede leer.
String agenteDelNavegador() {
  try {
    return _agente ?? '';
  } catch (_) {
    return '';
  }
}
