import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/cargando.dart';
import 'package:misan/widgets/marca.dart';

void main() {
  Widget app(Widget hijo, {bool sinAnimar = false}) => MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        builder: (BuildContext c, Widget? w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: sinAnimar),
          child: w!,
        ),
        home: Scaffold(body: Center(child: hijo)),
      );

  testWidgets('CargandoRonda se dibuja sin excepciones y gira', (WidgetTester tester) async {
    await tester.pumpWidget(app(const CargandoRonda(tam: 72, texto: 'Cargando cosas…')));
    expect(find.text('Cargando cosas…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CargandoRonda con las animaciones desactivadas no anima',
      (WidgetTester tester) async {
    await tester.pumpWidget(app(const CargandoRonda(tam: 96), sinAnimar: true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  Widget conBoton(Duration espera) => Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => cargarCon(context, mensaje: 'Esperando…', duracion: espera),
          child: const Text('Ir'),
        ),
      );

  testWidgets('cargarCon: con 200 ms no aparece la capa', (WidgetTester tester) async {
    await tester.pumpWidget(app(conBoton(const Duration(milliseconds: 200))));
    await tester.tap(find.text('Ir'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(CargandoRonda), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CargandoRonda), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cargarCon: con 1 s aparece pasados 300 ms y se quita al terminar',
      (WidgetTester tester) async {
    await tester.pumpWidget(app(conBoton(const Duration(seconds: 1))));
    await tester.tap(find.text('Ir'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CargandoRonda), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CargandoRonda), findsOneWidget);
    expect(find.text('Esperando…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    // Fundido de 200 ms y se retira.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CargandoRonda), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('la marca, con y sin gorrito, a 44, 96 y 120', (WidgetTester tester) async {
    for (final double tam in <double>[44, 96, 120]) {
      for (final bool navidad in <bool>[false, true]) {
        await tester.pumpWidget(app(MarcaMiSan(tam: tam, navidad: navidad)));
        expect(tester.takeException(), isNull, reason: '$tam $navidad');
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
}
