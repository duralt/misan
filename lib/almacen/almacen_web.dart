import 'dart:js_interop';

import 'almacen_base.dart';

@JS('window.localStorage')
external _LocalStorage? get _local;

extension type _LocalStorage._(JSObject _) implements JSObject {
  external String? getItem(String clave);
  external void setItem(String clave, String valor);
}

/// localStorage del navegador. Si el navegador lo bloquea, no guarda y la app sigue igual.
class AlmacenWeb implements AlmacenLocal {
  const AlmacenWeb();

  @override
  String? leer(String clave) {
    try {
      return _local?.getItem(clave);
    } catch (_) {
      return null;
    }
  }

  @override
  void guardar(String clave, String valor) {
    try {
      _local?.setItem(clave, valor);
    } catch (_) {}
  }
}

/// En la web no hay nada que preparar: localStorage se lee al instante.
Future<void> prepararAlmacen() async {}

AlmacenLocal almacenDelNavegador() => const AlmacenWeb();
