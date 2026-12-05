import 'dart:convert';
import 'dart:typed_data';

import 'crc32.dart';

String _x(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Los caracteres de control no son válidos en XML 1.0 (salvo tab y saltos de línea).
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _letras(int c) {
  String s = '';
  int n = c + 1;
  while (n > 0) {
    final int r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

/// Un .xlsx mínimo y válido con [filas] como texto en una hoja llamada [hoja]: zip sin comprimir
/// (método 0, con CRC-32), todas las celdas como `inlineStr` y columnas un poco anchas.
Uint8List escribirXlsx(List<List<String>> filas, {String hoja = 'San'}) =>
    escribirXlsxHojas(<String, List<List<String>>>{hoja: filas});

/// Una celda que va como número (no como texto): así se puede sumar en la hoja de cálculo.
String celdaNumerica(int n) => '\u0001$n';

String _hojaXml(List<List<String>> filas) {
  final int ancho = filas.fold(0, (int a, List<String> f) => f.length > a ? f.length : a);
  final StringBuffer datos = StringBuffer();
  for (int i = 0; i < filas.length; i++) {
    datos.write('<row r="${i + 1}">');
    for (int c = 0; c < filas[i].length; c++) {
      final String v = filas[i][c];
      if (v.isEmpty) continue;
      if (v.startsWith('\u0001')) {
        datos.write('<c r="${_letras(c)}${i + 1}"><v>${v.substring(1)}</v></c>');
        continue;
      }
      final String espacio = v != v.trim() || v.contains('\n') ? ' xml:space="preserve"' : '';
      datos.write('<c r="${_letras(c)}${i + 1}" t="inlineStr"><is><t$espacio>${_x(v)}</t></is></c>');
    }
    datos.write('</row>');
  }
  final String columnas = ancho == 0
      ? ''
      : '<cols><col min="1" max="$ancho" width="22" customWidth="1"/></cols>';
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '$columnas<sheetData>$datos</sheetData></worksheet>';
}

/// Un .xlsx con varias hojas, en el orden del mapa (`xl/worksheets/sheet1.xml`, `sheet2.xml`…).
Uint8List escribirXlsxHojas(Map<String, List<List<String>>> hojas) {
  final List<String> nombres = hojas.keys.toList();
  final Map<String, String> archivos = <String, String>{
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '${<String>[for (int i = 0; i < nombres.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
            '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets>${<String>[for (int i = 0; i < nombres.length; i++) '<sheet name="${_x(nombres[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '${<String>[for (int i = 0; i < nombres.length; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
            '</Relationships>',
    for (int i = 0; i < nombres.length; i++) 'xl/worksheets/sheet${i + 1}.xml': _hojaXml(hojas[nombres[i]]!),
  };
  return _zip(<String, Uint8List>{
    for (final MapEntry<String, String> e in archivos.entries)
      e.key: Uint8List.fromList(utf8.encode(e.value)),
  });
}

Uint8List _zip(Map<String, Uint8List> archivos) {
  final BytesBuilder salida = BytesBuilder();
  final BytesBuilder central = BytesBuilder();
  int u16(int v) => v & 0xFFFF;
  void w16(BytesBuilder b, int v) => b.add(<int>[v & 0xFF, (v >> 8) & 0xFF]);
  void w32(BytesBuilder b, int v) =>
      b.add(<int>[v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
  // 1 ene 2026, 00:00 en formato DOS.
  final int hora = u16(0);
  final int fecha = u16(((2026 - 1980) << 9) | (1 << 5) | 1);
  for (final MapEntry<String, Uint8List> e in archivos.entries) {
    final Uint8List nombre = Uint8List.fromList(utf8.encode(e.key));
    final int crc = crc32(e.value);
    final int posicion = salida.length;
    w32(salida, 0x04034B50);
    w16(salida, 20);
    w16(salida, 0x0800);
    w16(salida, 0);
    w16(salida, hora);
    w16(salida, fecha);
    w32(salida, crc);
    w32(salida, e.value.length);
    w32(salida, e.value.length);
    w16(salida, nombre.length);
    w16(salida, 0);
    salida.add(nombre);
    salida.add(e.value);

    w32(central, 0x02014B50);
    w16(central, 20);
    w16(central, 20);
    w16(central, 0x0800);
    w16(central, 0);
    w16(central, hora);
    w16(central, fecha);
    w32(central, crc);
    w32(central, e.value.length);
    w32(central, e.value.length);
    w16(central, nombre.length);
    w16(central, 0);
    w16(central, 0);
    w16(central, 0);
    w16(central, 0);
    w32(central, 0);
    w32(central, posicion);
    central.add(nombre);
  }
  final int inicioCentral = salida.length;
  salida.add(central.toBytes());
  w32(salida, 0x06054B50);
  w16(salida, 0);
  w16(salida, 0);
  w16(salida, archivos.length);
  w16(salida, archivos.length);
  w32(salida, central.length);
  w32(salida, inicioCentral);
  w16(salida, 0);
  return salida.toBytes();
}
