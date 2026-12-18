import 'dart:async' show unawaited;
import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart' show FilePicker, FileType, PlatformFile;
import 'package:flutter/foundation.dart' show compute;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource, XFile;

import '../en_el_telefono.dart';
import '../version/abrir_enlace_vm.dart' show abrirEnlaceEnLaApp, abrirEnlaceExterno;
import 'archivo_elegido.dart';
import 'comprobante_vm.dart';
import 'hoja_origen_foto.dart';

// Android (y las pruebas, que corren en la VM). En el teléfono se usan los diálogos del sistema; en `flutter test` nada
// toca la plataforma ([enElTelefono] es falso): las pruebas miran las listas de abajo o sustituyen las piezas.

// ---------- Descargar ----------

/// Para las pruebas: hace que la descarga falle como si el navegador (o el teléfono) la negara.
bool fallarDescargas = false;

/// Los archivos descargados (las pruebas miran aquí qué se bajaría; en el teléfono, solo los que de verdad se guardaron).
final List<({String nombre, Uint8List bytes})> archivosDescargados = <({String nombre, Uint8List bytes})>[];

/// Quien guarda de verdad en el teléfono: el diálogo «Guardar» del sistema, con [nombre] ya escrito. Verdadero si se
/// guardó, falso si la persona lo cerró sin guardar; lanza si no se pudo. Las pruebas lo sustituyen por uno falso.
Future<bool> Function(String nombre, Uint8List bytes, String tipo) guardadorDeArchivos = _guardarConElDialogo;

Future<bool> _guardarConElDialogo(String nombre, Uint8List bytes, String tipo) async =>
    await FilePicker.saveFile(fileName: nombre, bytes: bytes, mimeType: tipo) != null;

bool _guardando = false;

/// Descarga [bytes] como [nombre], de tipo [tipo]. En el teléfono abre el diálogo «Guardar» del sistema: «guardada» si
/// la persona guardó, «cancelada» si lo cerró (o si ya había uno abierto: el segundo toque no abre otro). En las
/// pruebas solo lo anota en [archivosDescargados]. Si no se pudo, el error llega en el `Future`.
Future<Descarga> descargarBytes(String nombre, Uint8List bytes, String tipo) async {
  if (fallarDescargas) throw StateError('No se pudo descargar');
  if (!enElTelefono()) {
    archivosDescargados.add((nombre: nombre, bytes: bytes));
    return Descarga.bajada;
  }
  if (_guardando) return Descarga.cancelada;
  _guardando = true;
  try {
    if (!await guardadorDeArchivos(nombre, bytes, tipo)) return Descarga.cancelada;
    archivosDescargados.add((nombre: nombre, bytes: bytes));
    return Descarga.guardada;
  } finally {
    _guardando = false;
  }
}

/// Descarga [contenido] (un CSV) como [nombre], igual que [descargarBytes].
Future<Descarga> descargarTexto(String nombre, String contenido) =>
    descargarBytes(nombre, Uint8List.fromList(utf8.encode(contenido)), 'text/csv');

// ---------- Elegir un archivo ----------

/// Lo que acepta «Elegir mi archivo», como el selector de la web: .xlsx, .xls y .csv.
const List<String> extensionesDeImportar = <String>['xlsx', 'xls', 'csv'];

/// Quien abre de verdad el selector de archivos del teléfono con [extensiones]; nulo si la persona canceló.
/// Las pruebas lo sustituyen por uno falso.
Future<ArchivoElegido?> Function(List<String> extensiones) selectorDeArchivos = _elegirConElSelector;

Future<ArchivoElegido?> _elegirConElSelector(List<String> extensiones) async {
  final PlatformFile? archivo = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: extensiones);
  if (archivo == null) return null;
  final Uint8List bytes = await archivo.readAsBytes();
  // El selector deja una copia en la caché de la app: ya se leyó.
  unawaited(FilePicker.clearTemporaryFiles().then<void>((_) {}, onError: (Object _) {}));
  return ArchivoElegido(archivo.name, bytes);
}

/// Mientras hay un selector abierto, otro toque no abre otro.
bool _eligiendo = false;

/// Abre el selector de archivos del teléfono (.xlsx, .xls y .csv) y devuelve lo que se eligió. Nulo si la persona
/// canceló o si no se pudo leer, como en la web. En las pruebas, nulo.
Future<ArchivoElegido?> elegirArchivo() async {
  if (!enElTelefono() || _eligiendo) return null;
  _eligiendo = true;
  try {
    return await selectorDeArchivos(extensionesDeImportar);
  } catch (_) {
    return null;
  } finally {
    _eligiendo = false;
  }
}

// ---------- Fotos ----------

/// Quien pregunta si tomar la foto o elegirla de la galería (la hoja «Tomar foto» / «Elegir de la galería»); nulo si
/// la persona la cerró. Las pruebas lo sustituyen.
Future<OrigenDeFoto?> Function() preguntarOrigenDeFoto = preguntarOrigenConHoja;

/// Quien abre de verdad la cámara o la galería y trae la foto; nulo si la persona canceló. Las pruebas lo sustituyen.
Future<({String nombre, Uint8List bytes})?> Function(OrigenDeFoto origen) tomadorDeFotos = _tomarConElTelefono;

Future<({String nombre, Uint8List bytes})?> _tomarConElTelefono(OrigenDeFoto origen) async {
  final XFile? foto = await ImagePicker().pickImage(
    source: origen == OrigenDeFoto.camara ? ImageSource.camera : ImageSource.gallery,
    // El teléfono la trae ya achicada a 1600 px de lado (lo más grande que queda en el comprobante).
    maxWidth: ladoMaximoComprobante.toDouble(),
    maxHeight: ladoMaximoComprobante.toDouble(),
    requestFullMetadata: false,
  );
  if (foto == null) return null;
  return (nombre: foto.name, bytes: await foto.readAsBytes());
}

/// Pregunta de dónde sale la foto y la trae. Nulo si la persona canceló en la hoja o en la cámara o la galería.
Future<({String nombre, Uint8List bytes})?> _traerFoto() async {
  final OrigenDeFoto? origen = await preguntarOrigenDeFoto();
  if (origen == null) return null;
  return tomadorDeFotos(origen);
}

/// «Tomar o elegir foto»: pregunta si tomar la foto o elegirla de la galería (en la web lo pregunta el navegador) y
/// devuelve solo el nombre de la elegida, como en la web. Nulo si la persona canceló o no se pudo. En las pruebas, nulo.
Future<String?> elegirImagen() async {
  if (!enElTelefono() || _eligiendo) return null;
  _eligiendo = true;
  try {
    return (await _traerFoto())?.nombre;
  } catch (_) {
    return null;
  } finally {
    _eligiendo = false;
  }
}

/// Quien achica la foto del comprobante, fuera del hilo de la pantalla. Las pruebas pueden sustituirlo.
Future<Uint8List?> Function(Uint8List foto) compresorDeComprobantes =
    (Uint8List foto) => compute(comprimirComprobante, foto);

/// «Adjuntar comprobante»: pregunta si tomar la foto o elegirla y la devuelve como `comprobante.jpg` de 300 KB o
/// menos, igual que en la web. Nulo si la persona canceló; lanza [NoSePudoLeerArchivo] si la foto no se pudo traer,
/// leer o achicar. En las pruebas, nulo.
Future<ArchivoElegido?> elegirComprobante() async {
  if (!enElTelefono() || _eligiendo) return null;
  _eligiendo = true;
  try {
    ({String nombre, Uint8List bytes})? foto;
    try {
      foto = await _traerFoto();
    } catch (_) {
      throw const NoSePudoLeerArchivo();
    }
    if (foto == null) return null;
    Uint8List? jpg;
    try {
      jpg = await compresorDeComprobantes(foto.bytes);
    } catch (_) {
      throw const NoSePudoLeerArchivo();
    }
    if (jpg == null) throw const NoSePudoLeerArchivo();
    return ArchivoElegido('comprobante.jpg', jpg);
  } finally {
    _eligiendo = false;
  }
}

// ---------- Enlaces y páginas ----------

/// Los enlaces y páginas que se pidió abrir (las pruebas miran aquí qué se abriría).
final List<String> enlacesAbiertos = <String>[];

/// Quien abre de verdad el enlace en el teléfono (fuera de la app). Las pruebas lo sustituyen por uno falso.
Future<bool> Function(Uri direccion) abridorDeEnlaces = abrirEnlaceExterno;

/// Anota el enlace (las pruebas miran aquí qué se abriría) y, en el teléfono, lo abre fuera de la app
/// (WhatsApp, correo, teléfono…). Un enlace mal formado no lanza nada.
void abrirEnlace(String url) => _abrir(url, abridorDeEnlaces);

/// Quien abre de verdad una página dentro de la app (la vista de navegador del sistema; si no se puede, el navegador).
/// Las pruebas lo sustituyen por uno falso.
Future<bool> Function(Uri direccion) abridorDePaginas = abrirEnlaceEnLaApp;

/// Abre una página web para verla (el panel de administración): en el teléfono, dentro de la app con la vista de
/// navegador del sistema y, si no se puede, en el navegador. Se anota en [enlacesAbiertos], como [abrirEnlace].
void abrirPagina(String url) => _abrir(url, abridorDePaginas);

void _abrir(String url, Future<bool> Function(Uri direccion) abridor) {
  enlacesAbiertos.add(url);
  if (!enElTelefono()) return;
  final Uri? direccion = Uri.tryParse(url.trim());
  if (direccion == null || !direccion.hasScheme) return;
  try {
    // then/onError y no catchError: si el abridor es un Future<Never> (lanza), catchError exige devolver Never.
    unawaited(abridor(direccion).then<void>((_) {}, onError: (Object _) {}));
  } catch (_) {}
}
