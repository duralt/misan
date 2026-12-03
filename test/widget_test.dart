import 'dart:ui' show Size;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

void main() {
  void telefono(WidgetTester tester) {
    // Teléfono de 390x844 lógicos.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('arranca en Inicio', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pumpAndSettle();
    expect(find.text('Mis sanes'), findsOneWidget);
  });

  testWidgets('la pestaña Sanes lista el san de la oficina', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Sanes'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('San de la oficina'), findsWidgets);
  });

  testWidgets('la pestaña Perfil muestra la cuenta de cobro', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Perfil'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta de cobro'), findsOneWidget);
  });
}
