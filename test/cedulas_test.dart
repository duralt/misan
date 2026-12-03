import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

void main() {
  test('Todas las cédulas de muestra son válidas y no se repiten', () {
    final Set<String> vistas = <String>{};
    for (final Miembro m in Gente.todos) {
      final String d = m.cuenta.documento;
      expect(cedulaValida(d), isTrue, reason: '${m.nombre}: $d');
      expect(vistas.add(d), isTrue, reason: 'Repetida: ${m.nombre}: $d');
    }
  });

  test('La cédula de ejemplo pasa y la que cambia el último dígito falla', () {
    expect(cedulaValida('00112345673'), isTrue);
    expect(cedulaValida('00112345674'), isFalse);
    expect(cedulaValida('001-1234567-3'), isTrue);
  });

  test('La cédula enmascarada coincide con el dato', () {
    expect(Gente.carolina.cuenta.documentoEnmascarado, '001-•••••••-0');
    expect(Gente.yokasta.cuenta.documentoEnmascarado, '001-•••••••-3');
  });
}
