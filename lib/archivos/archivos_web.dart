import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'archivo_elegido.dart';

@JS('document')
external _Documento get _documento;

@JS('URL.createObjectURL')
external String _crearUrl(_Blob b);

@JS('URL.revokeObjectURL')
external void _liberarUrl(String url);

@JS('window.open')
external void _abrirVentana(String url, String destino);

extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> partes, _OpcionesBlob opciones);
}

@JS()
@anonymous
extension type _OpcionesBlob._(JSObject _) implements JSObject {
  external factory _OpcionesBlob({String type});
}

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
  external JSPromise<JSArrayBuffer> arrayBuffer();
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

/// Descarga [bytes] como un archivo llamado [nombre], de tipo [tipo].
void descargarBytes(String nombre, Uint8List bytes, String tipo) {
  final _Blob blob = _Blob(<JSAny>[bytes.toJS].toJS, _OpcionesBlob(type: tipo));
  final String url = _crearUrl(blob);
  final _Elemento a = _documento.createElement('a');
  a.href = url;
  a.download = nombre;
  _documento.body.append(a);
  a.click();
  a.remove();
  _liberarUrl(url);
}

/// Abre el selector de archivos del navegador (.xlsx y .csv) y devuelve lo que se eligió.
Future<ArchivoElegido?> elegirArchivo() {
  final Completer<ArchivoElegido?> listo = Completer<ArchivoElegido?>();
  final _Elemento entrada = _documento.createElement('input');
  entrada.type = 'file';
  entrada.accept = '.xlsx,.xls,.csv,text/csv,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  entrada.onchange = (JSAny? _) {
    final _ListaArchivos? lista = entrada.files;
    final _Archivo? archivo = (lista == null || lista.length == 0) ? null : lista.item(0);
    if (archivo == null) {
      if (!listo.isCompleted) listo.complete(null);
      return;
    }
    archivo.arrayBuffer().toDart.then((JSArrayBuffer contenido) {
      if (!listo.isCompleted) {
        listo.complete(ArchivoElegido(archivo.name, contenido.toDart.asUint8List()));
      }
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

/// Abre el selector de imágenes (o la cámara) y devuelve solo el nombre de la elegida: la foto no
/// se lee ni se guarda (en la maqueta todavía no se leen fotos de verdad).
Future<String?> elegirImagen() {
  final Completer<String?> listo = Completer<String?>();
  final _Elemento entrada = _documento.createElement('input');
  entrada.type = 'file';
  entrada.accept = 'image/*';
  entrada.onchange = (JSAny? _) {
    final _ListaArchivos? lista = entrada.files;
    final _Archivo? archivo = (lista == null || lista.length == 0) ? null : lista.item(0);
    if (!listo.isCompleted) listo.complete(archivo?.name);
  }.toJS;
  entrada.oncancel = (JSAny? _) {
    if (!listo.isCompleted) listo.complete(null);
  }.toJS;
  entrada.click();
  return listo.future;
}

/// Abre [url] en otra pestaña (por ejemplo, wa.me con el mensaje).
void abrirEnlace(String url) => _abrirVentana(url, '_blank');
