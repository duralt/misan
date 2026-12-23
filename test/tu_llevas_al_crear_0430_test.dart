import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/caja_negra.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.43.0: elegir «Tú llevas» al crear un san por números. Datos inventados.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<ServidorFalso> abrir(WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['crear_san'] = 's-9';
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
    await tester.pumpAndSettle();
    return f;
  }

  /// 30 números, 5 por fecha (6 fechas), RD$1,000 el número, mensual.
  Future<void> porNumeros(WidgetTester tester, {String orden = 'Que lo sortee la app', String porFecha = '5'}) =>
      llegarAlResumen(tester,
          porNumeros: true, numeros: '30', porFecha: porFecha, frecuencia: 'Mensual', orden: orden);

  Finder boton(IconData i) => find.widgetWithIcon(IconButton, i);
  bool activo(WidgetTester tester, IconData i) => tester.widget<IconButton>(boton(i)).onPressed != null;

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<Map<Object?, Object?>> crear(WidgetTester tester, ServidorFalso f) async {
    await tocarTexto(tester, 'Crear san');
    return f.datosRpc.firstWhere(((String, Map<String, Object?>) d) => d.$1 == 'crear_san').$2['p']!
        as Map<Object?, Object?>;
  }

  testWidgets('sin tocar nada: «1 número», y crear_san lleva 1', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester);
    await porNumeros(tester);
    expect(find.text('Tú llevas'), findsOneWidget);
    expect(find.text('1 número'), findsOneWidget);
    expect((await crear(tester, f))['mis_numeros'], 1);
    await cerrar(tester);
  });

  testWidgets('la pregunta: textos, límites con sorteo, recorte al bajar el tope y lo que se manda',
      (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester);
    await porNumeros(tester);
    await tocarTexto(tester, 'Tú llevas');
    expect(find.text('¿Cuántos números llevas tú?'), findsOneWidget);
    expect(
        find.text('Lo que pagas y lo que cobras sale de aquí. Podrás cambiarlo mientras no se haya hecho la rifa.'),
        findsOneWidget);
    expect(find.text('Pagas cada mes'), findsOneWidget);
    expect(find.text('Cobras una vez'), findsOneWidget);
    expect(find.byTooltip('Uno menos'), findsOneWidget);
    expect(activo(tester, Icons.remove_rounded), isFalse);
    for (int i = 0; i < 4; i++) {
      await tocar(tester, boton(Icons.add_rounded));
    }
    expect(activo(tester, Icons.add_rounded), isFalse);
    expect(find.text('RD\$5,000'), findsOneWidget);
    expect(find.text('RD\$30,000'), findsOneWidget);
    await tocarTexto(tester, 'Guardar y volver');
    expect(find.text('5 números'), findsWidgets);

    await tocarTexto(tester, 'Máximo por persona');
    await tocarTexto(tester, 'Pongo otro máximo');
    for (int i = 0; i < 3; i++) {
      await tocar(tester, find.byTooltip('Menos'));
    }
    await tocarTexto(tester, 'Guardar y volver');
    await tocarTexto(tester, 'Tú llevas');
    expect(find.text('RD\$2,000'), findsOneWidget);
    expect(activo(tester, Icons.add_rounded), isFalse);
    await tocarTexto(tester, 'Guardar y volver');
    final Map<Object?, Object?> p = await crear(tester, f);
    expect(p['tope_por_persona'], 2);
    expect(p['mis_numeros'], 2);
    await cerrar(tester);
  });

  testWidgets('con fechas a mano y sin tope no manda lo que cobra una fecha', (WidgetTester tester) async {
    await abrir(tester);
    await porNumeros(tester, orden: 'Yo pongo las fechas', porFecha: '2');
    await tocarTexto(tester, 'Tú llevas');
    for (int i = 0; i < 3; i++) {
      await tocar(tester, boton(Icons.add_rounded));
    }
    expect(find.text('RD\$4,000'), findsOneWidget);
    expect(activo(tester, Icons.add_rounded), isTrue);
    await cerrar(tester);
  });

  testWidgets('el san igual no tiene la fila', (WidgetTester tester) async {
    await abrir(tester);
    await llegarAlResumen(tester);
    expect(find.text('Tú llevas'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('el borrador conserva lo elegido', (WidgetTester tester) async {
    final AlmacenEnMemoria alm = AlmacenEnMemoria();
    cajaNegra.almacen = alm;
    addTearDown(() => cajaNegra.almacen = const AlmacenNulo());
    await abrir(tester);
    await porNumeros(tester);
    await tocarTexto(tester, 'Tú llevas');
    await tocar(tester, boton(Icons.add_rounded));
    await tocarTexto(tester, 'Guardar y volver');
    final Map<String, Object?> guardado = jsonDecode(alm.leer(claveBorradorNuevo)!) as Map<String, Object?>;
    expect(guardado['campos'], containsPair('llevoMitades', 4));
    await cerrar(tester);
  });

  test('datosDeCrear manda lo elegido y, sin elegir, 1', () {
    SanNuevo san(int? mias) => SanNuevo(
          nombre: 'San de prueba',
          cuota: 1000,
          participantes: 6,
          calendario: const Calendario(Frecuencia.mensual, <int>[30]),
          primerPago: DateTime(2030, 1, 30),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          topeNumeros: 5,
          numerosPorFecha: 5,
          misUnidades: mias,
        );
    expect(datosDeCrear(san(null))['mis_numeros'], 1);
    expect(datosDeCrear(san(3))['mis_numeros'], 3);
  });
}
