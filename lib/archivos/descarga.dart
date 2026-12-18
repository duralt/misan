import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../tema.dart' show avisar;
import 'archivos.dart' show Descarga, descargarBytes;

const String tipoXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Descarga [bytes] como [nombre] y avisa. Si falla, lo dice (nunca queda en silencio) y devuelve falso. «Listo: …»
/// solo sale si de verdad se descargó (en la web) o se guardó (en el teléfono); si la persona cerró el diálogo
/// «Guardar» del teléfono sin guardar, no se dice nada y devuelve falso.
Future<bool> descargarConAviso(BuildContext context, String nombre, Uint8List bytes, {String tipo = tipoXlsx}) async {
  final Descarga hecha;
  try {
    hecha = await descargarBytes(nombre, bytes, tipo);
  } catch (_) {
    if (context.mounted) avisar(context, 'No se pudo descargar el archivo. Inténtalo de nuevo.');
    return false;
  }
  if (hecha == Descarga.cancelada) return false;
  if (context.mounted) {
    avisar(
      context,
      hecha == Descarga.guardada
          // En el teléfono la persona eligió la carpeta en el diálogo «Guardar».
          ? 'Listo: guardamos $nombre en la carpeta que elegiste.'
          : 'Listo: descargamos $nombre. Búscalo en Descargas (en iPhone, app Archivos).',
    );
  }
  return true;
}
