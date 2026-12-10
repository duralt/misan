import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../tema.dart' show avisar;
import 'archivos.dart' show descargarBytes;

const String tipoXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Descarga [bytes] como [nombre] y avisa. Si el navegador falla, lo dice (nunca queda en silencio) y
/// devuelve falso; «Listo: descargamos …» solo sale si no falló.
bool descargarConAviso(BuildContext context, String nombre, Uint8List bytes, {String tipo = tipoXlsx}) {
  try {
    descargarBytes(nombre, bytes, tipo);
  } catch (_) {
    avisar(context, 'No se pudo descargar el archivo. Inténtalo de nuevo.');
    return false;
  }
  avisar(context, 'Listo: descargamos $nombre. Búscalo en Descargas (en iPhone, app Archivos).');
  return true;
}
