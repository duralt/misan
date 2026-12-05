import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

/// 0.14.0: se entra con Google, Apple o el correo; el celular se confirma una sola vez.
void main() {
  test('ningún texto de la app dice que se entra «con tu número y un PIN»', () {
    final List<String> malos = <String>[
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart') && f.readAsStringSync().contains('con tu número y un PIN'))
          f.path,
    ];
    expect(malos, isEmpty);
  });

  test('registro: los pasos se cuentan sin el del correo con Google o Apple', () {
    final DatosRegistro r = DatosRegistro();
    expect(r.totalPasos, 6);
    expect(<int>[for (int i = 1; i <= 6; i++) r.numeroDePaso(i)], <int>[1, 2, 3, 4, 5, 6]);
    r.via = 'Google';
    expect(r.totalPasos, 5);
    expect(r.numeroDePaso(3), 2);
    expect(r.numeroDePaso(6), 5);
    r.via = 'Correo';
    expect(r.totalPasos, 6);
    r.reiniciar();
    expect(r.via, '');
    expect(r.canalCodigo, 'WhatsApp');
  });

  test('el correo se enmascara con la primera letra', () {
    final DatosRegistro r = DatosRegistro()..correoEntrada = 'yokasta@gmail.com';
    expect(r.correoEnmascarado, 'y•••@gmail.com');
  });
}
