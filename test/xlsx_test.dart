import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivo_elegido.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/pantallas/importar.dart' show leerArchivoElegido;
import 'package:misan/xlsx/crc32.dart';
import 'package:misan/xlsx/escribir_xlsx.dart';
import 'package:misan/xlsx/inflar.dart';
import 'package:misan/xlsx/leer_xlsx.dart';
import 'package:misan/xlsx/zip.dart';

/// Leer y escribir .xlsx en Dart puro. Los dos archivos de `test/fixtures/` los dejó hechos Alexis:
/// no se regeneran.
void main() {
  Uint8List archivo(String nombre) => File('test/fixtures/$nombre').readAsBytesSync();
  String texto(String nombre) => File('test/fixtures/$nombre').readAsStringSync();

  /// El texto de unos 20 KB con repeticiones: frases que se repiten y números que cambian.
  String textoGrande() {
    final Random azar = Random(7);
    const List<String> palabras = <String>[
      'número', 'fecha', 'cobra', 'paga', 'persona', 'Ángel', 'Yokasta', 'RD\$10,000', 'san',
    ];
    final StringBuffer b = StringBuffer();
    while (b.length < 20000) {
      b.write('${palabras[azar.nextInt(palabras.length)]} ');
      if (azar.nextInt(10) == 0) b.write('${azar.nextInt(100000)}\n');
      if (azar.nextInt(25) == 0) b.write('La fecha de cobro se repite en cada ronda del san. ');
    }
    return b.toString();
  }

  Uint8List comprimir(List<int> datos, int nivel) =>
      Uint8List.fromList(ZLibEncoder(raw: true, level: nivel).convert(datos));

  int tipoDelPrimerBloque(Uint8List d) => (d[0] >> 1) & 3;

  group('inflar', () {
    test('un bloque guardado (nivel 0)', () {
      final Uint8List original = Uint8List.fromList(utf8.encode(textoGrande()));
      final Uint8List c = comprimir(original, 0);
      expect(tipoDelPrimerBloque(c), 0);
      expect(inflar(c), original);
    });

    test('un bloque de Huffman fijo (texto corto)', () {
      final Uint8List original = Uint8List.fromList(utf8.encode('hola hola hola, MiSan'));
      final Uint8List c = comprimir(original, 6);
      expect(tipoDelPrimerBloque(c), 1);
      expect(inflar(c), original);
    });

    test('un bloque de Huffman dinámico (texto de 20 KB, niveles 1 y 9)', () {
      final Uint8List original = Uint8List.fromList(utf8.encode(textoGrande()));
      expect(original.length, greaterThan(19000));
      for (final int nivel in <int>[1, 9]) {
        final Uint8List c = comprimir(original, nivel);
        expect(c.length, lessThan(original.length), reason: 'nivel $nivel');
        expect(inflar(c), original, reason: 'nivel $nivel');
      }
      expect(tipoDelPrimerBloque(comprimir(original, 9)), 2);
    });

    test('datos vacíos comprimidos y niveles intermedios dan lo mismo', () {
      expect(inflar(comprimir(<int>[], 6)), isEmpty);
      final Uint8List original = Uint8List.fromList(utf8.encode(textoGrande()));
      for (final int nivel in <int>[2, 4, 6, 8]) {
        expect(inflar(comprimir(original, nivel)), original, reason: 'nivel $nivel');
      }
    });

    test('datos cortados a la mitad lanzan FormatException', () {
      final Uint8List original = Uint8List.fromList(utf8.encode(textoGrande()));
      for (final int nivel in <int>[0, 1, 9]) {
        final Uint8List c = comprimir(original, nivel);
        final Uint8List mitad = Uint8List.sublistView(c, 0, c.length ~/ 2);
        expect(() => inflar(mitad), throwsFormatException, reason: 'nivel $nivel');
      }
    });

    test('basura y bloque de tipo no válido lanzan FormatException', () {
      expect(() => inflar(Uint8List.fromList(<int>[0x07])), throwsFormatException);
      expect(() => inflar(Uint8List(0)), throwsFormatException);
    });
  });

  group('leerZip', () {
    test('bytes que no son un zip lanzan FormatException', () {
      expect(() => leerZip(Uint8List.fromList(utf8.encode('esto no es un zip, es texto'))),
          throwsFormatException);
      expect(() => leerZip(Uint8List(0)), throwsFormatException);
    });

    test('un zip cortado lanza FormatException', () {
      final Uint8List z = archivo('san_como_excel.xlsx');
      expect(() => leerZip(Uint8List.sublistView(z, 0, z.length ~/ 2)), throwsFormatException);
    });

    test('lee los archivos de los dos .xlsx de prueba', () {
      final Map<String, Uint8List> comprimido = leerZip(archivo('san_como_excel.xlsx'));
      expect(comprimido.keys, contains('xl/worksheets/sheet1.xml'));
      expect(comprimido.keys, contains('xl/sharedStrings.xml'));
      final Map<String, Uint8List> guardado = leerZip(archivo('modelo_guardado.xlsx'));
      expect(guardado.keys, contains('xl/worksheets/sheet1.xml'));
    });
  });

  group('leerXlsx y tablaDeXlsx', () {
    test('san_como_excel.xlsx (comprimido, cadenas compartidas, fórmulas, fechas) da el .tsv', () {
      expect(tablaDeXlsx(archivo('san_como_excel.xlsx')), texto('san_como_excel.tsv'));
    });

    test('modelo_guardado.xlsx (sin comprimir, cadenas en la celda, una celda que falta)', () {
      expect(tablaDeXlsx(archivo('modelo_guardado.xlsx')), texto('modelo_guardado.tsv'));
    });

    test('todas las filas salen con el mismo largo', () {
      final List<List<String>> f = leerXlsx(archivo('modelo_guardado.xlsx'));
      expect(f.map((List<String> x) => x.length).toSet().length, 1);
    });

    test('de punta a punta: 26 personas, 100 números, 10 fechas y 4 corregidas', () {
      final TablaLeida tabla = leerTabla(tablaDeXlsx(archivo('san_como_excel.xlsx')));
      expect(tabla.conTitulos, isTrue);
      expect(tabla.totalEsCobro, isTrue);
      final ({List<FilaImportada> filas, int corregidas}) r = repararFilas(tabla.filas);
      expect(r.filas.length, 26);
      expect(r.corregidas, 4);
      final List<DateTime> fechas = <DateTime>{
        for (final FilaImportada f in r.filas) f.fecha!,
      }.toList()
        ..sort();
      expect(fechas.length, 10);
      expect(fechas,
          containsAll(<DateTime>[
            DateTime(2027, 1, 12),
            DateTime(2027, 2, 12),
            DateTime(2027, 3, 12),
            DateTime(2027, 4, 12),
          ]));
      expect(r.filas.fold(0, (int a, FilaImportada f) => a + (f.numeros ?? 0)), 100);
      final int? valor = valorDeFilas(r.filas, totalEsCobro: true, fechas: fechas.length);
      expect(valor, 1000);
      expect(valor! * fechas.length, 10000);
      final San san = sanDeImportacion(r.filas, valor);
      expect(san.cobroPorNumero, 10000);
      expect(problemasDeFechas(r.filas), isEmpty);
    });
  });

  group('escribirXlsx', () {
    test('lo que se escribe se vuelve a leer igual, con tildes, & y <', () {
      final List<List<String>> filas = <List<String>>[
        <String>['Nombre', 'Teléfono', 'Notas'],
        <String>['Ana & Luis Féliz', '', 'a < b > c "d"'],
        <String>['Ñandú Ángel', '809-555-0101', '  con espacios  '],
        <String>['Última', '3', ''],
      ];
      expect(leerXlsx(escribirXlsx(filas)), filas);
    });

    test('es un zip sin comprimir con los cinco archivos', () {
      final Map<String, Uint8List> z = leerZip(escribirXlsx(<List<String>>[
        <String>['a'],
      ]));
      expect(z.keys.toSet(), <String>{
        '[Content_Types].xml',
        '_rels/.rels',
        'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels',
        'xl/worksheets/sheet1.xml',
      });
      expect(utf8.decode(z['xl/workbook.xml']!), contains('name="San"'));
    });
  });

  group('leerArchivoElegido', () {
    test('un .xlsx se lee por el nombre y por los bytes que empiezan por PK', () {
      final Uint8List bytes = archivo('san_como_excel.xlsx');
      for (final String nombre in <String>['mi san.XLSX', 'sin_extension']) {
        final ({TablaLeida? tabla, String? error}) r =
            leerArchivoElegido(ArchivoElegido(nombre, bytes));
        expect(r.error, isNull, reason: nombre);
        expect(r.tabla!.filas.length, 26, reason: nombre);
      }
    });

    test('un CSV se lee como texto UTF-8', () {
      final ArchivoElegido a = ArchivoElegido(
          'san.csv', Uint8List.fromList(utf8.encode('Nombre,Teléfono,Números\nAna,809-555-0141,5')));
      final ({TablaLeida? tabla, String? error}) r = leerArchivoElegido(a);
      expect(r.tabla!.filas.single.nombre, 'Ana');
    });

    test('los errores dicen qué hacer', () {
      expect(
          leerArchivoElegido(ArchivoElegido('x.xlsx', Uint8List.fromList(<int>[1, 2, 3]))).error,
          'No pude leer ese archivo. Prueba a guardarlo como .xlsx o a copiar y pegar las columnas.');
      expect(
          leerArchivoElegido(ArchivoElegido('viejo.xls', Uint8List.fromList(<int>[0xD0, 0xCF]))).error,
          'Ese es un Excel antiguo (.xls). Ábrelo y guárdalo como .xlsx.');
      expect(
          leerArchivoElegido(ArchivoElegido('vacio.csv', Uint8List.fromList(utf8.encode('Nombre,Números\n')))).error,
          'Ese archivo no tiene filas con nombres.');
    });
  });

  /// Un zip sin comprimir hecho a mano.
  Uint8List zipDe(Map<String, Uint8List> archivos) {
    final BytesBuilder s = BytesBuilder();
    final BytesBuilder c = BytesBuilder();
    void w16(BytesBuilder b, int v) => b.add(<int>[v & 255, (v >> 8) & 255]);
    void w32(BytesBuilder b, int v) =>
        b.add(<int>[v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >> 24) & 255]);
    for (final MapEntry<String, Uint8List> e in archivos.entries) {
      final List<int> n = utf8.encode(e.key);
      final int pos = s.length;
      final int crc = crc32(e.value);
      w32(s, 0x04034B50);
      for (final int v in <int>[20, 0, 0, 0, 0]) {
        w16(s, v);
      }
      w32(s, crc);
      w32(s, e.value.length);
      w32(s, e.value.length);
      w16(s, n.length);
      w16(s, 0);
      s.add(n);
      s.add(e.value);
      w32(c, 0x02014B50);
      for (final int v in <int>[20, 20, 0, 0, 0, 0]) {
        w16(c, v);
      }
      w32(c, crc);
      w32(c, e.value.length);
      w32(c, e.value.length);
      w16(c, n.length);
      for (final int v in <int>[0, 0, 0, 0]) {
        w16(c, v);
      }
      w32(c, 0);
      w32(c, pos);
      c.add(n);
    }
    final int inicio = s.length;
    s.add(c.toBytes());
    w32(s, 0x06054B50);
    w16(s, 0);
    w16(s, 0);
    w16(s, archivos.length);
    w16(s, archivos.length);
    w32(s, c.length);
    w32(s, inicio);
    w16(s, 0);
    return s.toBytes();
  }

  /// La posición de la primera entrada del directorio central.
  int centralDe(Uint8List z) {
    for (int i = 0; i + 3 < z.length; i++) {
      if (z[i] == 0x50 && z[i + 1] == 0x4B && z[i + 2] == 1 && z[i + 3] == 2) return i;
    }
    throw StateError('sin directorio central');
  }

  Uint8List parchado(Uint8List z, int desplazamiento, int valor, {int bytes = 2}) {
    final Uint8List r = Uint8List.fromList(z);
    final int o = centralDe(r) + desplazamiento;
    for (int i = 0; i < bytes; i++) {
      r[o + i] = (valor >> (8 * i)) & 255;
    }
    return r;
  }

  group('topes de memoria', () {
    test('una celda en XFD1 no crea filas anchas', () {
      final Map<String, Uint8List> z = leerZip(escribirXlsx(<List<String>>[
        <String>['a'],
      ]));
      final String hoja = utf8
          .decode(z['xl/worksheets/sheet1.xml']!)
          .replaceFirst('<row r="1">', '<row r="1"><c r="XFD1" t="inlineStr"><is><t>lejos</t></is></c>');
      z['xl/worksheets/sheet1.xml'] = Uint8List.fromList(utf8.encode(hoja));
      final List<List<String>> filas = leerXlsx(zipDe(z));
      expect(filas.length, 1);
      expect(filas.first.length, lessThanOrEqualTo(200));
      expect(filas.first.first, 'a');
    });

    test('una fila de 250 columnas sale con 200', () {
      final List<List<String>> filas = leerXlsx(escribirXlsx(<List<String>>[
        <String>[for (int i = 0; i < 250; i++) 'c$i'],
      ]));
      expect(filas.first.length, 200);
      expect(filas.first.last, 'c199');
    });

    test('más de 5,000 filas con datos lanzan FormatException «demasiado grande»', () {
      final Uint8List x = escribirXlsx(<List<String>>[
        for (int i = 0; i < 5001; i++) <String>['p$i'],
      ]);
      expect(() => leerXlsx(x), throwsA(isA<FormatException>()));
      expect(leerArchivoElegido(ArchivoElegido('grande.xlsx', x)).error,
          'Ese archivo es demasiado grande. Deja solo la hoja con la gente del san.');
      expect(
          leerXlsx(escribirXlsx(<List<String>>[
            for (int i = 0; i < 5000; i++) <String>['p$i'],
          ])).length,
          5000);
    });

    test('inflar corta en cuanto la salida pasa de maximo', () {
      final Uint8List original = Uint8List.fromList(utf8.encode(textoGrande()));
      final Uint8List c = comprimir(original, 9);
      expect(() => inflar(c, maximo: 1000), throwsFormatException);
      expect(() => inflar(c, maximo: original.length - 1), throwsFormatException);
      expect(inflar(c, maximo: original.length), original);
    });

    test('un tamaño declarado falso (menor que el real) lanza FormatException', () {
      final Uint8List guardado = escribirXlsx(<List<String>>[
        <String>['hola'],
      ]);
      expect(() => leerZip(parchado(guardado, 24, 3, bytes: 4)), throwsFormatException);
      final Uint8List comprimido = archivo('san_como_excel.xlsx');
      expect(() => leerZip(parchado(comprimido, 24, 5, bytes: 4)), throwsFormatException);
      // Mayor que el real también es falso.
      expect(() => leerZip(parchado(comprimido, 24, 60000, bytes: 4)), throwsFormatException);
    });

    test('lo declarado que suma más de 20 MB se rechaza antes de descomprimir', () {
      final Uint8List z = escribirXlsx(<List<String>>[
        <String>['hola'],
      ]);
      expect(() => leerZip(parchado(z, 24, 25 * 1024 * 1024, bytes: 4)), throwsFormatException);
    });

    test('un método distinto de 0 y 8 y una entrada cifrada se rechazan', () {
      final Uint8List z = escribirXlsx(<List<String>>[
        <String>['hola'],
      ]);
      expect(() => leerZip(parchado(z, 10, 14)), throwsFormatException);
      expect(() => leerZip(parchado(z, 8, 1)), throwsFormatException);
    });
  });
}
