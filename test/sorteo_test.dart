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
}
