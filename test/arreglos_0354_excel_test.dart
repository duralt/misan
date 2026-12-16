import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/excel.dart';
import 'package:misan/xlsx/crc32.dart';
import 'package:misan/xlsx/escribir_xlsx.dart';
import 'package:misan/xlsx/leer_xlsx.dart';
import 'package:misan/xlsx/zip.dart';

/// 0.35.4: arreglos de la lectura de Excel (revisión «logica-excel»): la fila de sumas con otros rótulos, las
/// fechas de una lista que no va por fecha, «Monto de entrega», un título encima de los encabezados, fechas
/// largas y «set», y fechas combinadas en vertical. Nombres y montos inventados.
void main() {
  /// Un zip sin comprimir hecho a mano (copia del ayudante de xlsx_test.dart).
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

  group('X1 · la fila de sumas con otros rótulos', () {
    test('«Total general», «TOTAL:», «Totales:», «Subtotal», «Suma» y «Sumas» no son personas; «Totó Prueba» sí', () {
      for (final String rotulo in <String>[
        'Total general', 'TOTAL:', 'Totales:', 'Subtotal', 'Suma', 'Sumas', 'Total', 'Totales',
      ]) {
        final TablaLeida t = leerTabla('Participantes\tNumeros\tMontos\tFechas de entrega\n'
            'Ana Prueba\t5\tRD\$10,000\t17/12/2026\n'
            'Totó Prueba\t5\tRD\$10,000\t24/12/2026\n'
            '$rotulo\t10\tRD\$20,000\t');
        expect(t.filas.map((FilaImportada f) => f.nombre).toList(), <String>['Ana Prueba', 'Totó Prueba'],
            reason: rotulo);
      }
    });
  });

  group('X2 · repararFechas con una lista que no va por fecha', () {
    test('ordenada por nombre: «12/1/2027» es el 12 ene y «12/3/2027» el 12 mar; nada corregido', () {
      final FechasReparadas r =
          repararFechas(<String>['28/1/2027', '12/1/2027', '17/12/2026', '12/3/2027', '24/12/2026']);
      expect(r.porTexto['12/1/2027'], DateTime(2027, 1, 12));
      expect(r.porTexto['12/3/2027'], DateTime(2027, 3, 12));
      expect(r.corregidas, 0);
    });

    test('ordenada por fecha con una al revés: igual que antes', () {
      final FechasReparadas r =
          repararFechas(<String>['17/12/2026', '24/12/2026', '1/12/2027', '28/1/2027']);
      expect(r.corregidas, 1);
      expect(r.porTexto['1/12/2027'], DateTime(2027, 1, 12));
      expect(r.fechas, <DateTime>[
        DateTime(2026, 12, 17), DateTime(2026, 12, 24), DateTime(2027, 1, 12), DateTime(2027, 1, 28),
      ]);
    });

    test('desordenada con una de verdad al revés (fuera de las fijas): se corrige', () {
      final FechasReparadas r =
          repararFechas(<String>['28/1/2027', '17/12/2026', '1/12/2027', '24/12/2026']);
      expect(r.porTexto['1/12/2027'], DateTime(2027, 1, 12));
      expect(r.corregidas, 1);
    });
  });

  group('X2b · lista por nombre: la primera y la última fecha del san no se voltean', () {
    test('san quincenal del 5 y el 20, de enero a julio, sin orden de fecha: nada corregido', () {
      final FechasReparadas r = repararFechas(<String>[
        '20/3/2027', '5/1/2027', '20/6/2027', '5/7/2027', '20/1/2027', '5/4/2027', '20/5/2027',
        '5/2/2027', '20/2/2027', '5/6/2027', '20/4/2027', '5/3/2027', '5/5/2027',
      ]);
      expect(r.porTexto['5/1/2027'], DateTime(2027, 1, 5));
      expect(r.porTexto['5/7/2027'], DateTime(2027, 7, 5));
      expect(r.porTexto['5/6/2027'], DateTime(2027, 6, 5));
      expect(r.corregidas, 0);
    });

    test('san semanal sin orden de fecha: la última, a una semana de las fijas, queda día/mes', () {
      final FechasReparadas r = repararFechas(<String>[
        '28/1/2027', '17/12/2026', '4/3/2027', '7/1/2027', '25/2/2027', '24/12/2026', '11/3/2027',
        '14/1/2027', '18/2/2027', '31/12/2026', '4/2/2027', '21/1/2027', '11/2/2027',
      ]);
      expect(r.porTexto['4/3/2027'], DateTime(2027, 3, 4));
      expect(r.porTexto['11/3/2027'], DateTime(2027, 3, 11));
      expect(r.porTexto['7/1/2027'], DateTime(2027, 1, 7));
      expect(r.corregidas, 0);
    });
  });

  group('X6 · «Monto de entrega» no es columna de fechas', () {
    test('el monto 50000 queda como monto y la fecha sale de la columna «Fecha»', () {
      final Uint8List x = escribirXlsx(<List<String>>[
        <String>['Participantes', 'Numeros', 'Monto de entrega', 'Fecha'],
        <String>['Ana Prueba', '5', celdaNumerica(50000), celdaNumerica(46373)],
      ]);
      final TablaLeida t = leerTabla(tablaDeXlsx(x));
      expect(t.conTitulos, isTrue);
      expect(t.totalEsCobro, isTrue);
      final FilaImportada f = t.filas.single;
      expect(f.total, 50000);
      expect(f.fecha, DateTime(2026, 12, 17));
    });
  });

  group('X9 · fechas largas y «set»', () {
    test('«jueves, 17 de diciembre de 2026», «17 de diciembre de 2026» y «12-set-2027»', () {
      expect(leerFecha('jueves, 17 de diciembre de 2026'), DateTime(2026, 12, 17));
      expect(leerFecha('17 de diciembre de 2026'), DateTime(2026, 12, 17));
      expect(leerFecha('12-set-2027'), DateTime(2027, 9, 12));
      expect(leerFecha('Miércoles 16 de diciembre de 2026'), DateTime(2026, 12, 16));
    });

    test('los formatos de antes dan lo mismo', () {
      expect(leerFecha('27/01/2027'), DateTime(2027, 1, 27));
      expect(leerFecha('2027-01-27'), DateTime(2027, 1, 27));
      expect(leerFecha('17-dic-26'), DateTime(2026, 12, 17));
      expect(leerFecha('17ene2027'), DateTime(2027, 1, 17));
      expect(leerFecha('12 sep 2027'), DateTime(2027, 9, 12));
      expect(leerFecha('31/02/2027'), isNull);
      expect(leerFecha('pronto'), isNull);
    });
  });

  group('X7 · un título encima de los encabezados', () {
    test('«San Navideño 2026» arriba se descarta y los títulos se leen', () {
      final TablaLeida t = leerTabla('San Navideño 2026\nParticipantes\tNumeros\nAna Prueba\t5\n');
      expect(t.conTitulos, isTrue);
      expect(t.filas.length, 1);
      expect(t.filas.single.nombre, 'Ana Prueba');
      expect(t.filas.single.numeros, 5);
    });

    test('una lista sin títulos se lee igual que antes', () {
      final TablaLeida t = leerTabla(
          'Marcela Díaz\t809-555-0141\t5\t5000\t27/01/2027\nLuis Rodríguez\t829-555-0142\t4\t4000\t27/02/2027');
      expect(t.conTitulos, isFalse);
      expect(t.filas.length, 2);
      expect(t.filas.first.nombre, 'Marcela Díaz');
      expect(t.filas.first.telefono, '809-555-0141');
      expect(t.filas.last.numeros, 4);
      expect(t.filas.last.fechaTexto, '27/02/2027');
    });

    test('en .xlsx, las fechas guardadas como número se convierten debajo de la fila de títulos', () {
      final Uint8List x = escribirXlsx(<List<String>>[
        <String>['San Navideño 2026'],
        <String>['Participantes', 'Numeros', 'Fechas de entrega'],
        <String>['Ana Prueba', '5', celdaNumerica(46373)],
      ]);
      final TablaLeida t = leerTabla(tablaDeXlsx(x));
      expect(t.conTitulos, isTrue);
      expect(t.filas.single.nombre, 'Ana Prueba');
      expect(t.filas.single.fecha, DateTime(2026, 12, 17));
    });
  });

  group('X3 · fechas combinadas en vertical', () {
    test('D2:D4 combinada: las tres filas traen el 17 dic 2026 y las fechas cuadran', () {
      final Map<String, Uint8List> z = leerZip(escribirXlsx(<List<String>>[
        <String>['Participantes', 'Numeros', 'Montos', 'Fechas de entrega'],
        <String>['Ana Prueba', '5', '50000', '17/12/2026'],
        <String>['Beto Prueba', '3', '30000', ''],
        <String>['Carla Prueba', '2', '20000', ''],
        <String>['Dani Prueba', '10', '100000', '24/12/2026'],
      ]));
      final String hoja = utf8.decode(z['xl/worksheets/sheet1.xml']!).replaceFirst(
          '</sheetData>', '</sheetData><mergeCells count="1"><mergeCell ref="D2:D4"/></mergeCells>');
      z['xl/worksheets/sheet1.xml'] = Uint8List.fromList(utf8.encode(hoja));
      final Uint8List x = zipDe(z);

      // leerXlsx sigue dando lo mismo (las celdas de abajo, vacías); las uniones salen aparte.
      final List<List<String>> crudo = leerXlsx(x);
      expect(crudo[2][3], '');
      expect(crudo[3][3], '');
      expect(leerXlsxConUniones(x).uniones, <(int, int, int, int)>[(1, 3, 3, 3)]);

      final TablaLeida t = leerTabla(tablaDeXlsx(x));
      expect(t.filas.length, 4);
      expect(t.filas.map((FilaImportada f) => f.fecha).toList(), <DateTime?>[
        DateTime(2026, 12, 17), DateTime(2026, 12, 17), DateTime(2026, 12, 17), DateTime(2026, 12, 24),
      ]);
      expect(problemasDeFechas(t.filas), isEmpty);
    });
  });
}
