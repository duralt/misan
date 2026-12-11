import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 0.33.2: la pantalla de carga HTML dice «Cargando…» y cambia de frase cada 2.2 s.
void main() {
  final String html = File('web/index.html').readAsStringSync();
  const List<String> frases = <String>[
    'Cargando…',
    'Contando los números…',
    'Buscando la libreta del san…',
    'Cuadrando las cuentas…',
    'Ya casi…',
  ];

  test('están las 5 frases, en orden, y la primera es «Cargando…»', () {
    int desde = 0;
    for (final String f in frases) {
      final int i = html.indexOf(f, desde);
      expect(i, greaterThanOrEqualTo(0), reason: 'falta «$f»');
      desde = i + f.length;
    }
    expect(html, contains('<p id="frase"'));
    expect(html, contains('aria-live="polite"'));
    expect(RegExp(r'<p id="frase"[^>]*>Cargando…</p>').hasMatch(html), isTrue);
  });

  test('cambia cada 2.2 s con fundido de 150 ms, sin porcentaje', () {
    expect(html, contains('2200'));
    expect(html, contains('.15s'));
    expect(html, isNot(contains('%</')));
  });

  test('con «reducir movimiento» la frase queda fija en «Cargando…»', () {
    final int m = html.indexOf('@media (prefers-reduced-motion: reduce)');
    expect(m, greaterThanOrEqualTo(0));
    expect(html.substring(m), contains('#frase'));
    expect(html, contains("matchMedia('(prefers-reduced-motion: reduce)')"));
  });

  test('el intervalo se limpia en flutter-first-frame y al salir el aviso de 60 s la frase se oculta', () {
    final int a = html.indexOf("addEventListener('flutter-first-frame'");
    expect(a, greaterThanOrEqualTo(0));
    expect(html.substring(a, a + 400), contains('clearInterval'));
    expect(html, contains("getElementById('frase')"));
    final int i = html.indexOf('var intento = function');
    expect(html.substring(i, i + 700), contains('ocultarFrase'));
  });

  test('los avisos de 20 s y 60 s siguen en #aviso', () {
    expect(html, contains('Está tardando más de lo normal. Sigue cargando…'));
    expect(html, contains('No se pudo cargar. Toca para reintentar'));
    expect(html, contains('<p id="aviso"></p>'));
  });
}
