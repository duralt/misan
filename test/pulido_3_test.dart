import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

/// 0.32.2 (G1): la tarjeta de la invitación y el mensaje dicen lo mismo: el día y la primera fecha salen de la
/// misma cuenta del calendario.
void main() {
  test('semanal de los lunes: aunque la primera fecha caiga en jueves, la tarjeta dice lunes y el lunes 4 ene', () {
    const Calendario c = Calendario(Frecuencia.semanal, <int>[1]);
    final DateTime jueves = DateTime(2026, 12, 31);
    expect(primeraFechaDelCalendario(c, jueves), DateTime(2027, 1, 4));
    expect(frasePagoDelCalendario(c, jueves), 'Se paga cada lunes · la primera cuota es el lunes 4 ene 2027');
    // El mensaje (Armar) usa la misma fecha y dice «los lunes».
    expect(frecuenciaTextoDeFechas(c, <DateTime>[primeraFechaDelCalendario(c, jueves)]), contains('lunes'));
  });

  test('quincenal y mensual', () {
    expect(frasePagoDelCalendario(const Calendario(Frecuencia.quincenal, <int>[15, 30]), DateTime(2027, 1, 10)),
        'Se paga cada quincena, el 15 y el 30 · la primera cuota es el ${fechaCorta(DateTime(2027, 1, 15))} 2027');
    expect(frasePagoDelCalendario(const Calendario(Frecuencia.mensual, <int>[30]), DateTime(2027, 1, 10)),
        'Se paga cada mes, el día 30 · la primera cuota es el ${fechaCorta(DateTime(2027, 1, 30))} 2027');
  });
}
