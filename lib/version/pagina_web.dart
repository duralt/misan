import 'dart:js_interop';

@JS('fetch')
external JSPromise<_Respuesta> _pedir(String url, _OpcionesPedido opciones);

@JS()
@anonymous
extension type _OpcionesPedido._(JSObject _) implements JSObject {
  external factory _OpcionesPedido({String cache});
}

extension type _Respuesta._(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSString> text();
}

@JS('location')
external _Ubicacion get _ubicacion;

extension type _Ubicacion._(JSObject _) implements JSObject {
  external void reload();
}

@JS('document')
external _Documento get _documento;

extension type _Documento._(JSObject _) implements JSObject {
  external String get visibilityState;
  external set title(String t);
  external _Raiz get documentElement;
  external void addEventListener(String tipo, JSFunction f);
}

extension type _Raiz._(JSObject _) implements JSObject {
  external set lang(String idioma);
}

/// Pone `<html lang>` y el título de la pestaña.
void ponerIdiomaDeLaPagina(String idioma, String titulo) {
  _documento.documentElement.lang = idioma;
  _documento.title = titulo;
}

/// Lee [ruta] (relativa a la base de la app) sin caché. Si no se puede (sin red, 404), null.
Future<String?> leerTextoFresco(String ruta) async {
  try {
    final _Respuesta r = await _pedir(ruta, _OpcionesPedido(cache: 'no-store')).toDart;
    if (!r.ok) return null;
    return (await r.text().toDart).toDart;
  } catch (_) {
    return null;
  }
}

/// Recarga la página (para usar la versión nueva).
void recargarPagina() => _ubicacion.reload();

/// Llama a [f] cada vez que la pestaña vuelve a estar a la vista.
void alVolverALaVista(void Function() f) {
  _documento.addEventListener(
    'visibilitychange',
    (() {
      if (_documento.visibilityState == 'visible') f();
    }).toJS,
  );
}
