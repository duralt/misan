import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/widgets/ronda.dart' show LeyendaRonda;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

// Pulido de la 0.37.0 en el teléfono: la fila de abajo del san (cada botón en un renglón) y la leyenda de las
// fechas (siempre explica el borde de «mío»). Datos inventados.

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// San de los Primos que se arma; organiza Ana. [conOtra]: Berta ya está dentro. [orden]: `a_mano` o `sorteo_app`.
ServidorFalso _sanQueSeArma({bool conOtra = true, String orden = 'a_mano'}) {
  final ServidorFalso f = servidorConSesion();
  f.tablas['sanes']!.add(filaSan(id: 's-2', nombre: 'San de los Primos', estado: 'formando', organizadoraId: 'p-1', orden: orden));
  f.tablas['miembros'] = <Map<String, Object?>>[
    filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    if (conOtra) filaMiembro('m-10', 's-2', 'p-2', 'Berta Luna', 1),
  ];
  return f;
}

/// El san de ejemplo en marcha con la fecha de Berta (1) y la de Ana (2) en los días dados.
ServidorFalso _sanEnMarcha(String fecha1, String fecha2) {
  final ServidorFalso f = servidorConSesion();
  ponerSanDeEjemplo(f);
  f.tablas['fechas'] = <Map<String, Object?>>[
    filaFecha('f-1', 's-1', 1, fecha1),
    filaFecha('f-2', 's-1', 2, fecha2),
  ];
  return f;
}

void main() {
  setUpAll(() async {
    Future<void> cargar(String familia, List<String> archivos) async {
      final FontLoader l = FontLoader(familia);
      for (final String a in archivos) {
        l.addFont(Future<ByteData>.value(ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
      }
      await l.load();
    }

    await cargar('IBMPlexSans', <String>[
      'IBMPlexSans-Regular.ttf',
      'IBMPlexSans-Medium.ttf',
      'IBMPlexSans-SemiBold.ttf',
      'IBMPlexSans-Bold.ttf',
    ]);
    await cargar('Fraunces', <String>['Fraunces-Medium.ttf', 'Fraunces-SemiBold.ttf']);
  });

  Future<void> abrir(WidgetTester tester, String ruta) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  void telefono(WidgetTester tester, double ancho, {double letra = 1.0}) {
    tester.view.physicalSize = Size(ancho, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  void sinDesbordes(WidgetTester tester) {
    final Object? e = tester.takeException();
    expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : '$e');
  }

  /// El texto ocupa un solo renglón (alto de una línea de 14 px).
  void unRenglon(WidgetTester tester, String texto) {
    expect(tester.getSize(find.text(texto)).height, lessThan(14 * 1.7), reason: '«$texto» se partió');
  }

  for (final double ancho in <double>[320, 360]) {
    for (final bool conOtra in <bool>[true, false]) {
      final String armar = conOtra ? 'Personas y fechas' : 'Agregar personas';
      testWidgets('a $ancho px con letra normal, «$armar» y «Empezar el san» van en UNA fila y en un renglón cada uno',
          (WidgetTester tester) async {
        prepararReal(_sanQueSeArma(conOtra: conOtra));
        telefono(tester, ancho);
        await abrir(tester, '/san/s-2');
        sinDesbordes(tester);
        unRenglon(tester, armar);
        unRenglon(tester, 'Empezar el san');
        expect(tester.getCenter(find.text(armar)).dy, closeTo(tester.getCenter(find.text('Empezar el san')).dy, 1));
        expect(tester.getSize(find.widgetWithText(OutlinedButton, armar)).height, greaterThanOrEqualTo(44));
        await cerrar(tester);
      });
    }

    testWidgets('a $ancho px con «Sortear» también: ningún botón parte su texto', (WidgetTester tester) async {
      prepararReal(_sanQueSeArma(orden: 'sorteo_app'));
      telefono(tester, ancho);
      await abrir(tester, '/san/s-2');
      sinDesbordes(tester);
      for (final String t in <String>['Personas y fechas', 'Sortear', 'Empezar el san']) {
        unRenglon(tester, t);
      }
      await cerrar(tester);
    });
  }

  testWidgets('a 320 px con letra 1.3× y «Sortear»: sin desbordes (puede ir un botón sobre otro)', (WidgetTester tester) async {
    prepararReal(_sanQueSeArma(orden: 'sorteo_app'));
    telefono(tester, 320, letra: 1.3);
    await abrir(tester, '/san/s-2');
    sinDesbordes(tester);
    expect(find.text('Empezar el san'), findsOneWidget);
    expect(find.text('Personas y fechas'), findsOneWidget);
    await cerrar(tester);
  });

  // 0.41.0 (F2/F3): la tira usa los puestos y la leyenda de la ronda: «Ya cobró · Debe · Próxima · Tú», y «Tú»
  // debajo del puesto propio.
  group('leyenda de las fechas', () {
    testWidgets('me queda una por cobrar: «Próxima», «Tú» bajo mi puesto y en la leyenda; nada ha cobrado',
        (WidgetTester tester) async {
      prepararReal(_sanEnMarcha('2030-01-15', '2030-02-15'));
      telefono(tester, 360);
      await abrir(tester, '/san/s-1');
      final Finder leyenda = find.byType(LeyendaRonda);
      expect(find.descendant(of: leyenda, matching: find.text('Próxima')), findsOneWidget);
      expect(find.descendant(of: leyenda, matching: find.text('Tú')), findsOneWidget);
      expect(find.descendant(of: leyenda, matching: find.text('Ya cobró')), findsNothing);
      expect(find.text('Tú'), findsNWidgets(2));
      expect(find.textContaining('Tú cobras en'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('ya pasaron todas: «Ya cobró» y «Tú», sin «Próxima»', (WidgetTester tester) async {
      prepararReal(_sanEnMarcha('2020-01-15', '2020-02-15'));
      telefono(tester, 360);
      await abrir(tester, '/san/s-1');
      final Finder leyenda = find.byType(LeyendaRonda);
      expect(find.descendant(of: leyenda, matching: find.text('Ya cobró')), findsOneWidget);
      expect(find.descendant(of: leyenda, matching: find.text('Tú')), findsOneWidget);
      expect(find.descendant(of: leyenda, matching: find.text('Próxima')), findsNothing);
      await cerrar(tester);
    });

    testWidgets('cobro hoy: «La 2 es hoy» y la 1 ya cobró', (WidgetTester tester) async {
      prepararReal(_sanEnMarcha('2020-01-15', _iso(DateTime.now())));
      telefono(tester, 360);
      await abrir(tester, '/san/s-1');
      expect(find.textContaining('La 2 es hoy'), findsOneWidget);
      final Finder leyenda = find.byType(LeyendaRonda);
      expect(find.descendant(of: leyenda, matching: find.text('Ya cobró')), findsOneWidget);
      expect(find.descendant(of: leyenda, matching: find.text('Próxima')), findsOneWidget);
      sinDesbordes(tester);
      await cerrar(tester);
    });
  });
}
