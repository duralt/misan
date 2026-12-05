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

  test('registro: los pasos salen de una sola lista por camino, sin repetir ni saltar', () {
    final DatosRegistro r = DatosRegistro();
    for (final String via in <String>['Correo', 'Google', 'Apple']) {
      r.via = via;
      final List<int> numeros = <int>[for (final PasoDeRegistro p in r.pasos) r.numeroDe(p)];
      expect(numeros, <int>[for (int i = 1; i <= r.totalPasos; i++) i], reason: via);
      expect(r.numeroDe(r.pasos.last), r.totalPasos, reason: via);
    }
    r.via = 'Correo';
    expect(r.totalPasos, 7);
    expect(r.pasos, contains(PasoDeRegistro.correo));
    r.via = 'Google';
    expect(r.totalPasos, 6);
    expect(r.pasos, isNot(contains(PasoDeRegistro.correo)));
    expect(r.numeroDe(PasoDeRegistro.celular), 2);
    r.via = 'Correo';
    r.telefonoEnEspera = '8095550100';
    r.reiniciar();
    expect(r.via, '');
    expect(r.telefonoEnEspera, isNull);
    expect(r.canalCodigo, 'WhatsApp');
  });

  test('el correo se enmascara con la primera letra', () {
    final DatosRegistro r = DatosRegistro()..correoEntrada = 'yokasta@gmail.com';
    expect(r.correoEnmascarado, 'y•••@gmail.com');
  });
}
