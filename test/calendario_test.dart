import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

void main() {
  test('12 y 27 desde el 3 dic 2026', () {
    final List<DateTime> f = fechasDePago(
      const Calendario(Frecuencia.quincenal, <int>[12, 27]),
      DateTime(2026, 12, 3),
      4,
    );
    expect(f, <DateTime>[
      DateTime(2026, 12, 12),
      DateTime(2026, 12, 27),
      DateTime(2027, 1, 12),
      DateTime(2027, 1, 27),
    ]);
  });

  test('15 y 30 desde el 1 feb 2027: febrero paga el 28', () {
    final List<DateTime> f = fechasDePago(
      const Calendario(Frecuencia.quincenal, <int>[15, 30]),
      DateTime(2027, 2, 1),
      4,
    );
    expect(f, <DateTime>[
      DateTime(2027, 2, 15),
      DateTime(2027, 2, 28),
      DateTime(2027, 3, 15),
      DateTime(2027, 3, 30),
    ]);
  });

  test('Mensual el día 31 desde el 1 abr 2027 paga el 30 abr', () {
    final List<DateTime> f = fechasDePago(
      const Calendario(Frecuencia.mensual, <int>[31]),
      DateTime(2027, 4, 1),
      1,
    );
    expect(f, <DateTime>[DateTime(2027, 4, 30)]);
  });

  test('Semanal: los sábados desde el jueves 3 dic 2026', () {
    final List<DateTime> f = fechasDePago(
      const Calendario(Frecuencia.semanal, <int>[6]),
      DateTime(2026, 12, 3),
      3,
    );
    expect(f, <DateTime>[DateTime(2026, 12, 5), DateTime(2026, 12, 12), DateTime(2026, 12, 19)]);
  });

  test('San de las primas: el número 4 recibe el sábado 27 feb 2027', () {
    expect(fechaCorta(sanPrimas.fechas[3]), 'sábado 27 feb');
    expect(sanPrimas.entrega, 12000);
  });

  test('Duración del san', () {
    expect(duracionDe(Frecuencia.quincenal, 10), '5 meses');
    expect(duracionDe(Frecuencia.quincenal, 7), '3 meses y medio');
    expect(duracionDe(Frecuencia.semanal, 8), '8 semanas');
  });

  test('fechaCorta pone el día de la semana', () {
    expect(fechaCorta(DateTime(2026, 12, 3)), 'jueves 3 dic');
    expect(fechaCorta(DateTime(2026, 12, 5)), 'sábado 5 dic');
    expect(fechaCorta(DateTime(2026, 12, 15)), 'martes 15 dic');
  });

  const Calendario conExtras = Calendario(
    Frecuencia.quincenal,
    <int>[12, 27],
    extras: <PagoExtra>[
      PagoExtra(mes: 12, dia: 5, nombre: 'Regalía'),
      PagoExtra(mes: 12, dia: 18, nombre: 'Bono'),
    ],
  );

  test('Pagos extra de diciembre se mezclan en orden', () {
    expect(fechasDePago(conExtras, DateTime(2026, 12, 1), 6), <DateTime>[
      DateTime(2026, 12, 5),
      DateTime(2026, 12, 12),
      DateTime(2026, 12, 18),
      DateTime(2026, 12, 27),
      DateTime(2027, 1, 12),
      DateTime(2027, 1, 27),
    ]);
  });

  test('Un extra el día 27 con pagos 12 y 27 es un error de validación', () {
    const Calendario malo = Calendario(
      Frecuencia.quincenal,
      <int>[12, 27],
      extras: <PagoExtra>[PagoExtra(mes: 12, dia: 27)],
    );
    expect(validarCalendario(malo), 'Ese día ya es de pago');
    expect(validarCalendario(conExtras), isNull);
  });

  test('Con 8 participantes desde el 1 dic 2026 el último turno es el 27 feb 2027', () {
    final List<DateTime> f = fechasDePago(conExtras, DateTime(2026, 12, 1), 8);
    expect(f.length, 8);
    expect(f.last, DateTime(2027, 2, 27));
    expect(f[2], DateTime(2026, 12, 18));
  });

  test('Etiqueta «extra · Regalía» y línea de la tarjeta de invitación', () {
    expect(etiquetaExtra(conExtras, DateTime(2026, 12, 5)), 'extra · Regalía');
    expect(etiquetaExtra(conExtras, DateTime(2026, 12, 12)), isNull);
    final SanNuevo san = SanNuevo(
      nombre: 'San de las primas',
      cuota: 1500,
      participantes: 8,
      calendario: conExtras,
      primerPago: DateTime(2026, 12, 5),
      organiza: Gente.ana,
    );
    expect(san.lineasExtras, <String>['En diciembre hay 2 pagos extra: 5 (Regalía) y 18 (Bono)']);
    expect(san.compromiso,
        'Al entrar te comprometes a pagar 8 cuotas de RD\$1,500 entre el 5 dic y el 27 feb.');
  });
}
