import 'dart:convert';
import 'dart:typed_data';

/// Un archivo que la persona eligió en el navegador: su nombre y sus bytes.
class ArchivoElegido {
  const ArchivoElegido(this.nombre, this.bytes);

  final String nombre;
  final Uint8List bytes;

  /// Los bytes como texto UTF-8 (un CSV).
  String get contenido => utf8.decode(bytes, allowMalformed: true);

  /// Es un .xlsx: por el nombre o porque los bytes empiezan por `PK` (un zip).
  bool get esXlsx =>
      nombre.toLowerCase().endsWith('.xlsx') ||
      (bytes.length > 1 && bytes[0] == 0x50 && bytes[1] == 0x4B);

  /// Es un Excel antiguo (.xls).
  bool get esXlsAntiguo => nombre.toLowerCase().endsWith('.xls');
}

/// La persona eligió una foto pero no se pudo leer o comprimir (distinto de cancelar).
class NoSePudoLeerArchivo implements Exception {
  const NoSePudoLeerArchivo();

  @override
  String toString() => 'NoSePudoLeerArchivo';
}
