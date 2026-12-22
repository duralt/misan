import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.42.2: en el san por números, «Que lo sortee la app» solo se marca y espera «Seguir», para que se vea
/// el interruptor de la fecha preferida que va pegado debajo.
void main() {
  const String pregunta = '¿Cómo se decide quién cobra primero?';
  const String sorteo = 'Que lo sortee la app';
  const String aMano = 'Yo pongo las fechas';
  const String interruptor = 'Dejar que cada quien diga cuándo prefiere cobrar';
  const String maximo = '¿Cuántos números puede llevar una persona?';

  /// Entra a «Nuevo san» conectado y llega hasta «¿Cómo se decide quién cobra primero?».
  Future<void> hastaElOrden(WidgetTester tester, {required bool porNumeros}) async {
    prepararReal(servidorConSesion());
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
    await tester.pumpAndSettle();
    if (find.text('¿Qué quieres hacer?').evaluate().isNotEmpty) await tocarTexto(tester, 'Crear un san');
    await escribirCampo(tester, 'Nombre del san', 'San inventado');
    await seguirPregunta(tester);
    await tocarTexto(
        tester, porNumeros ? 'No, cada quien lleva los números que quiera' : 'Sí, todos pagan y cobran igual');
    await escribirCampo(tester, porNumeros ? 'Cada número paga (RD\$)' : 'Cuota en RD\$', '1000');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Quincenal');
    await seguirPregunta(tester);
    await seguirPregunta(tester); // primer pago
    await seguirPregunta(tester); // cuántos
    if (porNumeros) await durarFechas(tester, 10);
    expect(find.text(pregunta), findsOneWidget);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  bool puedeSeguir(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed != null;

  /// Cuántas opciones llevan el ✓.
  Finder marcadas() => find.byIcon(Icons.check_circle_rounded);

  testWidgets('por números: el sorteo se marca, no avanza y deja ver el interruptor', (WidgetTester tester) async {
    await hastaElOrden(tester, porNumeros: true);
    expect(marcadas(), findsNothing);
    await tocarTexto(tester, sorteo);
    expect(find.text(pregunta), findsOneWidget);
    expect(find.text(maximo), findsNothing);
    expect(marcadas(), findsOneWidget);
    expect(find.text(interruptor), findsOneWidget);
    expect(puedeSeguir(tester), isTrue);
    await cerrar(tester);
  });

  testWidgets('por números: con el interruptor encendido, «Seguir» avanza y el resumen lo dice',
      (WidgetTester tester) async {
    await hastaElOrden(tester, porNumeros: true);
    await tocarTexto(tester, sorteo);
    await tocarTexto(tester, interruptor);
    expect(find.text(pregunta), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await seguirPregunta(tester);
    expect(find.text(maximo), findsOneWidget);
    await tester.tap(find.textContaining('Hasta ').first);
    await tester.pumpAndSettle();
    await tocarTexto(tester, 'Yo los asigno');
    if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) {
      await tocarTexto(tester, 'Directo a quien cobra');
    }
    if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('Fecha preferida'), findsOneWidget);
    expect(find.text('Cada quien la dice'), findsOneWidget);

    // Al cambiarlo desde el resumen, marcar el sorteo tampoco cierra: se cierra con el botón.
    await tocarTexto(tester, 'Lo sortea la app');
    await tocarTexto(tester, sorteo);
    expect(find.text(pregunta), findsNothing, reason: 'al cambiar, el título es otro');
    expect(find.text('Cambiar quién cobra primero'), findsOneWidget);
    await tocarTexto(tester, 'Guardar y volver');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('Cada quien la dice'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('por números: «Yo pongo las fechas» avanza sola y sin interruptor', (WidgetTester tester) async {
    await hastaElOrden(tester, porNumeros: true);
    await tocarTexto(tester, aMano);
    expect(find.text(pregunta), findsNothing);
    expect(find.text(maximo), findsOneWidget);
    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
    expect(find.text(pregunta), findsOneWidget);
    expect(marcadas(), findsOneWidget);
    expect(find.text(interruptor), findsNothing);
    await cerrar(tester);
  });

  testWidgets('igual para todos: «Que lo sortee la app» sigue avanzando sola', (WidgetTester tester) async {
    await hastaElOrden(tester, porNumeros: false);
    await tocarTexto(tester, sorteo);
    expect(find.text(pregunta), findsNothing);
    await cerrar(tester);
  });
}
