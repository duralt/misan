import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'archivo_elegido.dart';
import 'whatsapp_directo.dart';

@JS('document')
external _Documento get _documento;

@JS('URL.createObjectURL')
external String _crearUrl(_Blob b);

@JS('URL.revokeObjectURL')
external void _liberarUrl(String url);

@JS('window.open')
external void _abrirVentana(String url, String destino);

@JS('Blob')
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
  external set hidden(bool valor);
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

/// El `<input type="file">` tiene que estar dentro del documento: en Safari de iPhone uno suelto no
/// avisa cuando se elige una foto. Va oculto y se quita al terminar.
void _montar(_Elemento entrada) {
  entrada.hidden = true;
  _documento.body.append(entrada);
}

void _desmontarAlTerminar(_Elemento entrada, Future<Object?> hecho) {
  hecho.then((Object? _) => entrada.remove(), onError: (Object _) => entrada.remove());
}

/// Descarga [contenido] como un archivo llamado [nombre]. El navegador no avisa si se canceló: siempre «bajada».
Future<Descarga> descargarTexto(String nombre, String contenido) async {
  final _Elemento a = _documento.createElement('a');
  a.href = 'data:text/csv;charset=utf-8,${Uri.encodeComponent(contenido)}';
  a.download = nombre;
  _documento.body.append(a);
  a.click();
  a.remove();
  return Descarga.bajada;
}

/// Descarga [bytes] como un archivo llamado [nombre], de tipo [tipo]. Si el navegador falla, el error llega en el
/// `Future`. El navegador no avisa si se canceló: siempre «bajada».
Future<Descarga> descargarBytes(String nombre, Uint8List bytes, String tipo) async {
  final _Blob blob = _Blob(<JSAny>[bytes.toJS].toJS, _OpcionesBlob(type: tipo));
  final String url = _crearUrl(blob);
  final _Elemento a = _documento.createElement('a');
  a.href = url;
  a.download = nombre;
  _documento.body.append(a);
  a.click();
  a.remove();
  // Safari puede cancelar la descarga si la dirección se libera enseguida: se libera más tarde.
  Timer(const Duration(seconds: 60), () => _liberarUrl(url));
  return Descarga.bajada;
}

/// Abre el selector de archivos del navegador (.xlsx y .csv) y devuelve lo que se eligió.
Future<ArchivoElegido?> elegirArchivo() {
  final Completer<ArchivoElegido?> listo = Completer<ArchivoElegido?>();
  final _Elemento entrada = _documento.createElement('input');
  entrada.type = 'file';
  _montar(entrada);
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
  _desmontarAlTerminar(entrada, listo.future);
  return listo.future;
}

/// Abre el selector de imágenes (o la cámara) y devuelve solo el nombre de la elegida: la foto no
/// se lee ni se guarda (en la maqueta todavía no se leen fotos de verdad).
Future<String?> elegirImagen() {
  final Completer<String?> listo = Completer<String?>();
  final _Elemento entrada = _documento.createElement('input');
  entrada.type = 'file';
  _montar(entrada);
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
  _desmontarAlTerminar(entrada, listo.future);
  return listo.future;
}

/// Solo existe en iOS: verdadero en la app instalada en la pantalla de inicio.
@JS('navigator.standalone')
external JSBoolean? get _instalada;

@JS('window.location.href')
external set _direccionDeLaVentana(String url);

@JS('document.hidden')
external bool get _documentoOculto;

@JS('document.addEventListener')
external void _escucharDocumento(String evento, JSFunction f);

@JS('document.removeEventListener')
external void _dejarDocumento(String evento, JSFunction f);

@JS('window.addEventListener')
external void _escucharVentana(String evento, JSFunction f);

@JS('window.removeEventListener')
external void _dejarVentana(String evento, JSFunction f);

/// Si en 2 s MiSan nunca salió de pantalla (no hay WhatsApp en el teléfono), llama a [siNoSalio]. Ante la duda no se
/// llama: el respaldo, con WhatsApp ya abierto, volvería a abrir el navegador interno.
void _vigilarSalida(void Function() siNoSalio) {
  bool salio = false;
  final JSFunction alOcultar = (JSAny? _) {
    if (_documentoOculto) salio = true;
  }.toJS;
  final JSFunction alIrse = (JSAny? _) {
    salio = true;
  }.toJS;
  _escucharDocumento('visibilitychange', alOcultar);
  _escucharVentana('pagehide', alIrse);
  // Con la pregunta de iOS «¿Abrir en WhatsApp?» la página no se oculta, pero pierde el foco: mientras la persona
  // decide no se abre nada más.
  _escucharVentana('blur', alIrse);
  // 2000 ms: margen para que un iPhone lento alcance a cambiar de app.
  const Duration plazo = Duration(milliseconds: 2000);
  final DateTime inicio = DateTime.now();
  Timer(plazo, () {
    _dejarDocumento('visibilitychange', alOcultar);
    _dejarVentana('pagehide', alIrse);
    _dejarVentana('blur', alIrse);
    // Reloj de pared: iOS congela los temporizadores en segundo plano. Si salta 1 s o más tarde, la app sí salió
    // aunque el aviso de ocultarse no llegara.
    final bool congelado = DateTime.now().difference(inicio) >= plazo + const Duration(seconds: 1);
    if (!salio && !congelado) siNoSalio();
  });
}

/// Abre [url] en otra pestaña (por ejemplo, wa.me con el mensaje). En la app instalada del iPhone, WhatsApp se abre
/// directo (véase [abrirEnlaceCon]).
void abrirEnlace(String url) => abrirEnlaceCon(
      url,
      instaladaEnIphone: _instalada?.toDart ?? false,
      abrirPestana: (String u) => _abrirVentana(u, '_blank'),
      irA: (String u) => _direccionDeLaVentana = u,
      vigilarSalida: _vigilarSalida,
    );

/// Abre una página web para verla (el panel de administración) en una pestaña nueva.
void abrirPagina(String url) => _abrirVentana(url, '_blank');

// ---------- Comprobantes de pago (versión conectada) ----------

@JS('URL.createObjectURL')
external String _urlDeArchivo(JSObject archivo);

@JS('Image')
extension type _Imagen._(JSObject _) implements JSObject {
  external factory _Imagen();
  external set src(String valor);
  external set onload(JSFunction? f);
  external set onerror(JSFunction? f);
  external int get naturalWidth;
  external int get naturalHeight;
}

extension type _Lienzo._(JSObject _) implements JSObject {
  external set width(int valor);
  external set height(int valor);
  external _Contexto getContext(String tipo);
  external void toBlob(JSFunction alTerminar, String tipo, JSNumber calidad);
}

extension type _Contexto._(JSObject _) implements JSObject {
  external void drawImage(_Imagen imagen, JSNumber x, JSNumber y, JSNumber ancho, JSNumber alto);
}

extension type _BlobLeible._(JSObject _) implements JSObject {
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// Abre el selector de imágenes (o la cámara) y devuelve la foto como JPEG de 300 KB o menos
/// (se achica y se comprime en el navegador). Nulo si no eligió nada o no se pudo leer.
Future<ArchivoElegido?> elegirComprobante() {
  final Completer<ArchivoElegido?> listo = Completer<ArchivoElegido?>();
  final _Elemento entrada = _documento.createElement('input');
  entrada.type = 'file';
  _montar(entrada);
  entrada.accept = 'image/*';
  entrada.onchange = (JSAny? _) {
    final _ListaArchivos? lista = entrada.files;
    final _Archivo? archivo = (lista == null || lista.length == 0) ? null : lista.item(0);
    if (archivo == null) {
      if (!listo.isCompleted) listo.complete(null);
      return;
    }
    final String url = _urlDeArchivo(archivo);
    final _Imagen imagen = _Imagen();
    imagen.onerror = (JSAny? _) {
      _liberarUrl(url);
      if (!listo.isCompleted) listo.completeError(const NoSePudoLeerArchivo());
    }.toJS;
    imagen.onload = (JSAny? _) {
      _liberarUrl(url);
      _comprimir(imagen, 1600, 0.85).then((Uint8List? bytes) {
        if (!listo.isCompleted) {
          if (bytes == null) {
            listo.completeError(const NoSePudoLeerArchivo());
          } else {
            listo.complete(ArchivoElegido('comprobante.jpg', bytes));
          }
        }
      }, onError: (Object _) {
        if (!listo.isCompleted) listo.completeError(const NoSePudoLeerArchivo());
      });
    }.toJS;
    imagen.src = url;
  }.toJS;
  entrada.oncancel = (JSAny? _) {
    if (!listo.isCompleted) listo.complete(null);
  }.toJS;
  entrada.click();
  _desmontarAlTerminar(entrada, listo.future);
  return listo.future;
}

/// Dibuja [imagen] con el lado mayor de [lado] px y la pasa a JPEG; si pesa más de 300 KB, vuelve
/// a probar más chica y con menos calidad (hasta 6 veces).
Future<Uint8List?> _comprimir(_Imagen imagen, int lado, double calidad, [int intento = 0]) async {
  final int w = imagen.naturalWidth;
  final int h = imagen.naturalHeight;
  if (w <= 0 || h <= 0) return null;
  final double escala = (w > h ? w : h) > lado ? lado / (w > h ? w : h) : 1;
  final int ancho = (w * escala).round();
  final int alto = (h * escala).round();
  final _Lienzo lienzo = _Lienzo._(_documento.createElement('canvas'));
  lienzo.width = ancho;
  lienzo.height = alto;
  lienzo.getContext('2d').drawImage(imagen, 0.toJS, 0.toJS, ancho.toJS, alto.toJS);
  final Completer<Uint8List?> hecho = Completer<Uint8List?>();
  lienzo.toBlob((JSObject? blob) {
    if (blob == null) {
      hecho.complete(null);
      return;
    }
    _BlobLeible._(blob).arrayBuffer().toDart.then((JSArrayBuffer b) {
      hecho.complete(b.toDart.asUint8List());
    }, onError: (Object _) => hecho.complete(null));
  }.toJS, 'image/jpeg', calidad.toJS);
  final Uint8List? bytes = await hecho.future;
  if (bytes == null) return null;
  if (bytes.length <= maximoComprobante) return bytes;
  if (intento >= 5) return null;
  return _comprimir(imagen, (lado * 0.75).round(), calidad > 0.5 ? calidad - 0.1 : calidad, intento + 1);
}
