import 'archivo_elegido.dart';

/// En la VM no hay navegador: no descarga nada.
void descargarTexto(String nombre, String contenido) {}

/// En la VM no hay navegador: no elige nada.
Future<ArchivoElegido?> elegirArchivoCsv() async => null;
