import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/tema.dart' show lemaMiSan;

void main() {
  test('el lema es «¡Chin a chin, todos llegan!» en la app y en el cargador, y el viejo con punto ya no está', () {
    expect(lemaMiSan, '¡Chin a chin, todos llegan!');
    final String html = File('web/index.html').readAsStringSync();
    expect(RegExp(r'data-lema="([^"]*)"').firstMatch(html)!.group(1), lemaMiSan);
    // El SVG del lema se dibujó para ese texto (lo marca tools/generar_cargador.py).
    expect(RegExp(r'<svg class="lema"[^>]*data-texto="([^"]*)"').firstMatch(html)!.group(1), lemaMiSan);
    for (final String ruta in <String>['web/index.html', 'lib/tema.dart', 'lib/pantallas/bienvenida.dart']) {
      expect(File(ruta).readAsStringSync(), isNot(contains('Chin a chin, todos llegan.')), reason: ruta);
    }
  });
}
