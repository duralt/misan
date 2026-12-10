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

  /// El servidor falso: crea el san por números s-9 con quien organiza (m-9) y, con armar_san, deja a cada persona
  /// de la lista como invitada con su código.
  ServidorFalso servidorExcel() {
    final ServidorFalso f = servidorConSesion();
    f.estricto = true;
    f.respuestasRpc['crear_san'] = 's-9';
    int k = 10;
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion == 'crear_san') {
        f.tablas['sanes']!.add(filaSan(
          id: 's-9', nombre: 'San de Excel', modalidad: 'por_numeros', cupo: 4, numerosPorFecha: 1, tope: 1,
          medios: false, estado: 'formando', organizadoraId: 'p-1', primerPago: '2030-01-15'));
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        ];
      } else if (funcion == 'armar_san') {
        final List<Map<String, Object?>> nuevos = <Map<String, Object?>>[];
        for (final Object? x in d['p_gente']! as List<Object?>) {
          final Map<Object?, Object?> g = x! as Map<Object?, Object?>;
          if (g['yo'] == true) continue;
          nuevos.add(filaMiembro('m-${k++}', 's-9', null, '${g['nombre']}', 1, estado: 'invitado'));
        }
        f.tablas['miembros'] = <Map<String, Object?>>[f.tablas['miembros']!.first, ...nuevos];
        f.respuestasRpc['invitaciones_del_san'] = <Object?>[
          for (final Map<String, Object?> m in nuevos)
            <String, Object?>{'miembro_id': m['id'], 'nombre': m['nombre'], 'numeros': 1, 'codigo': 'cod-${m['id']}-aB3dE5gH7jK'},
        ];
      }
    };
    return f;
  }

  testWidgets('R3: crear desde Excel hace «Listo» solo y aterriza en «Invitaciones» con todas las personas',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorExcel();
    prepararReal(f);
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: lista);
    await tester.pumpAndSettle();
    await hastaElResumen(tester);
    await tocarTexto(tester, 'Crear san');
    await tester.pumpAndSettle();
    final int llamadas = f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'armar_san').length;
    expect(llamadas, 1);
    final Map<String, Object?> datos =
        f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'armar_san').$2;
    expect((datos['p_gente']! as List<Object?>).length, 4);
    expect(find.widgetWithText(AppBar, 'Invitaciones'), findsOneWidget);
    expect(find.text('Enviar a todos, uno por uno (3)'), findsOneWidget);
    expect(find.text('Zoe Nueva'), findsOneWidget);
    expect(find.text('Pía Rara'), findsOneWidget);
    expect(find.text('Ana Mora'), findsOneWidget);
    expect(find.text('Invita con el enlace'), findsNothing);
    await cerrar(tester);
  });
}
