import 'dart:ui' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

void main() {
  testWidgets('arranca en Inicio', (WidgetTester tester) async {
    // Teléfono de 390x844 lógicos.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MisanApp());
    await tester.pump();
    expect(find.text('Mis sanes'), findsOneWidget);
  });
}
