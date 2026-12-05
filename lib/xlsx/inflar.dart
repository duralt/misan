import 'dart:typed_data';

/// Descomprime DEFLATE crudo (RFC 1951): bloques guardados, Huffman fijo y Huffman dinámico.
/// Lanza [FormatException] si los datos están dañados o cortados.
Uint8List inflar(Uint8List datos, {int maximo = 40 * 1024 * 1024}) {
  return _Inflador(datos, maximo).correr();
}

const List<int> _baseLargo = <int>[
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131,
  163, 195, 227, 258,
];
const List<int> _extraLargo = <int>[
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
];
const List<int> _baseDistancia = <int>[
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049,
  3073, 4097, 6145, 8193, 12289, 16385, 24577,
];
const List<int> _extraDistancia = <int>[
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
];
const List<int> _ordenLongitudes = <int>[16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

/// Una tabla de Huffman canónica: cuántos códigos hay de cada largo y los símbolos en orden.
class _Huffman {
  _Huffman(List<int> longitudes) {
    for (final int l in longitudes) {
      cuenta[l]++;
    }
    cuenta[0] = 0;
    int izquierda = 1;
    for (int l = 1; l <= 15; l++) {
      izquierda <<= 1;
      izquierda -= cuenta[l];
      if (izquierda < 0) throw const FormatException('Código de Huffman sobrecargado');
    }
    final List<int> desplazamiento = List<int>.filled(16, 0);
    for (int l = 1; l < 15; l++) {
      desplazamiento[l + 1] = desplazamiento[l] + cuenta[l];
    }
    simbolos = List<int>.filled(longitudes.length, 0);
    for (int s = 0; s < longitudes.length; s++) {
      if (longitudes[s] != 0) simbolos[desplazamiento[longitudes[s]]++] = s;
    }
  }

  final List<int> cuenta = List<int>.filled(16, 0);
  late final List<int> simbolos;
}

class _Inflador {
  _Inflador(this.entrada, this.maximo);

  final Uint8List entrada;
  final int maximo;
  int _pos = 0;
  int _bits = 0;
  int _nBits = 0;
  Uint8List _salida = Uint8List(1024);
  int _n = 0;

  Uint8List correr() {
    bool ultimo;
    do {
      ultimo = _leerBits(1) == 1;
      final int tipo = _leerBits(2);
      switch (tipo) {
        case 0:
          _guardado();
        case 1:
          _comprimido(_tablaLargosFija, _tablaDistanciasFija);
        case 2:
          _dinamico();
        default:
          throw const FormatException('Tipo de bloque no válido');
      }
    } while (!ultimo);
    return Uint8List.sublistView(_salida, 0, _n);
  }

  int _leerBits(int cantidad) {
    while (_nBits < cantidad) {
      if (_pos >= entrada.length) throw const FormatException('Datos cortados');
      _bits |= entrada[_pos++] << _nBits;
      _nBits += 8;
    }
    final int v = _bits & ((1 << cantidad) - 1);
    _bits >>= cantidad;
    _nBits -= cantidad;
    return v;
  }

  void _poner(int byte) {
    if (_n >= _salida.length) {
      if (_n >= maximo) throw const FormatException('Archivo demasiado grande');
      final Uint8List nuevo = Uint8List(_salida.length * 2);
      nuevo.setRange(0, _n, _salida);
      _salida = nuevo;
    }
    _salida[_n++] = byte;
  }

  void _guardado() {
    _bits = 0;
    _nBits = 0;
    if (_pos + 4 > entrada.length) throw const FormatException('Datos cortados');
    final int largo = entrada[_pos] | (entrada[_pos + 1] << 8);
    final int inverso = entrada[_pos + 2] | (entrada[_pos + 3] << 8);
    if (largo != (~inverso & 0xFFFF)) throw const FormatException('Bloque guardado dañado');
    _pos += 4;
    if (_pos + largo > entrada.length) throw const FormatException('Datos cortados');
    for (int i = 0; i < largo; i++) {
      _poner(entrada[_pos + i]);
    }
    _pos += largo;
  }

  int _simbolo(_Huffman h) {
    int codigo = 0;
    int primero = 0;
    int indice = 0;
    for (int l = 1; l <= 15; l++) {
      codigo |= _leerBits(1);
      final int cuenta = h.cuenta[l];
      if (codigo - cuenta < primero) return h.simbolos[indice + (codigo - primero)];
      indice += cuenta;
      primero += cuenta;
      primero <<= 1;
      codigo <<= 1;
    }
    throw const FormatException('Código no válido');
  }

  void _comprimido(_Huffman largos, _Huffman distancias) {
    while (true) {
      final int s = _simbolo(largos);
      if (s < 256) {
        _poner(s);
      } else if (s == 256) {
        return;
      } else {
        final int i = s - 257;
        if (i >= 29) throw const FormatException('Largo no válido');
        final int largo = _baseLargo[i] + _leerBits(_extraLargo[i]);
        final int d = _simbolo(distancias);
        if (d >= 30) throw const FormatException('Distancia no válida');
        final int distancia = _baseDistancia[d] + _leerBits(_extraDistancia[d]);
        if (distancia > _n) throw const FormatException('Distancia fuera del arreglo');
        for (int k = 0; k < largo; k++) {
          _poner(_salida[_n - distancia]);
        }
      }
    }
  }

  void _dinamico() {
    final int nLargos = _leerBits(5) + 257;
    final int nDistancias = _leerBits(5) + 1;
    final int nCodigos = _leerBits(4) + 4;
    if (nLargos > 286 || nDistancias > 30) throw const FormatException('Bloque dañado');
    final List<int> l = List<int>.filled(19, 0);
    for (int i = 0; i < nCodigos; i++) {
      l[_ordenLongitudes[i]] = _leerBits(3);
    }
    final _Huffman codigos = _Huffman(l);
    final List<int> longitudes = List<int>.filled(nLargos + nDistancias, 0);
    int i = 0;
    while (i < nLargos + nDistancias) {
      final int s = _simbolo(codigos);
      if (s < 16) {
        longitudes[i++] = s;
      } else {
        int previo = 0;
        int repetir;
        if (s == 16) {
          if (i == 0) throw const FormatException('Bloque dañado');
          previo = longitudes[i - 1];
          repetir = 3 + _leerBits(2);
        } else if (s == 17) {
          repetir = 3 + _leerBits(3);
        } else {
          repetir = 11 + _leerBits(7);
        }
        if (i + repetir > nLargos + nDistancias) throw const FormatException('Bloque dañado');
        while (repetir-- > 0) {
          longitudes[i++] = previo;
        }
      }
    }
    if (longitudes[256] == 0) throw const FormatException('Bloque dañado');
    _comprimido(
      _Huffman(longitudes.sublist(0, nLargos)),
      _Huffman(longitudes.sublist(nLargos)),
    );
  }

  static final _Huffman _tablaLargosFija = _Huffman(<int>[
    for (int i = 0; i < 288; i++) i < 144 ? 8 : (i < 256 ? 9 : (i < 280 ? 7 : 8)),
  ]);
  static final _Huffman _tablaDistanciasFija = _Huffman(List<int>.filled(30, 5));
}
