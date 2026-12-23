import 'dart:js_interop';
import 'dart:ui' show Color;

import '../idioma.dart';

@JS('document')
external _Documento get _documento;

extension type _Documento._(JSObject _) implements JSObject {
  external _Elemento get documentElement;
  external _Elemento? querySelector(String selector);
}

extension type _Elemento._(JSObject _) implements JSObject {
  external _Estilo get style;
  external void setAttribute(String nombre, String valor);
}

extension type _Estilo._(JSObject _) implements JSObject {
  external set background(String valor);
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

String? _ultimo;

/// Pone de fondo de la página la mitad de arriba en [arriba] y la de abajo en [abajo], y el
/// `theme-color` en [arriba]. Solo escribe si el par cambió.
void pintarFondoNavegador(Color arriba, Color abajo) {
  final String a = _hex(arriba);
  final String b = _hex(abajo);
  final String clave = '$a|$b';
  if (clave == _ultimo) return;
  _ultimo = clave;
  try {
    _documento.documentElement.style.background =
        tr('linear-gradient(to bottom, {a} 0 50%, {b} 50% 100%)', {'a': a, 'b': b});
    _documento.querySelector('meta[name="theme-color"]')?.setAttribute('content', a);
  } catch (_) {}
}
