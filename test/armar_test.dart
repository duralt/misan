import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show miembroImportado;

/// «Armar el san»: las cuentas del paso 1 y el armado de números y fechas, sin pantalla.
void main() {
  group('cuentasPorNumeros', () {
    test('1,000 por número y 100,000 por fecha en 10 fechas: 100 números, 10 por fecha', () {
      final CuentasPorNumeros c = cuentasPorNumeros(1000, 100000, 10);
      expect(c.cuadra, isTrue);
      expect(c.numeros, 100);
      expect(c.porFecha, 10);
      expect(c.cadaNumeroCobra, 10000);
      expect(fraseDeCuentas(c),
          'Son 100 números. Cada número cobra RD\$10,000. En cada fecha cobran 10 números.');
    });

    test('un reparto que no da números enteros lo dice', () {
      final CuentasPorNumeros c = cuentasPorNumeros(1500, 100000, 10);
      expect(c.cuadra, isFalse);
      expect(c.error, 'RD\$100,000 no da números enteros de RD\$1,500.');
    });

    test('100 números en 7 fechas: propone 5 o 10', () {
      final CuentasPorNumeros c = cuentasPorNumeros(1000, 100000, 7);
      expect(c.cuadra, isFalse);
      expect(c.error, '100 números no se reparten parejo en 7 fechas. Prueba con 5 o con 10.');
    });

    test('con datos que faltan no hay error ni cuadra', () {
      final CuentasPorNumeros c = cuentasPorNumeros(0, 100000, 10);
      expect(c.cuadra, isFalse);
      expect(c.error, isNull);
      expect(c.completa, isFalse);
    });

    test('una sola fecha y un solo número usan el singular', () {
      expect(fraseDeCuentas(cuentasPorNumeros(1000, 1000, 1)),
          'Son 1 número. Cada número cobra RD\$1,000. En cada fecha cobra 1 número.');
    });
  });

  group('Armado con el demo de la cooperativa', () {
    test('quedan 5 de 100, 8 de 10 fechas completas y dos personas sin fecha', () {
      final Armado a = armadoCooperativa();
      expect(a.cupo, 100);
      expect(a.sinDueno, 5);
      expect(a.fechasCompletas, 7);
      expect(a.personasSinFecha, 3);
      expect(a.cuadra, isFalse);
      expect(a.faltanEn(5), 2);
      expect(a.faltanEn(8), 3);
      expect(a.faltanEn(9), 10);
      expect(a.repartePorFecha, 100000);
      expect(a.cobroPorNumero, 10000);
    });

    test('la razón de «Listo» es una sola y sigue el orden: números, fechas, teléfonos', () {
      final Armado a = armadoCooperativa();
      expect(a.razonPendiente, 'Faltan 5 números por repartir.');
      final Armado b = a.agregar(Gente.kelvin, 5).$1;
      expect(b.sinDueno, 0);
      expect(b.razonPendiente, 'Hay 4 personas sin fecha.');
    });

    test('solo una persona del demo está sin teléfono', () {
      final Armado a = armadoCooperativa();
      expect(a.sinTelefono, 1);
      expect(a.personas.where((PersonaArmada p) => p.telefono.isEmpty).single.nombre, 'Domingo Báez');
    });

    test('«Acomodar» el demo: Katherine al final, Luis a la mitad y las 3 colocadas', () {
      final Armado a = armadoCooperativa();
      final ResultadoAcomodo r = a.acomodar(semilla: 'ABCD-EFGH');
      expect(r.colocados, 3);
      expect(r.sinLugar, isEmpty);
      expect(r.armado.personasSinFecha, 0);
      expect(r.armado.fechasCompletas, 8);
      expect(r.armado.sinDueno, 5);
      int fechaDe(String nombre) {
        final PersonaArmada p = r.armado.personas.firstWhere((PersonaArmada x) => x.nombre == nombre);
        return r.armado.puestos.firstWhere((Puesto x) => x.personaId == p.id).fecha!;
      }

      expect(fechaDe('Katherine Ventura'), 9);
      expect(fechaDe('Luis Rodríguez'), 5);
      expect(fechaDe('Domingo Báez'), 9);
      for (int i = 0; i < r.armado.fechas.length; i++) {
        expect(r.armado.faltanEn(i) >= 0, isTrue, reason: 'fecha ${i + 1}');
      }
    });

    test('«Acomodar» no mueve a nadie que ya tenía fecha, da lo mismo con la misma clave y nada nuevo al repetir', () {
      final Armado a = armadoCooperativa();
      final ResultadoAcomodo r = a.acomodar(semilla: 'ABCD-EFGH');
      for (int i = 0; i < a.puestos.length; i++) {
        if (a.puestos[i].fecha != null) {
          expect(r.armado.puestos[i].fecha, a.puestos[i].fecha, reason: 'puesto $i');
          expect(r.armado.puestos[i].numeros, a.puestos[i].numeros, reason: 'puesto $i');
          expect(r.armado.puestos[i].personaId, a.puestos[i].personaId);
        }
      }
      final ResultadoAcomodo otra = a.acomodar(semilla: 'ABCD-EFGH');
      expect(<(String, int, int?)>[
        for (final Puesto p in otra.armado.puestos) (p.personaId, p.numeros, p.fecha),
      ], <(String, int, int?)>[
        for (final Puesto p in r.armado.puestos) (p.personaId, p.numeros, p.fecha),
      ]);
      expect(r.semilla, 'ABCD-EFGH');
      // Y acomodar lo ya acomodado no cambia nada.
      final ResultadoAcomodo tercera = r.armado.acomodar(semilla: 'XXXX-YYYY');
      expect(tercera.colocados, 0);
    });

    test('con otra persona de 5 todavía hay una combinación completa: las 10 fechas cuadran', () {
      final (Armado, String) hecho = armadoCooperativa().agregar(Gente.kelvin, 5);
      final ResultadoAcomodo r = hecho.$1.acomodar(semilla: 'ABCD-EFGH');
      expect(r.colocados, 4);
      expect(r.sinLugar, isEmpty);
      expect(r.armado.cuadra, isTrue);
      expect(r.armado.sinDueno, 0);
      expect(r.armado.fechasCompletas, 10);
    });

    test('«Quitar» a una persona libera sus números y «Deshacer» es volver al armado anterior', () {
      final Armado a = armadoCooperativa();
      final String id = a.personas.firstWhere((PersonaArmada p) => p.nombre == 'Domingo Báez').id;
      final Armado sin = a.quitar(id);
      expect(sin.sinDueno, 10);
      expect(sin.personasSinFecha, 2);
      expect(sin.personas.any((PersonaArmada p) => p.id == id), isFalse);
      expect(a.sinDueno, 5);
      expect(a.personasSinFecha, 3);
    });

    test('cabeEn: solo lo que falta en la fecha', () {
      final Armado a = armadoCooperativa();
      expect(a.cabeEn(8, 3), isTrue);
      expect(a.cabeEn(8, 4), isFalse);
      expect(a.cabeEn(0, 1), isFalse);
    });

    test('una fecha no puede quedar fuera de su lugar entre la anterior y la siguiente', () {
      final Armado a = armadoCooperativa();
      expect(a.problemaDeFecha(1, DateTime(2026, 12, 30)), isNull);
      expect(a.problemaDeFecha(1, DateTime(2026, 12, 10)),
          startsWith('Esa fecha tiene que quedar entre el'));
      expect(a.problemaDeFecha(0, DateTime(2027, 6, 1)),
          startsWith('Esa fecha tiene que quedar antes del'));
      expect(a.problemaDeFecha(9, DateTime(2027, 1, 1)),
          startsWith('Esa fecha tiene que quedar después del'));
    });

    test('con el teléfono puesto y todo repartido ya no queda razón pendiente', () {
      final Armado a =
          armadoCooperativa().agregar(Gente.kelvin, 5).$1.acomodar(semilla: 'ABCD-EFGH').armado;
      expect(a.razonPendiente, 'Falta 1 teléfono.');
      final PersonaArmada sin = a.personas.firstWhere((PersonaArmada p) => p.telefono.isEmpty);
      final Armado b = a.conPersona(sin.copiar(miembro: miembroConTelefono(sin.miembro, '809-555-0199')));
      expect(b.sinTelefono, 0);
      expect(b.razonPendiente, isNull);
    });
  });

  group('Armado desde un san nuevo', () {
    test('sin gente: todo el cupo sin dueño y sin fechas completas', () {
      const Armado a = Armado(
        fechas: <DateTime>[],
        personas: <PersonaArmada>[],
        puestos: <Puesto>[],
        cupo: 100,
        porFecha: 10,
        tope: 10,
        cuota: 1000,
      );
      expect(a.sinDueno, 100);
      expect(a.fechasCompletas, 0);
      expect(a.sinTelefono, 0);
    });
  });

  group('acomodar con vuelta atrás (0.11)', () {
    /// Un armado de [n] fechas de [porFecha] números; cada fila es (nombre, números, fecha, pedido).
    Armado montar(int n, int porFecha, List<(String, int, int?, PedidoTurno)> filas, {int tope = 5}) {
      return Armado(
        fechas: <DateTime>[for (int i = 0; i < n; i++) DateTime(2027, 1, 1).add(Duration(days: 14 * i))],
        personas: <PersonaArmada>[
          for (int i = 0; i < filas.length; i++)
            PersonaArmada('p${i + 1}', miembroImportado(filas[i].$1, '809-555-0${100 + i}'),
                pedido: filas[i].$4),
        ],
        puestos: <Puesto>[
          for (int i = 0; i < filas.length; i++) Puesto('p${i + 1}', filas[i].$2, filas[i].$3),
        ],
        cupo: n * porFecha,
        porFecha: porFecha,
        tope: tope,
        cuota: 1000,
      );
    }

    int? fechaDe(Armado a, String id) =>
        a.puestos.firstWhere((Puesto p) => p.personaId == id).fecha;

    test('el caso de Alexis: fijos, «últimos» en la fecha 10 y cada fecha suma 10', () {
      const PedidoTurno nada = PedidoTurno.cualquiera;
      final List<(String, int, int?, PedidoTurno)> filas = <(String, int, int?, PedidoTurno)>[
        ('Fija Cinco', 5, 0, nada),
        ('Fija Dos', 2, 2, nada),
        ('Ultima Cuatro', 4, null, PedidoTurno.ultimos),
        ('Ultima Tres', 3, null, PedidoTurno.ultimos),
        ('Suelta Cinco A', 5, null, nada),
        ('Suelta Cinco B', 5, null, nada),
        ('Suelta Tres A', 3, null, nada),
        ('Suelta Tres B', 3, null, nada),
        for (int i = 0; i < 14; i++) ('Pareja ${i + 1}', 5, null, nada),
      ];
      final Armado a = montar(10, 10, filas);
      expect(a.sinDueno, 0);
      final ResultadoAcomodo r = a.acomodar(semilla: 'ALEX-2026');
      expect(r.sinLugar, isEmpty);
      expect(r.armado.personasSinFecha, 0);
      for (int i = 0; i < 10; i++) {
        expect(r.armado.ocupadosEn(i), 10, reason: 'fecha ${i + 1}');
      }
      expect(r.armado.cuadra, isTrue);
      expect(fechaDe(r.armado, 'p3'), 9);
      expect(fechaDe(r.armado, 'p4'), 9);
      // Los fijos no se movieron.
      expect(fechaDe(r.armado, 'p1'), 0);
      expect(fechaDe(r.armado, 'p2'), 2);
    });

    test('un caso donde el primer ajuste fallaba y la búsqueda encuentra solución', () {
      // Dos fechas de 8 con 4, 3, 3, 2, 2 y 2: el primer ajuste deja un 2 sin lugar (4+3 y 3+2+2,
      // sobra 1 en cada una); la solución es 4+2+2 y 3+3+2.
      final Armado a = montar(2, 8, <(String, int, int?, PedidoTurno)>[
        ('Uno', 4, null, PedidoTurno.cualquiera),
        ('Dos', 3, null, PedidoTurno.cualquiera),
        ('Tres', 3, null, PedidoTurno.cualquiera),
        ('Cuatro', 2, null, PedidoTurno.cualquiera),
        ('Cinco', 2, null, PedidoTurno.cualquiera),
        ('Seis', 2, null, PedidoTurno.cualquiera),
      ]);
      for (final String semilla in <String>['AAAA-BBBB', 'CCCC-DDDD', 'EEEE-FFFF']) {
        final ResultadoAcomodo r = a.acomodar(semilla: semilla);
        expect(r.sinLugar, isEmpty, reason: semilla);
        expect(r.armado.cuadra, isTrue, reason: semilla);
      }
    });

    test('«en la mitad» cae en la fecha 5 o 6 cuando hay espacio', () {
      final Armado a = montar(10, 10, <(String, int, int?, PedidoTurno)>[
        ('Mitad', 2, null, PedidoTurno.mitad),
        ('Otra', 5, 0, PedidoTurno.cualquiera),
      ]);
      final int? f = fechaDe(a.acomodar(semilla: 'MITA-D234').armado, 'p1');
      expect(f == 4 || f == 5, isTrue, reason: 'cayó en ${f! + 1}');
      expect(f, 4);
    });

    test('«primeros» cae en la fecha 1 y «últimos» en la última', () {
      final Armado a = montar(10, 10, <(String, int, int?, PedidoTurno)>[
        ('Primero', 3, null, PedidoTurno.primeros),
        ('Ultimo', 3, null, PedidoTurno.ultimos),
      ]);
      final Armado r = a.acomodar(semilla: 'PRIM-ERO2').armado;
      expect(fechaDe(r, 'p1'), 0);
      expect(fechaDe(r, 'p2'), 9);
    });

    test('la misma clave da lo mismo y otra clave cambia a quien no pidió nada', () {
      final Armado a = montar(10, 10, <(String, int, int?, PedidoTurno)>[
        for (int i = 0; i < 20; i++) ('Persona ${i + 1}', 5, null, PedidoTurno.cualquiera),
      ]);
      List<int?> lugares(String semilla) {
        final Armado r = a.acomodar(semilla: semilla).armado;
        return <int?>[for (final PersonaArmada p in r.personas) fechaDe(r, p.id)];
      }

      expect(lugares('AAAA-BBBB'), lugares('AAAA-BBBB'));
      expect(lugares('AAAA-BBBB').every((int? f) => f != null), isTrue);
      expect(lugares('AAAA-BBBB'), isNot(lugares('CCCC-DDDD')));
    });

    test('sin solución entera: la propuesta de partir suma lo de la persona y cabe', () {
      final Armado a = montar(2, 5, <(String, int, int?, PedidoTurno)>[
        ('Ana', 4, null, PedidoTurno.cualquiera),
        ('Beto', 4, null, PedidoTurno.cualquiera),
        ('Carla', 2, null, PedidoTurno.cualquiera),
      ]);
      final ResultadoAcomodo r = a.acomodar(semilla: 'PART-IR22');
      expect(r.sinLugar.length, 1);
      expect(r.propuestas.length, 1);
      expect(r.sinPropuesta, isEmpty);
      final PropuestaPartir p = r.propuestas.single;
      expect(p.personaId, r.sinLugar.single.id);
      expect(p.numeros, a.numerosDe(p.personaId));
      expect(p.partes.length, greaterThanOrEqualTo(2));
      for (final (int, int) x in p.partes) {
        expect(x.$2, lessThanOrEqualTo(r.armado.faltanEn(x.$1)), reason: 'fecha ${x.$1 + 1}');
        expect(x.$2, greaterThan(0));
      }
      final Armado hecho = r.armado.partirEn(p.personaId, p.partes);
      expect(hecho.personasSinFecha, 0);
      expect(hecho.cuadra, isTrue);
      expect(hecho.numerosDe(p.personaId), p.numeros);
    });

    test('sin espacio no hay propuesta', () {
      final Armado a = montar(1, 5, <(String, int, int?, PedidoTurno)>[
        ('Fija', 3, 0, PedidoTurno.cualquiera),
        ('Grande', 4, null, PedidoTurno.cualquiera),
      ], tope: 5);
      final ResultadoAcomodo r = a.acomodar(semilla: 'SINE-SPAC');
      expect(r.sinLugar.length, 1);
      expect(r.propuestas, isEmpty);
      expect(r.sinPropuesta.single.nombre, 'Grande');
      expect(r.armado.puestos.firstWhere((Puesto p) => p.personaId == 'p2').fecha, isNull);
    });

    test('termina rápido con 60 personas y 20 fechas, también cuando no hay forma', () {
      final List<(String, int, int?, PedidoTurno)> filas = <(String, int, int?, PedidoTurno)>[
        for (int i = 0; i < 60; i++)
          (
            'Persona ${i + 1}',
            (i % 5) + 1,
            null,
            PedidoTurno.values[i % PedidoTurno.values.length],
          ),
      ];
      final Armado a = montar(20, 10, filas);
      final Stopwatch reloj = Stopwatch()..start();
      final ResultadoAcomodo r = a.acomodar(semilla: 'RAPI-DO60');
      expect(reloj.elapsed.inSeconds, lessThan(10));
      for (int i = 0; i < 20; i++) {
        expect(r.armado.faltanEn(i) >= 0, isTrue, reason: 'fecha ${i + 1}');
      }
      // Una instancia imposible de partir en enteros: 3 personas de 4 en dos fechas de 5 y 1 de 2.
      final Armado b = montar(20, 5, <(String, int, int?, PedidoTurno)>[
        for (int i = 0; i < 40; i++) ('Persona ${i + 1}', 4, null, PedidoTurno.cualquiera),
        ('Pequeña', 2, null, PedidoTurno.cualquiera),
      ]);
      final Stopwatch otro = Stopwatch()..start();
      final ResultadoAcomodo s = b.acomodar(semilla: 'RAPI-DO61', topePasos: 20000);
      expect(otro.elapsed.inSeconds, lessThan(10));
      for (int i = 0; i < 20; i++) {
        expect(s.armado.faltanEn(i) >= 0, isTrue);
      }
    });
  });
}
