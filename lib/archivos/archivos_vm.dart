import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:typed_data';

import '../version/abrir_enlace_vm.dart' show abrirEnlaceExterno;
import 'archivo_elegido.dart';

/// En la VM no hay navegador: no descarga nada.
void descargarTexto(String nombre, String contenido) {}

/// En la VM no hay navegador: no descarga nada.
void descargarBytes(String nombre, Uint8List bytes, String tipo) {
  if (fallarDescargas) throw StateError('El navegador no pudo descargar');
  archivosDescargados.add((nombre: nombre, bytes: bytes));
}

/// Para las pruebas: hace que la descarga falle como si el navegador la negara.
bool fallarDescargas = false;

/// Los archivos que se pidió descargar (solo en la VM: las pruebas miran aquí qué se bajaría).
final List<({String nombre, Uint8List bytes})> archivosDescargados = <({String nombre, Uint8List bytes})>[];

/// En la VM no hay navegador: no elige nada.
Future<ArchivoElegido?> elegirArchivo() async => null;

/// En la VM no hay navegador: no elige ninguna imagen.
Future<String?> elegirImagen() async => null;

/// Los enlaces que se pidió abrir (solo en la VM: las pruebas miran aquí qué se abriría).
final List<String> enlacesAbiertos = <String>[];

/// Quien abre de verdad el enlace en el teléfono (fuera de la app). Las pruebas lo sustituyen por uno falso.
Future<bool> Function(Uri direccion) abridorDeEnlaces = abrirEnlaceExterno;

/// Si hay que abrir de verdad: en el teléfono (Android/iOS) sí; en `flutter test` (que corre en el escritorio) no,
/// para no tocar el canal de la plataforma. Las pruebas pueden fijarlo.
bool Function() abrirEnElTelefono = () =>
    !Platform.environment.containsKey('FLUTTER_TEST') && (Platform.isAndroid || Platform.isIOS);

/// Anota el enlace (las pruebas miran aquí qué se abriría) y, en el teléfono, lo abre fuera de la app
/// (WhatsApp, correo, teléfono…). Un enlace mal formado no lanza nada.
void abrirEnlace(String url) {
  enlacesAbiertos.add(url);
  if (!abrirEnElTelefono()) return;
  final Uri? direccion = Uri.tryParse(url.trim());
  if (direccion == null || !direccion.hasScheme) return;
  try {
    // then/onError y no catchError: si el abridor es un Future<Never> (lanza), catchError exige devolver Never.
    unawaited(abridorDeEnlaces(direccion).then<void>((_) {}, onError: (Object _) {}));
  } catch (_) {}
}

/// En la VM no hay navegador: no elige ningún comprobante.
Future<ArchivoElegido?> elegirComprobante() async => null;
