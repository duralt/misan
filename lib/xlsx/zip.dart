import 'dart:typed_data';

import 'inflar.dart';

const int _tope = 20 * 1024 * 1024;

/// Lee un zip y devuelve cada archivo ya descomprimido (guardado o DEFLATE). Usa los tamaños del
/// directorio central. Lanza [FormatException] si no es un zip, está cifrado, usa otro método o
/// pasa de 20 MB descomprimido.
Map<String, Uint8List> leerZip(Uint8List bytes) {
  final ByteData d = ByteData.sublistView(bytes);
  int u16(int o) {
    if (o < 0 || o + 2 > bytes.length) throw const FormatException('Zip dañado');
    return d.getUint16(o, Endian.little);
  }

  int u32(int o) {
    if (o < 0 || o + 4 > bytes.length) throw const FormatException('Zip dañado');
    return d.getUint32(o, Endian.little);
  }

  // Fin del directorio central, desde el final (puede haber un comentario de hasta 65535 bytes).
  int fin = -1;
  final int desde = bytes.length - 22;
  final int hasta = bytes.length - 22 - 65535 < 0 ? 0 : bytes.length - 22 - 65535;
  for (int i = desde; i >= hasta; i--) {
    if (bytes[i] == 0x50 && bytes[i + 1] == 0x4B && bytes[i + 2] == 5 && bytes[i + 3] == 6) {
      fin = i;
      break;
    }
  }
  if (fin < 0) throw const FormatException('No es un archivo zip');
  final int cuantos = u16(fin + 10);
  int pos = u32(fin + 16);
  final List<({String nombre, int metodo, int comprimido, int tamano, int local})> entradas =
      <({String nombre, int metodo, int comprimido, int tamano, int local})>[];
  int total = 0;
  for (int k = 0; k < cuantos; k++) {
    if (u32(pos) != 0x02014B50) throw const FormatException('Directorio central dañado');
    final int banderas = u16(pos + 8);
    final int metodo = u16(pos + 10);
    final int comprimido = u32(pos + 20);
    final int tamano = u32(pos + 24);
    final int largoNombre = u16(pos + 28);
    final int largoExtra = u16(pos + 30);
    final int largoComentario = u16(pos + 32);
    final int local = u32(pos + 42);
    if (pos + 46 + largoNombre > bytes.length) throw const FormatException('Zip dañado');
    final String nombre = String.fromCharCodes(bytes.sublist(pos + 46, pos + 46 + largoNombre));
    pos += 46 + largoNombre + largoExtra + largoComentario;
    if (nombre.endsWith('/')) continue;
    if (banderas & 1 != 0) throw const FormatException('Archivo cifrado');
    if (metodo != 0 && metodo != 8) throw const FormatException('Método de compresión no admitido');
    total += tamano;
    if (total > _tope) throw const FormatException('Archivo demasiado grande');
    entradas.add((nombre: nombre, metodo: metodo, comprimido: comprimido, tamano: tamano, local: local));
  }
  // Solo después de revisar lo declarado se descomprime algo.
  final Map<String, Uint8List> r = <String, Uint8List>{};
  for (final e in entradas) {
    if (u32(e.local) != 0x04034B50) throw const FormatException('Cabecera local dañada');
    final int inicio = e.local + 30 + u16(e.local + 26) + u16(e.local + 28);
    if (inicio + e.comprimido > bytes.length) throw const FormatException('Zip cortado');
    final Uint8List crudo = Uint8List.sublistView(bytes, inicio, inicio + e.comprimido);
    final Uint8List datos =
        e.metodo == 0 ? Uint8List.fromList(crudo) : inflar(crudo, maximo: e.tamano);
    if (datos.length != e.tamano) throw const FormatException('Tamaño no coincide');
    r[e.nombre] = datos;
  }
  return r;
}
