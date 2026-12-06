import 'dart:typed_data';

import 'archivo_elegido.dart';

/// En la VM no hay navegador: no descarga nada.
void descargarTexto(String nombre, String contenido) {}

/// En la VM no hay navegador: no descarga nada.
void descargarBytes(String nombre, Uint8List bytes, String tipo) {}

/// En la VM no hay navegador: no elige nada.
Future<ArchivoElegido?> elegirArchivo() async => null;

/// En la VM no hay navegador: no elige ninguna imagen.
Future<String?> elegirImagen() async => null;

/// En la VM no hay navegador: no abre nada.
void abrirEnlace(String url) {}

/// En la VM no hay navegador: no elige ningún comprobante.
Future<ArchivoElegido?> elegirComprobante() async => null;
