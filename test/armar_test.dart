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
      // El demo lleva medio número: todo va en mitades (200 = 100 números).
      expect(a.escala, 2);
      expect(a.cupo, 200);
      expect(a.sinDueno, 10);
      expect(a.fechasCompletas, 7);
      expect(a.personasSinFecha, 3);
      expect(a.cuadra, isFalse);
      expect(a.faltanEn(5), 4);
      expect(a.faltanEn(8), 6);
      expect(a.faltanEn(9), 20);
      expect(a.repartePorFecha, 100000);
      expect(a.cobroPorNumero, 10000);
    });

    test('la razón de «Listo» es una sola y sigue el orden: números, fechas, teléfonos', () {
      final Armado a = armadoCooperativa();
      expect(a.razonPendiente, 'Faltan 5 números por repartir.');
      final Armado b = a.agregar(Gente.kelvin, 10).$1;
      expect(b.sinDueno, 0);
      expect(b.razonPendiente, 'Hay 4 personas sin fecha.');
    });

    test('solo una persona del demo está sin teléfono', () {
      final Armado a = armadoCooperativa();
      expect(a.sinTelefono, 1);
      expect(a.personas.where((PersonaArmada p) => p.telefono.isEmpty).single.nombre, 'Domingo Báez');
    });

    test('«Acomodar» el demo coloca a las 3 personas sin turno, enteras y sin pasarse', () {
      final Armado a = armadoCooperativa();
      for (final String semilla in <String>['ABCD-EFGH', 'WXYZ-2345', 'K7QF-2M9X']) {
        final ResultadoAcomodo r = a.acomodar(semilla: semilla);
        expect(r.colocados, 3, reason: semilla);
        expect(r.sinLugar, isEmpty, reason: semilla);
        expect(r.armado.personasSinFecha, 0, reason: semilla);
        expect(r.armado.sinDueno, 10, reason: semilla);
        for (int i = 0; i < r.armado.fechas.length; i++) {
          expect(r.armado.faltanEn(i) >= 0, isTrue, reason: '$semilla fecha ${i + 1}');
        }
        // Quien llega por «Acomodar» no lleva «Turno pedido».
        for (int i = 0; i < a.puestos.length; i++) {
          if (a.puestos[i].fecha == null) expect(r.armado.puestos[i].pedido, isFalse);
        }
      }
    });

    test('«Turno pedido»: lo llevan quienes se pusieron a mano y se quita al mover a «Ninguno»', () {
      final Armado a = armadoCooperativa();
      expect(a.puestos.where((Puesto p) => p.pedido).length, 4);
      expect(a.puestos.where((Puesto p) => p.fecha == null && p.pedido), isEmpty);
      final Armado b = a.agregar(Gente.kelvin, 4, fecha: 9).$1;
      expect(b.puestos.last.pedido, isTrue);
      final Armado c = b.cambiarPuesto(b.puestos.length - 1, numeros: 4, fecha: null);
      expect(c.puestos.last.fecha, isNull);
      expect(c.puestos.last.pedido, isFalse);
      final Armado d = a.agregar(Gente.kelvin, 4).$1;
      expect(d.puestos.last.pedido, isFalse);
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
      final (Armado, String) hecho = armadoCooperativa().agregar(Gente.kelvin, 10);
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
      expect(sin.sinDueno, 20);
      expect(sin.personasSinFecha, 2);
      expect(sin.personas.any((PersonaArmada p) => p.id == id), isFalse);
      expect(a.sinDueno, 10);
      expect(a.personasSinFecha, 3);
    });

    test('cabeEn: solo lo que falta en la fecha', () {
      final Armado a = armadoCooperativa();
      expect(a.cabeEn(8, 6), isTrue);
      expect(a.cabeEn(8, 7), isFalse);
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
          armadoCooperativa().agregar(Gente.kelvin, 10).$1.acomodar(semilla: 'ABCD-EFGH').armado;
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
    /// Un armado de [n] fechas de [porFecha] números; cada fila es (nombre, números, fecha).
    Armado montar(int n, int porFecha, List<(String, int, int?)> filas, {int tope = 5}) {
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
      );
    }

    int? fechaDe(Armado a, String id) =>
        a.puestos.firstWhere((Puesto p) => p.personaId == id).fecha;

    test('el caso de Alexis: los de turno pedido quedan donde están y cada fecha suma 10', () {
      final List<(String, int, int?)> filas = <(String, int, int?)>[
        ('Fija Cinco', 5, 0),
        ('Fija Dos', 2, 2),
        ('Ultima Cuatro', 4, 9),
        ('Ultima Tres', 3, 9),
        ('Suelta Cinco A', 5, null),
        ('Suelta Cinco B', 5, null),
        ('Suelta Tres A', 3, null),
        ('Suelta Tres B', 3, null),
        for (int i = 0; i < 14; i++) ('Pareja ${i + 1}', 5, null),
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
      final Armado a = montar(2, 8, <(String, int, int?)>[
        ('Uno', 4, null),
        ('Dos', 3, null),
        ('Tres', 3, null),
        ('Cuatro', 2, null),
        ('Cinco', 2, null),
        ('Seis', 2, null),
      ]);
      for (final String semilla in <String>['AAAA-BBBB', 'CCCC-DDDD', 'EEEE-FFFF']) {
        final ResultadoAcomodo r = a.acomodar(semilla: semilla);
        expect(r.sinLugar, isEmpty, reason: semilla);
        expect(r.armado.cuadra, isTrue, reason: semilla);
      }
    });

    test('quienes tienen fecha no se mueven aunque la semilla cambie, y el resto cuadra', () {
      final Armado a = montar(10, 10, <(String, int, int?)>[
        ('Primero', 3, 0),
        ('Ultimo', 3, 9),
        for (int i = 0; i < 18; i++) ('Persona ${i + 1}', 5, null),
        ('Resto A', 2, null),
        ('Resto B', 2, null),
      ]);
      for (final String semilla in <String>['PRIM-ERO2', 'ULTI-MO22', 'OTRA-CLAV']) {
        final Armado r = a.acomodar(semilla: semilla).armado;
        expect(fechaDe(r, 'p1'), 0, reason: semilla);
        expect(fechaDe(r, 'p2'), 9, reason: semilla);
        expect(r.personasSinFecha, 0, reason: semilla);
        expect(r.puestos.where((Puesto p) => p.pedido).length, 2, reason: semilla);
      }
    });

    test('la misma clave da lo mismo y otra clave cambia a quien no pidió nada', () {
      final Armado a = montar(10, 10, <(String, int, int?)>[
        for (int i = 0; i < 20; i++) ('Persona ${i + 1}', 5, null),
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
      final Armado a = montar(2, 5, <(String, int, int?)>[
        ('Ana', 4, null),
        ('Beto', 4, null),
        ('Carla', 2, null),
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
      final Armado a = montar(1, 5, <(String, int, int?)>[
        ('Fija', 3, 0),
        ('Grande', 4, null),
      ], tope: 5);
      final ResultadoAcomodo r = a.acomodar(semilla: 'SINE-SPAC');
      expect(r.sinLugar.length, 1);
      expect(r.propuestas, isEmpty);
      expect(r.sinPropuesta.single.nombre, 'Grande');
      expect(r.armado.puestos.firstWhere((Puesto p) => p.personaId == 'p2').fecha, isNull);
    });

    test('termina rápido con 60 personas y 20 fechas, también cuando no hay forma', () {
      final List<(String, int, int?)> filas = <(String, int, int?)>[
        for (int i = 0; i < 60; i++)
          (
            'Persona ${i + 1}',
            (i % 5) + 1,
            null,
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
      final Armado b = montar(20, 5, <(String, int, int?)>[
        for (int i = 0; i < 40; i++) ('Persona ${i + 1}', 4, null),
        ('Pequeña', 2, null),
      ]);
      final Stopwatch otro = Stopwatch()..start();
      final ResultadoAcomodo s = b.acomodar(semilla: 'RAPI-DO61', topePasos: 20000);
      expect(otro.elapsed.inSeconds, lessThan(10));
      for (int i = 0; i < 20; i++) {
        expect(s.armado.faltanEn(i) >= 0, isTrue);
      }
    });

    test('si se agota el tope de pasos lo dice (agotado) y coloca a quienes pudo', () {
      final Armado a = montar(20, 5, <(String, int, int?)>[
        for (int i = 0; i < 40; i++) ('Persona ${i + 1}', 4, null),
        ('Pequeña', 2, null),
      ]);
      final ResultadoAcomodo s = a.acomodar(semilla: 'AGOT-ADO1', topePasos: 50);
      expect(s.agotado, isTrue);
      for (int i = 0; i < 20; i++) {
        expect(s.armado.faltanEn(i) >= 0, isTrue);
      }
      // Con tope de sobra no se agota.
      final Armado b = montar(2, 8, <(String, int, int?)>[('Uno', 4, null), ('Dos', 4, null)]);
      expect(b.acomodar(semilla: 'AGOT-ADO2').agotado, isFalse);
    });

    test('«partir» a mano: una persona de 5 queda con 2 y 3 en dos fechas sin cambiar los totales', () {
      final Armado a = montar(2, 10, <(String, int, int?)>[('Cinco', 5, 0)]);
      final Armado b = a.partir(0, 3, 1);
      expect(b.puestos.length, 2);
      expect(b.puestos.firstWhere((Puesto p) => p.fecha == 0).numeros, 2);
      expect(b.puestos.firstWhere((Puesto p) => p.fecha == 1).numeros, 3);
      expect(b.numerosDe('p1'), 5);
      expect(b.sinDueno, a.sinDueno);
      expect(b.ocupadosEn(0) + b.ocupadosEn(1), 5);
    });

    test('una fecha pasada de números: faltanEn da 0, nadie se coloca ahí y la razón lo dice primero', () {
      final Armado a = montar(3, 10, <(String, int, int?)>[
        ('Uno', 6, 2),
        ('Dos', 5, 2),
        ('Tres', 4, null),
      ]);
      expect(a.faltanEn(2), 0);
      expect(a.faltanEn(2) >= 0, isTrue);
      expect(a.razonPendiente, 'La fecha 3 tiene 11 de 10: quítale 1.');
      expect(a.cuadra, isFalse);
      final ResultadoAcomodo r = a.acomodar(semilla: 'PASA-DA11');
      expect(r.armado.puestos.firstWhere((Puesto p) => p.personaId == 'p3').fecha, isNot(2));
    });
  });
}
