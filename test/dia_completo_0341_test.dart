import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

/// 0.34.1 (J1): el día de la semana ya no se abrevia: «mar 12 ene» se leía «marzo 12».
void main() {
  const List<String> dias = <String>['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

  test('los 7 días salen completos y en minúsculas, y nunca con el prefijo abreviado', () {
    // 2027-01-11 es lunes.
    for (int i = 0; i < 7; i++) {
      final DateTime d = DateTime(2027, 1, 11 + i);
      final String t = fechaCorta(d);
      expect(t, '${dias[i]} ${d.day} ene');
      expect(RegExp(r'^(lun|mar|mié|jue|vie|sáb|dom) ').hasMatch(t), isFalse, reason: t);
      expect(fechaCortaInicial(d), '${dias[i][0].toUpperCase()}${dias[i].substring(1)} ${d.day} ene');
      expect(fechaSinDia(d), '${d.day} ene');
    }
  });

  test('con el año: «martes 12 ene 2027» y «jueves 17 dic 2026»', () {
    expect('${fechaCorta(DateTime(2027, 1, 12))} 2027', 'martes 12 ene 2027');
    expect('${fechaCorta(DateTime(2026, 12, 17))} 2026', 'jueves 17 dic 2026');
    expect(fechaConDia('5 dic'), 'sábado 5 dic');
  });
}
