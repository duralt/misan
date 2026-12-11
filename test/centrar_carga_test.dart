import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/bienvenida.dart';
import 'package:misan/pantallas/splash.dart';
import 'package:misan/tema.dart';

/// 0.33.2: mientras carga, la marca va centrada en la pantalla; al terminar sube hasta donde la pone la bienvenida.
void main() {
  Future<void> poner(WidgetTester t, Size tam, Widget w) async {
    t.view.physicalSize = tam;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: construirTema(paletaMarca, Brightness.light), home: w));
  }

  for (final Size tam in const <Size>[Size(390, 844), Size(360, 640)]) {
    testWidgets('splash en reposo: la marca está en el centro de la pantalla (${tam.width}×${tam.height})',
        (WidgetTester t) async {
      await poner(t, tam, const PantallaSplash());
      await t.pump(const Duration(milliseconds: 100));
      final Offset c = t.getCenter(find.byType(BloqueMarca));
      expect(c.dy, closeTo(tam.height / 2, 1));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('al terminar, la marca del splash queda donde la pone la bienvenida', (WidgetTester t) async {
    const Size tam = Size(390, 844);
    await poner(t, tam, const PantallaBienvenida());
    final Offset destino = t.getCenter(find.byType(BloqueMarca));
    await poner(t, tam, const PantallaSplash());
    await t.pump(const Duration(milliseconds: 1000));
    await t.pump(const Duration(milliseconds: 299));
    final Offset casi = t.getCenter(find.byType(BloqueMarca));
    expect(casi.dy, closeTo(destino.dy, 2));
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  test('el cargador de web/index.html no reserva abajo el sitio de los botones', () {
    final String html = File('web/index.html').readAsStringSync();
    final int a = html.indexOf('#cargador {');
    final String bloque = html.substring(a, html.indexOf('}', a));
    expect(bloque.contains('204'), isFalse, reason: bloque);
    expect(bloque, contains('padding-bottom: calc(16px + env(safe-area-inset-bottom))'));
  });

  test('el cargador tiene las 5 frases de espera, empieza en «Cargando…» y respeta reducir movimiento', () {
    final String html = File('web/index.html').readAsStringSync();
    for (final String f in const <String>[
      'Cargando…',
      'Contando los números…',
      'Buscando la libreta del san…',
      'Cuadrando las cuentas…',
      'Ya casi…',
    ]) {
      expect(html, contains("'$f'"), reason: f);
    }
    expect(html, contains('<div id="frase" aria-live="polite">Cargando…</div>'));
    expect(html.indexOf("['Cargando…'"), greaterThan(0));
    expect(html, contains('prefers-reduced-motion: reduce'));
    expect(html, contains('2200'));
  });
}
