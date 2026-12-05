import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

/// 0.15.7: el error de la cédula no dice qué falla y solo sale al tocar el botón.
void main() {
  const String nuevo = 'No pudimos validar esa cédula. Verifícala.';

  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  test('ningún archivo de lib/ tiene los textos viejos ni explica qué falla de la cédula', () {
    final RegExp delata = RegExp('dígito verificador|último dígito|último número|no cuadra');
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final String texto = f.readAsStringSync();
      expect(texto.contains('Revisa la cédula'), isFalse, reason: f.path);
      expect(texto.contains('el número no cuadra'), isFalse, reason: f.path);
      for (final String l in texto.split('\n')) {
        final String t = l.trimLeft();
        if (t.startsWith('//')) continue;
        if (l.toLowerCase().contains('cédula') && delata.hasMatch(l)) {
          fail('${f.path}: $l');
        }
      }
    }
  });

  testWidgets('registro: la cédula con verificador malo dice el texto nuevo solo al tocar «Seguir»',
      (WidgetTester tester) async {
    await abrir(tester, '/registro/datos');
    await tester.enterText(find.widgetWithText(TextField, 'Nombre completo'), 'Yokasta Rodríguez');
    await tester.enterText(find.widgetWithText(TextField, 'Cédula'), '00112345674');
    await tester.pump();
    expect(find.text(nuevo), findsNothing);
    await tester.tap(find.text('Seguir'));
    await tester.pump();
    expect(find.text(nuevo), findsOneWidget);
    // Al cambiar el número, el error se va hasta volver a tocar el botón.
    await tester.enterText(find.widgetWithText(TextField, 'Cédula'), '00112345675');
    await tester.pump();
    expect(find.text(nuevo), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('cuenta de cobro: lo mismo, solo al tocar «Guardar»', (WidgetTester tester) async {
    await abrir(tester, '/cuenta');
    await tester.enterText(find.widgetWithText(TextFormField, 'Cédula'), '00112345674');
    await tester.pump();
    expect(find.text(nuevo), findsNothing);
    expect(find.text('La cédula tiene 11 dígitos'), findsNothing);
    await tester.ensureVisible(find.text('Guardar cuenta'));
    await tester.tap(find.text('Guardar cuenta'));
    await tester.pump();
    expect(find.text(nuevo), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}
