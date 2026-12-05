import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

/// Estas pruebas corren en la VM y en Chrome (flutter test --platform chrome):
/// el sorteo tiene que dar lo mismo en Android y en la web.
void main() {
  test('FNV-1a de 32 bits: vectores conocidos', () {
    expect(semillaDeClave(''), 0x811C9DC5);
    expect(semillaDeClave('a'), 0xE40C292C);
    expect(semillaDeClave('foobar'), 0xBF9CF968);
  });

  test('La semilla de una clave de sorteo es fija', () {
    expect(semillaDeClave('7K3Q-92XD'), 0x76F3B699);
  });

  test('El orden del sorteo es fijo para una clave y diez nombres', () {
    const List<String> nombres = <String>[
      'Ana Lucía Féliz',
      'Ramón Peña',
      'Massiel Ureña',
      'Pedro Almonte',
      'Wanda Encarnación',
      'Junior Matos',
      'Yokasta Rodríguez',
      'Yudelka Batista',
      'Franklin Tavárez',
      'Darío Santana',
    ];
    expect(ordenPorSorteo(nombres, '7K3Q-92XD'), <String>[
      'Ramón Peña',
      'Massiel Ureña',
      'Junior Matos',
      'Yokasta Rodríguez',
      'Darío Santana',
      'Ana Lucía Féliz',
      'Franklin Tavárez',
      'Pedro Almonte',
      'Wanda Encarnación',
      'Yudelka Batista',
    ]);
    expect(ordenPorSorteo(nombres, 'ABCD-2345'), <String>[
      'Wanda Encarnación',
      'Yokasta Rodríguez',
      'Ramón Peña',
      'Darío Santana',
      'Ana Lucía Féliz',
      'Yudelka Batista',
      'Massiel Ureña',
      'Junior Matos',
      'Pedro Almonte',
      'Franklin Tavárez',
    ]);
  });

  test('No importa en qué orden lleguen los nombres', () {
    final List<String> a = <String>['Luis', 'Ana', 'Pedro', 'Rosa'];
    final List<String> b = <String>['Rosa', 'Pedro', 'Luis', 'Ana'];
    expect(ordenPorSorteo(a, 'K7M2-QX9P'), ordenPorSorteo(b, 'K7M2-QX9P'));
  });

  test('El reparto de cobros CONTA-2026 es el mismo en la VM y en Chrome', () {
    final List<List<String>> r = <List<String>>[
      for (final List<Cobro> f in contabilidad.cobros)
        (<String>[for (final Cobro c in f) '${c.miembro.nombre}:${c.numeros}']..sort()),
    ];
    expect(r, <List<String>>[
      <String>['Anderson Vólquez:2', 'Darío Santana:3', 'Esmeralda Cruz:2', 'Luis Rodríguez:2', 'Wanda Encarnación:1'],
      <String>['Ana Lucía Féliz:4', 'Junior Matos:6'],
      <String>['Altagracia Rodríguez:1', 'Katherine Ventura:3', 'Kelvin Mejía:1', 'Marisol Cabrera:3', 'Ramón Peña:2'],
      <String>['Domingo Báez:3', 'Johan Tejeda:3', 'Wilkin Sosa:4'],
      <String>['Eddy Núñez:4', 'Pedro Almonte:4', 'Yaneris Polanco:2'],
      <String>['Franklin Tavárez:5', 'Massiel Ureña:5'],
      <String>['Carolina Mejía:4', 'Nena Rodríguez:6'],
      <String>['Rosaura Guzmán:6', 'Yokasta Rodríguez:4'],
      <String>['Lisbeth Ortiz:5', 'Rafael Rodríguez:5'],
      <String>['Mildred Peña:5', 'Yudelka Batista:5'],
    ]);
  });

  test('rifarEntrega: San del barrio, la rifa exacta del 5 dic con clave y sufijo fijos', () {
    // La cadena de la maqueta: 14 nov (clave con sufijo H4TZ), 21 nov con papelito (Pedro A.,
    // escrito, no calculado), 28 nov (R7WE) y 5 dic (Q7KM).
    final List<Boleto> resta = boletosDe(barrio);
    List<Boleto> rifa(String clave) => rifarEntrega(bolsa: resta, cuantos: 1, clave: clave);
    final Boleto d14 = rifa('BARRIO-2026-11-14-8-H4TZ').single;
    expect(d14.miembro.nombre, 'Wanda Encarnación');
    resta.remove(d14);
    resta.remove(const Boleto(Gente.pedro, 1));
    expect(resta.length, 6);
    final Boleto d28 = rifa('BARRIO-2026-11-28-6-R7WE').single;
    expect(d28.miembro.nombre, 'Yokasta Rodríguez');
    resta.remove(d28);
    expect(resta.length, 5);
    expect(rifa('BARRIO-2026-12-05-5-Q7KM').single.miembro.nombre, 'Ramón Peña');
    expect(barrio.claveDeRifa(DateTime(2026, 12, 5), resta.length, 'Q7KM'), 'BARRIO-2026-12-05-5-Q7KM');
    // Con 5 boletos y dos que salen.
    final List<Boleto> cinco = boletosDe(barrio).take(5).toList();
    expect(
      rifarEntrega(bolsa: cinco, cuantos: 2, clave: 'BARRIO-2026-12-05-5-Q7KM')
          .map((Boleto b) => b.miembro.nombre)
          .toList(),
      <String>['Ramón Peña', 'Yokasta Rodríguez'],
    );
  });
}
