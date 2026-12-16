import 'dart:convert';
import 'dart:typed_data';

import 'zip.dart';

/// Una pieza del XML: etiqueta que abre, que cierra, o texto.
class _Pieza {
  _Pieza.abre(this.nombre, this.atributos, {this.sola = false})
      : texto = null,
        esCierre = false;
  _Pieza.cierra(this.nombre)
      : atributos = const <String, String>{},
        sola = false,
        esCierre = true,
        texto = null;
  _Pieza.texto(this.texto)
      : nombre = '',
        atributos = const <String, String>{},
        sola = false,
        esCierre = false;

  /// Nombre local, sin prefijo de espacio de nombres (`x:c` → `c`).
  final String nombre;
  final Map<String, String> atributos;
  final bool sola;
  final String? texto;

  /// Es una etiqueta de cierre (`</c>`).
  final bool esCierre;

  bool get esTexto => texto != null;
}

String _local(String n) {
  final int i = n.indexOf(':');
  return i < 0 ? n : n.substring(i + 1);
}

String _entidades(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);'), (Match m) {
    final String e = m.group(1)!;
    switch (e) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
    }
    final int? c = e.startsWith('#x') ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
    if (c == null || c < 0 || c > 0x10FFFF || (c >= 0xD800 && c <= 0xDFFF)) return '';
    return String.fromCharCode(c);
  });
}

final RegExp _atributo = RegExp(r'''([^\s=/>]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');

List<_Pieza> _piezas(String xml) {
  final List<_Pieza> r = <_Pieza>[];
  int i = 0;
  while (i < xml.length) {
    final int menor = xml.indexOf('<', i);
    if (menor < 0) {
      r.add(_Pieza.texto(_entidades(xml.substring(i))));
      break;
    }
    if (menor > i) r.add(_Pieza.texto(_entidades(xml.substring(i, menor))));
    if (xml.startsWith('<!--', menor)) {
      final int f = xml.indexOf('-->', menor + 4);
      i = f < 0 ? xml.length : f + 3;
      continue;
    }
    if (xml.startsWith('<![CDATA[', menor)) {
      final int f = xml.indexOf(']]>', menor + 9);
      final int fin = f < 0 ? xml.length : f;
      r.add(_Pieza.texto(xml.substring(menor + 9, fin)));
      i = f < 0 ? xml.length : f + 3;
      continue;
    }
    final int mayor = xml.indexOf('>', menor);
    if (mayor < 0) throw const FormatException('XML cortado');
    String cuerpo = xml.substring(menor + 1, mayor);
    i = mayor + 1;
    if (cuerpo.startsWith('?') || cuerpo.startsWith('!')) continue;
    if (cuerpo.startsWith('/')) {
      r.add(_Pieza.cierra(_local(cuerpo.substring(1).trim())));
      continue;
    }
    final bool sola = cuerpo.endsWith('/');
    if (sola) cuerpo = cuerpo.substring(0, cuerpo.length - 1);
    final Match? n = RegExp(r'^\s*([^\s/>]+)').firstMatch(cuerpo);
    if (n == null) continue;
    final Map<String, String> atrs = <String, String>{};
    for (final Match a in _atributo.allMatches(cuerpo.substring(n.end))) {
      atrs[_local(a.group(1)!)] = _entidades(a.group(2) ?? a.group(3) ?? '');
    }
    r.add(_Pieza.abre(_local(n.group(1)!), atrs, sola: sola));
  }
  return r;
}

String _texto(Uint8List b) => utf8.decode(b, allowMalformed: true);

int _columna(String ref) {
  int c = 0;
  for (int i = 0; i < ref.length; i++) {
    final int u = ref.codeUnitAt(i);
    if (u >= 65 && u <= 90) {
      c = c * 26 + (u - 64);
    } else if (u >= 97 && u <= 122) {
      c = c * 26 + (u - 96);
    } else {
      break;
    }
  }
  return c - 1;
}

/// Topes para que una hoja enorme no llene la memoria.
const int _maxColumnas = 200;
const int _maxFilas = 5000;

String _numero(String v) {
  final String t = v.trim();
  final double? d = double.tryParse(t);
  if (d != null && d.isFinite && d == d.truncateToDouble() && d.abs() < 1e15) {
    return d.toInt().toString();
  }
  return t;
}

String? _rutaPrimeraHoja(Map<String, Uint8List> z) {
  final Uint8List? libro = z['xl/workbook.xml'];
  final Uint8List? rels = z['xl/_rels/workbook.xml.rels'];
  if (libro == null || rels == null) return null;
  String? id;
  for (final _Pieza p in _piezas(_texto(libro))) {
    if (!p.esTexto && p.nombre == 'sheet' && p.atributos.containsKey('id')) {
      id = p.atributos['id'];
      break;
    }
  }
  if (id == null) return null;
  for (final _Pieza p in _piezas(_texto(rels))) {
    if (!p.esTexto && p.nombre == 'Relationship' && p.atributos['Id'] == id) {
      final String? t = p.atributos['Target'];
      if (t == null) return null;
      return t.startsWith('/') ? t.substring(1) : 'xl/$t';
    }
  }
  return null;
}

/// La primera hoja de un .xlsx como filas de textos, todas del mismo largo. Lanza
/// [FormatException] si el archivo no se puede leer.
List<List<String>> leerXlsx(Uint8List bytes) => leerXlsxConUniones(bytes).filas;

/// 0.35.4: lo mismo que [leerXlsx] y, además, las celdas combinadas de la hoja (`<mergeCell ref="D2:D4"/>`),
/// cada una como (fila de arriba, columna de la izquierda, fila de abajo, columna de la derecha), contando
/// desde 0. Excel guarda el valor de una celda combinada solo en la de arriba a la izquierda.
({List<List<String>> filas, List<(int, int, int, int)> uniones}) leerXlsxConUniones(Uint8List bytes) {
  final Map<String, Uint8List> z = leerZip(bytes);
  String? ruta = _rutaPrimeraHoja(z);
  if (ruta == null || !z.containsKey(ruta)) ruta = 'xl/worksheets/sheet1.xml';
  final Uint8List? hoja = z[ruta];
  if (hoja == null) throw const FormatException('No encontré la hoja');
  final Uint8List? compartidas = z['xl/sharedStrings.xml'];
  final List<String> cadenas = compartidas == null ? <String>[] : _cadenasDe(_texto(compartidas));
  final String xml = _texto(hoja);
  return (filas: _filas(xml, cadenas), uniones: _uniones(xml));
}

/// La celda de una referencia («D2») como (fila, columna) desde 0; nulo si no se entiende.
(int, int)? _celdaDeRef(String ref) {
  final RegExpMatch? m = RegExp(r'^\$?([A-Za-z]{1,3})\$?(\d{1,7})$').firstMatch(ref.trim());
  if (m == null) return null;
  final int fila = int.parse(m.group(2)!) - 1;
  final int col = _columna(m.group(1)!);
  if (fila < 0 || col < 0) return null;
  return (fila, col);
}

/// Las celdas combinadas (`<mergeCell ref="D2:D4"/>`) de la hoja.
List<(int, int, int, int)> _uniones(String xml) {
  final List<(int, int, int, int)> r = <(int, int, int, int)>[];
  if (!xml.contains('mergeCell')) return r;
  for (final _Pieza p in _piezas(xml)) {
    if (p.esTexto || p.esCierre || p.nombre != 'mergeCell') continue;
    final List<String> partes = (p.atributos['ref'] ?? '').split(':');
    if (partes.length != 2) continue;
    final (int, int)? a = _celdaDeRef(partes[0]);
    final (int, int)? b = _celdaDeRef(partes[1]);
    if (a == null || b == null || b.$1 < a.$1 || b.$2 < a.$2) continue;
    r.add((a.$1, a.$2, b.$1, b.$2));
  }
  return r;
}

/// Cada `<si>` es la unión de sus `<t>`, sin los fonéticos (`<rPh>`).
List<String> _cadenasDe(String xml) {
  final List<String> r = <String>[];
  StringBuffer? actual;
  final List<String> pila = <String>[];
  for (final _Pieza p in _piezas(xml)) {
    if (p.esTexto) {
      if (actual != null && pila.isNotEmpty && pila.last == 't' && !pila.contains('rPh')) {
        actual.write(p.texto);
      }
    } else if (p.esCierre) {
      if (pila.isNotEmpty) pila.removeLast();
      if (p.nombre == 'si' && actual != null) {
        r.add(actual.toString());
        actual = null;
      }
    } else if (p.nombre == 'si' && p.sola) {
      r.add('');
    } else if (p.nombre == 'si') {
      actual = StringBuffer();
      pila.add('si');
    } else if (!p.sola) {
      pila.add(p.nombre);
    }
  }
  return r;
}

List<List<String>> _filas(String xml, List<String> cadenas) {
  final Map<int, Map<int, String>> celdas = <int, Map<int, String>>{};
  int fila = -1;
  int colSiguiente = 0;
  int? col;
  String tipo = '';
  String? valor;
  StringBuffer? enLinea;
  bool enV = false;
  bool enT = false;
  bool enIs = false;
  bool enCelda = false;

  void cerrarCelda() {
    if (col == null || fila < 0) return;
    String s = '';
    switch (tipo) {
      case 's':
        final int? i = int.tryParse((valor ?? '').trim());
        if (i != null && i >= 0 && i < cadenas.length) s = cadenas[i];
      case 'inlineStr':
        s = enLinea?.toString() ?? '';
      case 'str':
      case 'e':
        s = valor ?? '';
      case 'b':
        s = (valor ?? '').trim() == '1' ? '1' : ((valor ?? '').trim().isEmpty ? '' : '0');
      default:
        s = valor == null ? '' : _numero(valor!);
    }
    if (s.isEmpty || col! >= _maxColumnas) return;
    if (fila >= _maxFilas) throw const FormatException('Archivo demasiado grande');
    (celdas[fila] ??= <int, String>{})[col!] = s;
  }

  for (final _Pieza p in _piezas(xml)) {
    if (p.esTexto) {
      if (enCelda && enV) valor = (valor ?? '') + p.texto!;
      if (enCelda && enIs && enT) (enLinea ??= StringBuffer()).write(p.texto);
      continue;
    }
    if (p.esCierre) {
      switch (p.nombre) {
        case 'c':
          if (enCelda) cerrarCelda();
          enCelda = false;
          colSiguiente = (col ?? colSiguiente - 1) + 1;
        case 'v':
          enV = false;
        case 't':
          enT = false;
        case 'is':
          enIs = false;
      }
      continue;
    }
    switch (p.nombre) {
      case 'row':
        final int? r = int.tryParse(p.atributos['r'] ?? '');
        fila = r != null && r >= 1 ? r - 1 : fila + 1;
        colSiguiente = 0;
      case 'c':
        if (fila < 0) fila = 0;
        final String ref = p.atributos['r'] ?? '';
        col = ref.isNotEmpty ? _columna(ref) : colSiguiente;
        if (col! < 0) col = colSiguiente;
        tipo = p.atributos['t'] ?? '';
        valor = null;
        enLinea = null;
        if (p.sola) {
          colSiguiente = col! + 1;
        } else {
          enCelda = true;
        }
      case 'v':
        enV = !p.sola;
      case 'is':
        enIs = !p.sola;
      case 't':
        enT = !p.sola;
    }
  }
  if (celdas.isEmpty) return <List<String>>[];
  final int ultimaFila = celdas.keys.reduce((int a, int b) => a > b ? a : b);
  int ancho = 0;
  for (final Map<int, String> f in celdas.values) {
    for (final int c in f.keys) {
      if (c + 1 > ancho) ancho = c + 1;
    }
  }
  return <List<String>>[
    for (int i = 0; i <= ultimaFila; i++)
      <String>[for (int c = 0; c < ancho; c++) celdas[i]?[c] ?? ''],
  ];
}

