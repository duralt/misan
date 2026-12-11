import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/real/salida_real.dart' show textoPedirSalirVarios;
import 'package:misan/widgets/ronda.dart' show textoTusTurnos;
import 'package:misan/pantallas/armar.dart' show textoNoPidieronTurno, textoNumerosDePuesto, textoTopeConSorteo;

/// 0.33.1: textos de la crítica de diseño 3 que se prueban sin pantalla.
void main() {
  test('H15: «Sin turno todavía» no manda a un botón que no existe', () {
    expect(textoNoPidieronTurno(sorteoEnLaApp: true),
        'No pidieron turno. Sus fechas salen en el sorteo, cuando todos acepten.');
    expect(textoNoPidieronTurno(sorteoEnLaApp: false), 'No pidieron turno. Toca «Acomodar» y MiSan los reparte.');
  });

  test('H13: con sorteo el aviso dice por qué no se pasa del tope', () {
    expect(textoTopeConSorteo(2, 1), 'Con sorteo, nadie puede llevar más de 2 números, porque los cobraría el mismo día.');
  });

  test('H4: «Tus turnos» con las posiciones y las fechas', () {
    final List<DateTime> f = <DateTime>[for (int m = 12; m <= 12 + 6; m++) DateTime(2026 + (m - 1) ~/ 12, (m - 1) % 12 + 1, 17)];
    expect(textoTusTurnos(<int>[2, 4], f), 'Tus turnos: 2 y 4 (17 ene y 17 mar).');
    expect(textoTusTurnos(<int>[2], f), isNull);
  });

  test('H5: en cada fecha se ve que son «1 de sus 2 números»', () {
    expect(textoNumerosDePuesto(1, 2, 1), '1 de sus 2 números');
    expect(textoNumerosDePuesto(1, 1, 1), '1 número');
  });

  test('H14: pedir salir con 2 turnos dice qué se deja y quién decide', () {
    expect(
        textoPedirSalirVarios(san: 'San R3', numeros: '2 números', fechas: 'el 17 ene y el 17 mar', organiza: 'Rosa E.'),
        'Dejarías tus 2 números (cobras el 17 ene y el 17 mar). Rosa E. decide y te dice si te toca devolver o recibir dinero.');
  });
}
