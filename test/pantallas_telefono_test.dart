import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show PantallaPagarReal;
import 'package:misan/tema.dart';
import 'package:misan/widgets/banda.dart';
import 'package:misan/widgets/piezas_telefono.dart';
import 'package:misan/widgets/tarjeta_san.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

// 0.37.0: las pantallas del teléfono con la nueva organización (docs/maquetas/pantallas). Datos inventados.

Map<String, Object?> _cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
        {int enviado = 0, int confirmado = 0}) =>
    <String, Object?>{
      'san_id': 's-1',
      'fecha_id': fechaId,
      'n': n,
      'fecha': fecha,
      'miembro_id': miembro,
      'nombre': nombre,
      'debe': debe,
      'enviado': enviado,
      'confirmado': confirmado,
      'al_dia': confirmado >= debe,
      'bruto': 0,
      'cuota_propia': 0,
      'ganancia': 0,
      'neto': 0,
      'cubierto': 0,
      'debe_a_quien_cubrio': 0,
    };

/// Ana debe la cuota del 15 ene (ya pasó) en «San de la Oficina del Centro», le toca confirmar el pago que le mandó
/// Dora, y está en un segundo san que se está armando.
ServidorFalso servidorCompleto() {
  final ServidorFalso f = servidorConSesion();
  ponerSanDeEjemplo(f, nombre: 'San de la Oficina del Centro');
  f.tablas['sanes']!.add(filaSan(id: 's-2', nombre: 'San de los Primos', estado: 'formando', organizadoraId: 'p-1'));
  f.tablas['miembros']!.add(filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'));
  f.tablas['estado_cuotas'] = <Map<String, Object?>>[
    _cuota('2020-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000),
    _cuota('2030-02-15', 'f-2', 2, 'm-4', 'Dora Sosa', 0),
  ];
  f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
    <String, Object?>{
      'para_miembro_id': 'm-1',
      'para_nombre': 'Berta Luna',
      'monto': 1000,
      'estado': 'pendiente',
      'via': 'directo',
      'cubierta_por': null,
    },
  ];
  f.tablas['pagos'] = <Map<String, Object?>>[
    <String, Object?>{
      'id': 'g-1',
      'fecha_id': 'f-2',
      'de_miembro_id': 'm-4',
      'para_miembro_id': 'm-2',
      'tipo': 'cuota',
      'monto': 500,
      'estado': 'enviado',
      'captura_path': 'p-4/g-1.jpg',
      'enviado': '2030-02-14T10:00:00Z',
    },
  ];
  return f;
}

void main() {
  tearDown(() => apariencia.elegirModo(ThemeMode.system));

  Future<void> abrir(WidgetTester tester, String ruta) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Teléfono de [ancho] px (alto de sobra: se construye todo), con letra 1.3× y el modo pedido.
  void telefono(WidgetTester tester, double ancho, ThemeMode modo, {double alto = 2400}) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    apariencia.elegirModo(modo);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final double ancho in <double>[320, 360, 412]) {
    for (final ThemeMode modo in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Inicio a $ancho px en ${modo.name}, letra 1.3×: sin desbordes y con todo lo suyo',
          (WidgetTester tester) async {
        prepararReal(servidorCompleto());
        telefono(tester, ancho, modo);
        await abrir(tester, '/');
        expect(tester.takeException(), isNull);
        expect(find.byType(BandaPestana), findsNothing);
        expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'^Avisos')), findsOneWidget);
        // La ficha «Te toca»: monto, cuota y san, atrasada y «Pagar mi cuota».
        expect(find.text('TE TOCA'), findsOneWidget);
        expect(find.text('RD\$1,000'), findsOneWidget);
        expect(find.text('Cuota del miércoles 15 ene · San de la Oficina del Centro'), findsOneWidget);
        expect(find.text('1 atrasada: San de la Oficina del Centro'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Pagar mi cuota'), findsOneWidget);
        // Lo demás que me toca, y lo de organizar.
        expect(find.text('Pago por confirmar'), findsOneWidget);
        expect(find.text('Revisa si te llegó el dinero.'), findsOneWidget);
        expect(find.bySemanticsLabel('Para organizar (1)'), findsOneWidget);
        expect(find.text('Se está armando: falta empezarlo'), findsOneWidget);
        // Tus sanes: las tarjetas con su píldora, «Nuevo san», «Unirme con un código» y «Calculadora».
        expect(find.bySemanticsLabel('Tus sanes'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Nuevo san'), findsOneWidget);
        expect(find.byType(TarjetaSan), findsNWidgets(2));
        expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('En marcha')), findsOneWidget);
        expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('Armándose')), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Unirme con un código'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Calculadora'), findsOneWidget);
        // La barra de abajo sigue con sus cuatro pestañas.
        for (final String n in <String>['Inicio', 'Sanes', 'Pagos', 'Perfil']) {
          expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(n)), findsOneWidget, reason: n);
        }
        await cerrar(tester);
      });
    }
  }

  testWidgets('Inicio: «Pagar mi cuota» abre esa cuota; «Pago por confirmar», la revisión; «Nuevo san», la hoja',
      (WidgetTester tester) async {
    prepararReal(servidorCompleto());
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/');
    await tester.tap(find.widgetWithText(FilledButton, 'Pagar mi cuota'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaPagarReal), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pago por confirmar'));
    await tester.pumpAndSettle();
    expect(find.byType(CabeceraPestana), findsNothing);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Nuevo san'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Crear un san')), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Unirme con un código')), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Inicio sin nada: «Nada por ahora» y el vacío de «Tus sanes»', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefono(tester, 320, ThemeMode.dark);
    await abrir(tester, '/');
    expect(tester.takeException(), isNull);
    expect(find.text('Nada por ahora'), findsOneWidget);
    expect(find.text('Todavía no estás en ningún san.'), findsOneWidget);
    expect(find.text('TE TOCA'), findsNothing);
    await cerrar(tester);
  });
}
