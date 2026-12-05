import 'dart:typed_data';

final List<int> _tabla = () {
  final List<int> t = List<int>.filled(256, 0);
  for (int n = 0; n < 256; n++) {
    int c = n;
    for (int k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1);
    }
    t[n] = c;
  }
  return t;
}();

/// CRC-32 de [datos], como lo pide el formato zip.
int crc32(Uint8List datos) {
  int c = 0xFFFFFFFF;
  for (final int b in datos) {
    c = _tabla[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
