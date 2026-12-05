import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/sin_terminar.dart';

/// Medio número (0.12): cómo se escribe, las cuentas exactas, el armado con mitades y Excel.
void main() {
  group('cómo se escriben las cantidades', () {
    test('largo: medio número, 1 número, 1½ números, 2 números', () {
      expect(cantidadTexto(1, 2), 'medio número');
      expect(cantidadTexto(2, 2), '1 número');
      expect(cantidadTexto(3, 2), '1½ números');
      expect(cantidadTexto(4, 2), '2 números');
      expect(cantidadTexto(5, 2), '2½ números');
      expect(cantidadTexto(1), '1 número');
      expect(cantidadTexto(5), '5 números');
    });

    test('corto: ½, 1, 1½', () {
      expect(cantidadCorta(1, 2), '½');
      expect(cantidadCorta(2, 2), '1');
      expect(cantidadCorta(3, 2), '1½');
      expect(cantidadCorta(20, 2), '10');
      expect(cantidadSola(19, 2), '9½');
      expect(cantidadCorta(7), '7');
    });

    test('lector de pantalla: medio, uno y medio, 2 y medio', () {
      expect(cantidadParaLector(1, 2), 'medio');
      expect(cantidadParaLector(2, 2), '1');
      expect(cantidadParaLector(3, 2), 'uno y medio');
      expect(cantidadParaLector(5, 2), '2 y medio');
      expect(cantidadParaLector(4, 2), '2');
    });
  });

  group('las cuentas con medio número', () {
    test('1,000 por número: medio número paga RD\$500 por fecha y cobra RD\$5,000', () {
      final CuentasPorNumeros c = cuentasPorNumeros(1000, 100000, 10, medios: true);
      expect(c.cuadra, isTrue);
      expect(c.numeros, 100);
      expect(c.porFecha, 10);
      expect(fraseDeCuentas(c),
          'Son 100 números. Cada número cobra RD\$10,000. En cada fecha cobran 10 números. Medio número paga RD\$500 por fecha y cobra RD\$5,000.');
      // Sin medio número la frase es la de siempre.
      expect(fraseDeCuentas(cuentasPorNumeros(1000, 100000, 10)),
          'Son 100 números. Cada número cobra RD\$10,000. En cada fecha cobran 10 números.');
    });

    test('lo que paga cada número tiene que ser par', () {
      final CuentasPorNumeros c = cuentasPorNumeros(1001, 100100, 10, medios: true);
      expect(c.cuadra, isFalse);
      expect(c.error, 'Con medio número, lo que paga cada número tiene que ser par.');
      expect(cuentasPorNumeros(1001, 100100, 10).cuadra, isTrue);
      expect(cuentasPorNumeros(500, 50000, 10, medios: true).cuadra, isTrue);
    });

    test('muchas mitades suman exacto: cada medio número vale la mitad de un número', () {
      for (final int valor in <int>[2, 500, 1000, 1500, 2750, 10000]) {
        final Armado a = Armado(
          fechas: <DateTime>[for (int i = 0; i < 10; i++) DateTime(2027, 1, 1 + i)],
          personas: const <PersonaArmada>[],
          puestos: const <Puesto>[],
          cupo: 200,
          porFecha: 20,
          tope: 10,
          cuota: valor,
          escala: 2,
        );
        int suma = 0;
        for (int u = 1; u <= 200; u++) {
          suma += a.montoDe(1);
          expect(a.montoDe(u), u * a.cobroPorNumero ~/ 2, reason: 'valor $valor u $u');
          expect(a.montoDe(u) * 2, u * a.cobroPorNumero, reason: 'sin redondeo: valor $valor u $u');
        }
        expect(suma, a.montoDe(200));
        expect(a.montoDe(200), a.cobroPorNumero * 100);
        expect(a.repartePorFecha, valor * 100);
      }
    });

    test('el san de la cooperativa suma exacto: lo que cobran todos es lo que se reparte', () {
      final int cobrado = cooperativa.participaciones
          .fold(0, (int a, Participacion p) => a + cooperativa.cobroDeUnidades(p.numeros));
      expect(cobrado, 950000);
      final int paga = cooperativa.participaciones
          .fold(0, (int a, Participacion p) => a + cooperativa.cuotaDeUnidades(p.numeros));
      expect(paga, 95000);
    });
  });

  group('armar con mitades', () {
    Armado montar(int n, int porFecha, List<(String, int, int?)> filas, {int tope = 10}) {
      return Armado(
        fechas: <DateTime>[for (int i = 0; i < n; i++) DateTime(2027, 1, 1).add(Duration(days: 14 * i))],
        personas: <PersonaArmada>[
          for (int i = 0; i < filas.length; i++)
            PersonaArmada('p${i + 1}', miembroImportado(filas[i].$1, '809-555-0${100 + i}')),
        ],
        puestos: <Puesto>[
          for (int i = 0; i < filas.length; i++)
            Puesto('p${i + 1}', filas[i].$2, filas[i].$3, filas[i].$3 != null),
        ],
        cupo: n * porFecha,
        porFecha: porFecha,
        tope: tope,
        cuota: 1000,
        escala: 2,
      );
    }

    test('las sugerencias con mitades: «Caben 1½»', () {
      final List<List<(int, int)>> s = sugerenciasCupo(3, 10);
      final List<String> textos = <String>[for (final List<(int, int)> g in s) textoSugerencia(g, 2)];
      expect(textos, contains('1 persona de 1½'));
      expect(textos, contains('1 de 1 y 1 de medio'));
      expect(textoSugerencia(<(int, int)>[(1, 3)], 2), '1 persona de 1½');
      expect(textoSugerencia(<(int, int)>[(1, 2), (1, 1)], 2), '1 de 1 y 1 de medio');
      // Sin mitades el texto no cambia.
      expect(textoSugerencia(<(int, int)>[(4, 5)]), '4 personas de 5');
    });

    test('«partir» no deja nada por debajo de medio número', () {
      final Armado a = montar(2, 4, <(String, int, int?)>[('Medio', 1, 0), ('Uno', 2, 0), ('Uno y medio', 3, 1)]);
      expect(identical(a.partir(0, 1, 1), a), isTrue);
      final Armado b = a.partir(1, 1, 1);
      expect(b.puestos.every((Puesto p) => p.numeros >= 1), isTrue);
      expect(b.numerosDe('p2'), 2);
      expect(b.puestos.where((Puesto p) => p.personaId == 'p2').map((Puesto p) => p.numeros).toList()..sort(),
          <int>[1, 1]);
      final Armado c = a.partir(2, 1, 0);
      expect(c.puestos.where((Puesto p) => p.personaId == 'p3').map((Puesto p) => p.numeros).toList()..sort(),
          <int>[1, 2]);
      expect(identical(a.partir(1, 2, 1), a), isTrue);
    });

    test('«Acomodar» con varias parejas de medio número: cada fecha suma lo mismo y nadie queda por debajo de ½', () {
      final List<(String, int, int?)> filas = <(String, int, int?)>[
        ('Tres A', 3, null),
        ('Tres B', 3, null),
        ('Tres C', 3, null),
        ('Tres D', 3, null),
        ('Dos A', 2, null),
        ('Dos B', 2, null),
        ('Dos C', 2, null),
        for (int i = 1; i <= 6; i++) ('Medio $i', 1, null),
      ];
      final Armado a = montar(4, 6, filas, tope: 6);
      expect(a.sinDueno, 0);
      for (final String semilla in <String>['ABCD-EFGH', 'WXYZ-2345', 'K7QF-2M9X']) {
        final ResultadoAcomodo r = a.acomodar(semilla: semilla);
        expect(r.colocados, 13, reason: semilla);
        expect(r.sinLugar, isEmpty, reason: semilla);
        expect(r.armado.cuadra, isTrue, reason: semilla);
        for (int i = 0; i < 4; i++) {
          expect(r.armado.ocupadosEn(i), 6, reason: '$semilla fecha ${i + 1}');
        }
        expect(r.armado.puestos.length, 13, reason: 'nadie se parte: $semilla');
        expect(r.armado.puestos.every((Puesto p) => p.numeros >= 1), isTrue);
      }
    });

    test('el demo de la cooperativa lleva una pareja a medias en la misma fecha, una con «Turno pedido»', () {
      final Armado a = armadoCooperativa();
      final List<Puesto> medios = a.puestos.where((Puesto p) => p.numeros == 1).toList();
      expect(medios.length, 2);
      expect(medios[0].fecha, medios[1].fecha);
      expect(medios.where((Puesto p) => p.pedido).length, 1);
      expect(a.escala, 2);
      expect(a.ocupadosEn(medios.first.fecha!), 20);
    });

    test('el armado guardado conserva la escala', () {
      final Armado a = armadoCooperativa();
      final Armado b = armadoDeJson(armadoAJson(a));
      expect(b.escala, 2);
      expect(b.cupo, a.cupo);
      expect(<(String, int, int?)>[for (final Puesto p in b.puestos) (p.personaId, p.numeros, p.fecha)],
          <(String, int, int?)>[for (final Puesto p in a.puestos) (p.personaId, p.numeros, p.fecha)]);
    });
  });

  group('Excel con medio número', () {
    List<FilaImportada> leer(List<String> celdas) => leerTabla(
        'Nombre\tNúmeros\n${<String>[for (int i = 0; i < celdas.length; i++) 'Persona ${String.fromCharCode(65 + i)}\t${celdas[i]}'].join('\n')}').filas;

    test('«0,5», «0.5», «.5», «½», «1/2» y «medio» son medio número', () {
      final List<FilaImportada> f = leer(<String>['0,5', '0.5', '.5', '½', '1/2', 'medio']);
      expect(f.length, 6);
      for (final FilaImportada x in f) {
        expect(x.unidades, 1, reason: x.nombre);
        expect(x.medio, isTrue);
        expect(x.fraccion, isFalse);
      }
    });

    test('«1.5», «1,5», «1½» y «1 1/2» son uno y medio; un número entero sigue igual', () {
      final List<FilaImportada> f = leer(<String>['1.5', '1,5', '1½', '1 1/2', '5', '5.00']);
      expect(<int?>[for (final FilaImportada x in f) x.unidades], <int?>[3, 3, 3, 3, 10, 10]);
      expect(f[4].medio, isFalse);
    });

    test('otra fracción («0.25», «1/3») da «Lo mínimo es medio número.»', () {
      final List<FilaImportada> f = leer(<String>['0.25', '1/3', '0,5']);
      expect(f[0].fraccion, isTrue);
      expect(f[1].fraccion, isTrue);
      expect(problemaDeFila(f[0], 1000, hayFechas: false), 'Lo mínimo es medio número.');
      expect(problemaDeFila(f[1], 1000, hayFechas: false), 'Lo mínimo es medio número.');
      expect(problemaDeFila(f[2], 1000, hayFechas: false), isNull);
    });

    test('las fechas suman en mitades: 1½ + ½ es lo mismo que 2', () {
      final List<FilaImportada> f = <FilaImportada>[
        const FilaImportada(nombre: 'A', numeros: 1, medio: true, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'B', numeros: 0, medio: true, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'C', numeros: 2, fechaTexto: '24/12/2026'),
      ];
      expect(problemasDeFechas(f), isEmpty);
    });

    test('el san traído con mitades cuenta en mitades y exportar e importar da lo mismo', () {
      final List<FilaImportada> filas = <FilaImportada>[
        const FilaImportada(nombre: 'Ana Pérez', telefono: '809-555-0141', numeros: 1, medio: true, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'Beto Gil', telefono: '809-555-0142', numeros: 0, medio: true, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'Carla Soto', telefono: '809-555-0143', numeros: 1, fechaTexto: '24/12/2026'),
        const FilaImportada(nombre: 'Dani Paz', telefono: '809-555-0144', numeros: 1, fechaTexto: '24/12/2026'),
      ];
      final San san = sanDeImportacion(filas, 1000);
      expect(san.escala, 2);
      expect(san.numeros, 8);
      expect(san.numerosPorFecha, 4);
      expect(san.participaciones.map((Participacion p) => p.numeros).toList(), <int>[3, 1, 2, 2]);
      expect(san.cobroDeUnidades(3), 15000);
      expect(san.cobroDeUnidades(1), 5000);
      final String csv = exportarCsv(san);
      expect(csv, contains('0.5'));
      expect(csv, contains('1.5'));
      final TablaLeida t = leerTabla(csv);
      expect(<String>[for (final FilaImportada f in t.filas) f.nombre],
          <String>['Ana Pérez', 'Beto Gil', 'Carla Soto', 'Dani Paz']);
      expect(<int?>[for (final FilaImportada f in t.filas) f.unidades], <int?>[3, 1, 2, 2]);
      expect(valorDeFilas(t.filas), 1000);
      final San otra = sanDeImportacion(t.filas, 1000);
      expect(<int>[for (final Participacion p in otra.participaciones) p.numeros],
          <int>[for (final Participacion p in san.participaciones) p.numeros]);
    });

    test('un san sin mitades no cambia: números enteros y escala 1', () {
      final List<FilaImportada> filas = <FilaImportada>[
        const FilaImportada(nombre: 'Ana Pérez', telefono: '809-555-0141', numeros: 3, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'Beto Gil', telefono: '809-555-0142', numeros: 2, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'Carla Soto', telefono: '809-555-0143', numeros: 5, fechaTexto: '24/12/2026'),
      ];
      final San san = sanDeImportacion(filas, 1000);
      expect(san.escala, 1);
      expect(san.numeros, 10);
      expect(san.numerosPorFecha, 5);
      expect(san.participaciones.map((Participacion p) => p.numeros).toList(), <int>[3, 2, 5]);
      expect(exportarCsv(san), isNot(contains('.5')));
    });
  });
}
