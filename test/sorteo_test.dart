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
        <String>[for (final Cobro c in f) '${c.miembro.nombre}:${c.numeros}'],
    ];
    expect(r, <List<String>>[
    <String>['Lisbeth Ortiz:5', 'Franklin Tavárez:5'],
    <String>['Junior Matos:6', 'Ana Lucía Féliz:4'],
    <String>['Eddy Núñez:4', 'Wilkin Sosa:4', 'Anderson Vólquez:2'],
    <String>['Marisol Cabrera:3', 'Johan Tejeda:3', 'Domingo Báez:3', 'Wanda Encarnación:1'],
    <String>['Massiel Ureña:5', 'Yudelka Batista:5'],
    <String>['Rafael Rodríguez:5', 'Mildred Peña:5'],
    <String>['Yaneris Polanco:2', 'Ramón Peña:2', 'Esmeralda Cruz:2', 'Luis Rodríguez:2', 'Kelvin Mejía:1', 'Altagracia Rodríguez:1'],
    <String>['Nena Rodríguez:6', 'Yokasta Rodríguez:4'],
    <String>['Carolina Mejía:4', 'Katherine Ventura:3', 'Darío Santana:3'],
    <String>['Rosaura Guzmán:6', 'Pedro Almonte:4'],
    ]);
  });

  test('rifarEntrega: San del barrio, entrega por entrega, resultado literal', () {
    // La misma cadena de claves de la app: BARRIO-AAAA-MM-DD-cuántos quedaban.
    final List<Boleto> todos = boletosDe(barrio);
    final List<Boleto> resta = List<Boleto>.of(todos);
    final List<String> salieron = <String>[];
    for (final String f in <String>['2026-11-14', '2026-11-21', '2026-11-28', '2026-12-05']) {
      final String clave = 'BARRIO-$f-${resta.length}';
      final List<Boleto> r = rifarEntrega(bolsa: resta, cuantos: 1, clave: clave);
      salieron.add(r.single.miembro.nombre);
      resta.remove(r.single);
    }
    expect(salieron, <String>['Ana Lucía Féliz', 'Pedro Almonte', 'Yokasta Rodríguez', 'Junior Matos']);
    // Con 5 boletos y dos que salen, con la clave de la próxima entrega.
    final List<Boleto> cinco = todos.take(5).toList();
    expect(
      rifarEntrega(bolsa: cinco, cuantos: 2, clave: 'BARRIO-2026-12-05-5')
          .map((Boleto b) => b.miembro.nombre)
          .toList(),
      <String>['Ana Lucía Féliz', 'Ramón Peña'],
    );
  });
}
