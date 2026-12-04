import 'dart:async';
import 'dart:js_interop';

import 'archivo_elegido.dart';

@JS('document')
external _Documento get _documento;

@JS('window.open')
external void _abrirVentana(String url, String destino);

extension type _Documento._(JSObject _) implements JSObject {
  external _Elemento createElement(String etiqueta);
  external _Elemento get body;
}

extension type _Elemento._(JSObject _) implements JSObject {
  external set href(String valor);
  external set download(String valor);
  external set type(String valor);
  external set accept(String valor);
  external set onchange(JSFunction? f);
  external set oncancel(JSFunction? f);
  external _ListaArchivos? get files;
  external void click();
  external void remove();
  external void append(_Elemento hijo);
}

extension type _ListaArchivos._(JSObject _) implements JSObject {
  external int get length;
  external _Archivo? item(int i);
}

extension type _Archivo._(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<JSString> text();
}

/// Descarga [contenido] como un archivo llamado [nombre].
void descargarTexto(String nombre, String contenido) {
  final _Elemento a = _documento.createElement('a');
  a.href = 'data:text/csv;charset=utf-8,${Uri.encodeComponent(contenido)}';
  a.download = nombre;
  _documento.body.append(a);
  a.click();
  a.remove();
}

/// Abre el selector de archivos del navegador (.csv) y devuelve lo que se eligió.
Future<ArchivoElegido?> elegirArchivoCsv() {
  final Completer<ArchivoElegido?> listo = Completer<ArchivoElegido?>();
  final _Elemento entrada = _documento.createElement('input');
  entrada.type = 'file';
  entrada.accept = '.csv,text/csv';
  entrada.onchange = (JSAny? _) {
    final _ListaArchivos? lista = entrada.files;
    final _Archivo? archivo = (lista == null || lista.length == 0) ? null : lista.item(0);
    if (archivo == null) {
      if (!listo.isCompleted) listo.complete(null);
      return;
    }
    archivo.text().toDart.then((JSString contenido) {
      if (!listo.isCompleted) listo.complete(ArchivoElegido(archivo.name, contenido.toDart));
    }, onError: (Object _) {
      if (!listo.isCompleted) listo.complete(null);
    });
  }.toJS;
  entrada.oncancel = (JSAny? _) {
    if (!listo.isCompleted) listo.complete(null);
  }.toJS;
  entrada.click();
  return listo.future;
}

/// Abre [url] en otra pestaña (por ejemplo, wa.me con el mensaje).
void abrirEnlace(String url) => _abrirVentana(url, '_blank');
