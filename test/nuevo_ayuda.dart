import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ayudas para recorrer «Nuevo san» paso a paso en las pruebas.
Future<void> tocarTexto(WidgetTester tester, String texto) async {
  final Finder f = find.text(texto);
  // La lista es perezosa: si no está a la vista, se baja hasta ella.
  if (f.evaluate().isEmpty && find.byType(Scrollable).evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  }
  expect(f, findsWidgets, reason: 'No hay «$texto» en la pantalla');
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Future<void> escribirCampo(WidgetTester tester, String etiqueta, String valor) async {
  final Finder f = find.widgetWithText(TextField, etiqueta);
  expect(f, findsOneWidget, reason: 'No hay el campo «$etiqueta»');
  await tester.enterText(f, valor);
  await tester.pump();
}

Future<void> seguirPregunta(WidgetTester tester) => tocarTexto(tester, 'Seguir');

/// «¿Cuántas fechas dura el san?»: lleva el selector a [fechas] (nulo: lo más que deja) y sigue.
Future<void> durarFechas(WidgetTester tester, [int? fechas]) async {
  int actual() => int.parse(tester.widget<Text>(find.byKey(const Key('fechas-del-san'))).data!);
  Future<bool> tocar(String llave) async {
    final Finder f = find.byKey(Key(llave));
    if (tester.widget<IconButton>(f).onPressed == null) return false;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
    return true;
  }

  expect(find.text('¿Cuántas fechas dura el san?'), findsOneWidget);
  if (fechas == null) {
    while (await tocar('mas-fechas')) {}
  } else {
    while (actual() < fechas && await tocar('mas-fechas')) {}
    while (actual() > fechas && await tocar('menos-fechas')) {}
    expect(actual(), fechas);
  }
  await seguirPregunta(tester);
}

/// Responde las preguntas de «Nuevo san» (empezando en «¿Qué quieres hacer?» o en el nombre) hasta el
/// resumen «Así queda tu san». Lo no dicho va con lo de siempre: quincenal 15 y 30, sorteo, directo, sin comisión.
Future<void> llegarAlResumen(
  WidgetTester tester, {
  String nombre = 'San de prueba',
  bool porNumeros = false,
  String cuota = '1000',
  String frecuencia = 'Quincenal',
  String? personas,
  String? numeros,

  /// Por números: null = lo más largo que deja el selector (con 60 números o menos, un número por fecha);
  /// si no, cuántos cobran en cada fecha.
  String? porFecha,

  /// Por números: null = «Los que quiera».
  bool cadaQuienElige = false,

  /// Para «igual»: «Que lo sortee la app», «Yo pongo las fechas» o «Se rifa en cada entrega». Por números
  /// (conectado, 0.33.0) también se pregunta: «Que lo sortee la app» o «Yo pongo las fechas».
  String orden = 'Que lo sortee la app',
  bool pagaAMi = false,

  /// Por números: enciende «Dejar que cada quien diga cuándo prefiere cobrar» antes de decidir el orden.
  bool pideFecha = false,

  /// Se detiene en «¿Cobras comisión por organizar?» sin responder.
  bool pararEnComision = false,

  /// Por números: null = «Los que quiera»; si no, cuántas veces se baja el máximo con «Menos».
  int? maximoMenos,

  /// Cobra comisión (5 %, lo de siempre).
  bool conComision = false,

  /// Se detiene en «¿Cuándo se rifa?» sin responder.
  bool pararEnRifa = false,
}) async {
  if (find.text('¿Qué quieres hacer?').evaluate().isNotEmpty) await tocarTexto(tester, 'Crear un san');
  await escribirCampo(tester, 'Nombre del san', nombre);
  await seguirPregunta(tester);
  await tocarTexto(tester, porNumeros ? 'No, cada quien lleva los números que quiera' : 'Sí, todos pagan y cobran igual');
  await escribirCampo(tester, porNumeros ? 'Cada número paga (RD\$)' : 'Cuota en RD\$', cuota);
  await seguirPregunta(tester);
  await tocarTexto(tester, frecuencia);
  await seguirPregunta(tester);
  await seguirPregunta(tester); // primer pago
  if (porNumeros) {
    if (numeros != null) await escribirCampo(tester, 'Números', numeros);
    await seguirPregunta(tester);
    await durarFechas(tester, porFecha == null ? null : int.parse(numeros ?? '100') ~/ int.parse(porFecha));
    if (pideFecha) await tocarTexto(tester, 'Dejar que cada quien diga cuándo prefiere cobrar');
    if (find.text('¿Cómo se decide quién cobra primero?').evaluate().isNotEmpty) {
      await tocarTexto(tester, orden);
      // El sorteo solo se marca (ahí está el interruptor de la fecha preferida): se sigue con «Seguir».
      if (orden == 'Que lo sortee la app') await seguirPregunta(tester);
    }
    if (find.text('Sin tope').evaluate().isNotEmpty && maximoMenos == null) {
      await tocarTexto(tester, 'Sin tope');
    } else if (maximoMenos == null) {
      // Con la barra de «Atrás» abajo (0.41.1) la opción puede quedar bajo ella: se sube a la vista antes de tocar.
      final Finder hasta = find.textContaining('Hasta ').first;
      await tester.ensureVisible(hasta);
      await tester.pumpAndSettle();
      await tester.tap(hasta);
      await tester.pumpAndSettle();
    } else {
      await tocarTexto(tester, 'Pongo otro máximo');
      for (int i = 0; i < maximoMenos; i++) {
        await tester.tap(find.byTooltip('Menos'));
        await tester.pumpAndSettle();
      }
      await seguirPregunta(tester);
    }
    await tocarTexto(tester, cadaQuienElige ? 'Cada quien elige al entrar' : 'Yo los asigno');
  } else {
    if (personas != null) await escribirCampo(tester, 'Personas', personas);
    await seguirPregunta(tester);
    await tocarTexto(tester, orden);
    // En real «¿Cuándo se rifa?» tiene una sola opción y no se pregunta.
    if (orden == 'Se rifa en cada entrega' && find.text('¿Cuándo se rifa?').evaluate().isNotEmpty) {
      if (pararEnRifa) return;
      await tocarTexto(tester, 'Cuando se reúna el dinero');
    }
  }
  if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) {
    await tocarTexto(tester, pagaAMi ? 'A mí, y yo entrego' : 'Directo a quien cobra');
  }
  if (pararEnComision) return;
  if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) {
    await tocarTexto(tester, conComision ? 'Sí' : 'No');
    if (conComision) await seguirPregunta(tester);
  }
  expect(find.text('Así queda tu san'), findsOneWidget);
}
