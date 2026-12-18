import 'package:flutter_test/flutter_test.dart';
import 'package:misan/excel.dart';

/// 0.38.1: la primera fecha con dos lecturas, en un archivo por fecha, se decide mirando hacia delante.
void main() {
  group('primera fecha al revés', () {
    test('primera fecha al revés (día ≤ 12) seguida de fechas fijas: se corrige', () {
      // «1/5/2027» era el 5 de enero (Excel en inglés); las demás solo tienen una lectura.
      final FechasReparadas r = repararFechas(<String>['1/5/2027', '15/1/2027', '25/1/2027', '15/2/2027']);
      expect(r.porTexto['1/5/2027'], DateTime(2027, 1, 5));
      expect(r.corregidas, 1);
      expect(r.fechas, <DateTime>[
        DateTime(2027, 1, 5), DateTime(2027, 1, 15), DateTime(2027, 1, 25), DateTime(2027, 2, 15),
      ]);
    });

    test('todo el archivo en mes/día: la primera ya no arrastra a las demás', () {
      final FechasReparadas r = repararFechas(<String>['1/5/2027', '1/12/2027', '1/19/2027', '1/26/2027']);
      expect(r.fechas, <DateTime>[
        DateTime(2027, 1, 5), DateTime(2027, 1, 12), DateTime(2027, 1, 19), DateTime(2027, 1, 26),
      ]);
      expect(r.corregidas, 2);
    });

    test('varias dudosas seguidas antes de la primera fija (texto mes/día)', () {
      final FechasReparadas r =
          repararFechas(<String>['2/3/2027', '2/10/2027', '3/1/2027', '17/3/2027', '4/2/2027', '18/4/2027']);
      expect(r.fechas, <DateTime>[
        DateTime(2027, 2, 3), DateTime(2027, 2, 10), DateTime(2027, 3, 1), DateTime(2027, 3, 17),
        DateTime(2027, 4, 2), DateTime(2027, 4, 18),
      ]);
    });

    test('primera y segunda en día/mes, la tercera al revés', () {
      final FechasReparadas r =
          repararFechas(<String>['3/2/2027', '10/2/2027', '3/1/2027', '17/3/2027', '4/2/2027', '18/4/2027']);
      expect(r.fechas, <DateTime>[
        DateTime(2027, 2, 3), DateTime(2027, 2, 10), DateTime(2027, 3, 1), DateTime(2027, 3, 17),
        DateTime(2027, 4, 2), DateTime(2027, 4, 18),
      ]);
    });

    test('quincenal al revés: 5 ene, 20 ene, 5 feb, 20 feb', () {
      final FechasReparadas r = repararFechas(<String>['1/5/2027', '20/1/2027', '2/5/2027', '20/2/2027']);
      expect(r.fechas, <DateTime>[
        DateTime(2027, 1, 5), DateTime(2027, 1, 20), DateTime(2027, 2, 5), DateTime(2027, 2, 20),
      ]);
    });

    test('si sus dos lecturas quedan después de la siguiente fija: día/mes como antes', () {
      final FechasReparadas r = repararFechas(<String>['3/4/2027', '20/1/2027', '10/1/2027']);
      expect(r.porTexto['3/4/2027'], DateTime(2027, 4, 3));
    });

    test('archivo en orden: intacto', () {
      final FechasReparadas r = repararFechas(<String>['5/1/2027', '12/1/2027', '19/1/2027', '26/1/2027']);
      expect(r.corregidas, 0);
      expect(r.fechas, <DateTime>[
        DateTime(2027, 1, 5), DateTime(2027, 1, 12), DateTime(2027, 1, 19), DateTime(2027, 1, 26),
      ]);
    });

    test('san quincenal del 5 y el 20, en orden: intacto', () {
      final List<String> textos = <String>[
        '5/1/2027', '20/1/2027', '5/2/2027', '20/2/2027', '5/3/2027', '20/3/2027', '5/4/2027',
      ];
      final FechasReparadas r = repararFechas(textos);
      expect(r.corregidas, 0);
      expect(r.porTexto['5/1/2027'], DateTime(2027, 1, 5));
      expect(r.porTexto['5/4/2027'], DateTime(2027, 4, 5));
    });

    test('san quincenal del 5 y el 20, sin orden de fecha: intacto', () {
      final FechasReparadas r = repararFechas(<String>[
        '20/3/2027', '5/1/2027', '20/6/2027', '5/7/2027', '20/1/2027', '5/4/2027', '20/5/2027',
        '5/2/2027', '20/2/2027', '5/6/2027', '20/4/2027', '5/3/2027', '5/5/2027',
      ]);
      expect(r.porTexto['5/1/2027'], DateTime(2027, 1, 5));
      expect(r.porTexto['5/7/2027'], DateTime(2027, 7, 5));
      expect(r.corregidas, 0);
    });

    test('todas con dos lecturas: intactas (día/mes)', () {
      final FechasReparadas r = repararFechas(<String>['3/2/2027', '1/2/2027', '4/3/2027', '2/5/2027']);
      expect(r.porTexto['3/2/2027'], DateTime(2027, 2, 3));
      expect(r.porTexto['1/2/2027'], DateTime(2027, 2, 1));
      expect(r.porTexto['4/3/2027'], DateTime(2027, 3, 4));
      expect(r.porTexto['2/5/2027'], DateTime(2027, 5, 2));
    });
  });
}
