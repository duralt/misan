import 'dart:typed_data';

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

/// En la VM no hay navegador: no abre nada; solo anota el enlace para las pruebas.
void abrirEnlace(String url) => enlacesAbiertos.add(url);

/// En la VM no hay navegador: no elige ningún comprobante.
Future<ArchivoElegido?> elegirComprobante() async => null;
