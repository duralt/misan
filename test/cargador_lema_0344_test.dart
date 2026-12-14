import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/tema.dart' show lemaMiSan;

void main() {
  test('el cargador de web/index.html lleva el mismo lema que la app (regenera con tools/generar_cargador.py)', () {
    final String html = File('web/index.html').readAsStringSync();
    final RegExpMatch? m = RegExp(r'data-lema="([^"]*)"').firstMatch(html);
    expect(m, isNotNull, reason: 'Falta data-lema en #cargador.');
    expect(m!.group(1), lemaMiSan, reason: 'El lema cambió: corre python3 tools/generar_cargador.py.');
    expect(html, contains('aria-label="Cargando MiSan"'));
  });
}
