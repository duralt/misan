import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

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
      expect(a.fechasCompletas, 8);
      expect(a.personasSinFecha, 2);
      expect(a.cuadra, isFalse);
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
      expect(b.razonPendiente, 'Hay 3 personas sin fecha.');
    });

    test('solo una persona del demo está sin teléfono', () {
      final Armado a = armadoCooperativa();
      expect(a.sinTelefono, 1);
      expect(a.personas.where((PersonaArmada p) => p.telefono.isEmpty).single.nombre, 'Domingo Báez');
    });

    test('«Acomodar» respeta lo que pidió cada quien y deja a quien no cabe sin fecha', () {
      final Armado a = armadoCooperativa();
      final ResultadoAcomodo r = a.acomodar();
      expect(r.colocados, 2);
      expect(r.sinLugar, isEmpty);
      expect(r.armado.personasSinFecha, 0);
      expect(r.armado.fechasCompletas, 8);
      expect(r.armado.sinDueno, 5);
      // Katherine pidió de los últimos: va a la última fecha.
      final PersonaArmada k = r.armado.personas.firstWhere((PersonaArmada p) => p.nombre == 'Katherine Ventura');
      expect(r.armado.puestos.firstWhere((Puesto p) => p.personaId == k.id).fecha, 9);
      // Nadie se pasa de lo que cabe en una fecha.
      for (int i = 0; i < r.armado.fechas.length; i++) {
        expect(r.armado.faltanEn(i) >= 0, isTrue, reason: 'fecha ${i + 1}');
      }
    });

    test('«Acomodar» no mueve a nadie que ya tenía fecha y da lo mismo dos veces', () {
      final Armado a = armadoCooperativa();
      final ResultadoAcomodo r = a.acomodar();
      for (int i = 0; i < a.puestos.length; i++) {
        if (a.puestos[i].fecha != null) {
          expect(r.armado.puestos[i].fecha, a.puestos[i].fecha, reason: 'puesto $i');
          expect(r.armado.puestos[i].numeros, a.puestos[i].numeros, reason: 'puesto $i');
          expect(r.armado.puestos[i].personaId, a.puestos[i].personaId);
        }
      }
      final ResultadoAcomodo otra = a.acomodar();
      expect(<(String, int, int?)>[
        for (final Puesto p in otra.armado.puestos) (p.personaId, p.numeros, p.fecha),
      ], <(String, int, int?)>[
        for (final Puesto p in r.armado.puestos) (p.personaId, p.numeros, p.fecha),
      ]);
      // Y acomodar lo ya acomodado no cambia nada.
      final ResultadoAcomodo tercera = r.armado.acomodar();
      expect(tercera.colocados, 0);
    });

    test('quien lleva más de lo que cabe queda sin lugar y se puede partir en dos fechas', () {
      final Armado base = armadoCooperativa();
      final (Armado, String) hecho = base.agregar(Gente.kelvin, 5);
      final ResultadoAcomodo r = hecho.$1.acomodar();
      expect(r.colocados, 2);
      expect(r.sinLugar.length, 1);
      final int i = r.armado.puestos.indexWhere((Puesto p) => p.personaId == hecho.$2);
      expect(r.armado.puestos[i].fecha, isNull);
      // Pasan 3 a la fecha 9 y quedan 2 sin fecha; luego esos 2 caben en la 10.
      final Armado partida = r.armado.partir(i, 3, 8);
      expect(partida.faltanEn(8), 0);
      expect(partida.numerosDe(hecho.$2), 5);
      final int resto = partida.puestos.indexWhere((Puesto p) => p.personaId == hecho.$2 && p.fecha == null);
      final Armado fin = partida.cambiarPuesto(resto, numeros: 2, fecha: 9);
      expect(fin.cuadra, isTrue);
      expect(fin.sinDueno, 0);
      expect(fin.fechasCompletas, 10);
    });

    test('«Quitar» a una persona libera sus números y «Deshacer» es volver al armado anterior', () {
      final Armado a = armadoCooperativa();
      final String id = a.personas.firstWhere((PersonaArmada p) => p.nombre == 'Domingo Báez').id;
      final Armado sin = a.quitar(id);
      expect(sin.sinDueno, 10);
      expect(sin.personasSinFecha, 1);
      expect(sin.personas.any((PersonaArmada p) => p.id == id), isFalse);
      expect(a.sinDueno, 5);
      expect(a.personasSinFecha, 2);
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
      final Armado a = armadoCooperativa().agregar(Gente.kelvin, 5).$1.acomodar().armado;
      expect(a.razonPendiente, isNotNull);
      final PersonaArmada sin = a.personas.firstWhere((PersonaArmada p) => p.telefono.isEmpty);
      final Armado b = a.conPersona(sin.copiar(miembro: miembroConTelefono(sin.miembro, '809-555-0199')));
      expect(b.sinTelefono, 0);
      expect(b.razonPendiente, 'Hay 1 persona sin fecha.');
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
}
