import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/real/caja_negra.dart' show cajaNegra, claveBorradorNuevo, restaurarNuevoSan;
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.32.4, grupo 0: «Crear san» desde Excel nunca queda gris y mudo, dice por qué está apagado, no pierde la lista
/// al recargar y no deja crear un san vacío creyendo que tiene gente.
void main() {
  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  const DatosExcel lista = DatosExcel(
    filas: <FilaImportada>[
      FilaImportada(nombre: 'Zoe Nueva', numeros: 1),
      FilaImportada(nombre: 'Pía Rara', numeros: 1),
      FilaImportada(nombre: 'Ana Mora', numeros: 1),
    ],
    valor: 1000,
    conEnlace: true,
  );

  Future<void> hastaElResumen(WidgetTester tester) async {
    await escribirCampo(tester, 'Nombre del san', 'San de Excel');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Mensual');
    await seguirPregunta(tester);
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Uno solo');
    await tocarTexto(tester, 'Directo a quien cobra');
    await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
  }

  testWidgets('mientras crea: «Creando tu san…» con indicador, y sin respuesta en 20 s el botón vuelve a servir',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: lista);
    await tester.pumpAndSettle();
    await hastaElResumen(tester);
    f.demora = const Duration(seconds: 40);
    await tester.ensureVisible(find.text('Crear san'));
    await tester.pump();
    await tester.tap(find.text('Crear san'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Creando tu san…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 21));
    expect(find.text('No pudimos crear el san. Revisa tu conexión e inténtalo de nuevo.'), findsOneWidget);
    expect(find.text('Crear san'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Crear san')).onPressed, isNotNull);
    // Lo que el servidor falso aún tiene en vuelo (crear y volver a leer) termina antes de cerrar.
    f.demora = null;
    await tester.pumpWidget(const SizedBox());
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 30));
    }
  });

  testWidgets('recargar a mitad de «Desde Excel» conserva la lista', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    final AlmacenEnMemoria alm = AlmacenEnMemoria();
    cajaNegra.almacen = alm;
    addTearDown(() => cajaNegra.almacen = const AlmacenNulo());
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: lista);
    await tester.pumpAndSettle();
    await escribirCampo(tester, 'Nombre del san', 'San de Excel');
    await seguirPregunta(tester);
    final String guardado = alm.leer(claveBorradorNuevo) ?? '';
    final Map<String, Object?> campos = (jsonDecode(guardado) as Map<String, Object?>)['campos'] as Map<String, Object?>;
    expect(campos['conExcel'], true);
    expect(((campos['excel']! as Map<String, Object?>)['filas']! as List<Object?>).length, 3);
    await cerrar(tester);
    alm.guardar(claveBorradorNuevo, guardado);
    prepararReal(servidorConSesion());
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: restaurarNuevoSan);
    await tester.pumpAndSettle();
    expect(find.text('¿Cada cuánto se paga?'), findsOneWidget);
    await tocarTexto(tester, 'Mensual');
    await seguirPregunta(tester);
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Uno solo');
    await tocarTexto(tester, 'Directo a quien cobra');
    await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.textContaining('Se perdió tu lista'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Crear san')).onPressed, isNotNull);
    await cerrar(tester);
  });

  testWidgets('si la lista no se pudo guardar: se dice y no se deja crear un san vacío', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    final AlmacenEnMemoria alm = AlmacenEnMemoria();
    cajaNegra.almacen = alm;
    addTearDown(() => cajaNegra.almacen = const AlmacenNulo());
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: lista);
    await tester.pumpAndSettle();
    await escribirCampo(tester, 'Nombre del san', 'San de Excel');
    await seguirPregunta(tester);
    final Map<String, Object?> m = jsonDecode(alm.leer(claveBorradorNuevo)!) as Map<String, Object?>;
    (m['campos']! as Map<String, Object?>).remove('excel');
    await cerrar(tester);
    alm.guardar(claveBorradorNuevo, jsonEncode(m));
    prepararReal(servidorConSesion());
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: restaurarNuevoSan);
    await tester.pumpAndSettle();
    await tocarTexto(tester, 'Mensual');
    await seguirPregunta(tester);
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Uno solo');
    await tocarTexto(tester, 'Directo a quien cobra');
    await tocarTexto(tester, 'No');
    expect(find.text('Se perdió tu lista: súbela otra vez.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Crear san')).onPressed, isNull);
    await cerrar(tester);
  });
}
