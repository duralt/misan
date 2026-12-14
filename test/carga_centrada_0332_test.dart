import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/bienvenida.dart';

/// 0.33.2: la marca de la pantalla de carga queda centrada; sube a su sitio solo al pasar a la bienvenida.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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

  void pantalla(WidgetTester tester, Size tam) {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  for (final Size tam in const <Size>[Size(390, 844), Size(360, 640)]) {
    testWidgets('al cargar, la marca está en el centro de la pantalla ${tam.width.toInt()}x${tam.height.toInt()}',
        (WidgetTester tester) async {
      pantalla(tester, tam);
      await tester.pumpWidget(const MisanApp());
      await tester.pump(const Duration(milliseconds: 200));
      final double centro = tester.getCenter(find.byType(BloqueMarca)).dy;
      expect(centro, closeTo(tam.height / 2, 1));
      await cerrar(tester);
    });

    testWidgets('el splash termina donde la bienvenida pone la marca ${tam.width.toInt()}x${tam.height.toInt()}',
        (WidgetTester tester) async {
      pantalla(tester, tam);
      await tester.pumpWidget(const MisanApp());
      // Cumple la vuelta de 1 s y deja que la marca suba (300 ms).
      await tester.pump(const Duration(milliseconds: 1001));
      await tester.pump(const Duration(milliseconds: 320));
      final List<Offset> centros = <Offset>[
        for (final Element e in find.byType(BloqueMarca).evaluate()) tester.getCenter(find.byWidget(e.widget)),
      ];
      expect(centros, isNotEmpty);
      await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 3));
      expect(find.text('Crear mi cuenta'), findsOneWidget);
      final double finalBienvenida = tester.getCenter(find.byType(BloqueMarca)).dy;
      for (final Offset c in centros) {
        expect(c.dy, closeTo(finalBienvenida, 1.5));
      }
      await cerrar(tester);
    });
  }

  testWidgets('con «reducir movimiento» el splash pasa directo, sin subir', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 844));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const MisanApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getCenter(find.byType(BloqueMarca)).dy, closeTo(422, 1));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3));
    expect(find.text('Crear mi cuenta'), findsOneWidget);
    await cerrar(tester);
  });

  test('el cargador de web/index.html ya no reserva 204 px abajo', () {
    final String html = File('web/index.html').readAsStringSync();
    expect(html, isNot(contains('204px')));
    expect(html, contains('padding-bottom: calc(16px + env(safe-area-inset-bottom))'));
    // 0.34.4: el hueco de 112 px lo ocupan «MiSan» y el lema (24 px bajo la marca, 8 px entre sí, como el splash).
    expect(html, contains('#cargador .palabra { display: block; margin-top: 24px;'));
    expect(html, contains('#cargador .lema { display: block; margin-top: 8px;'));
  });

  test('la bienvenida sigue reservando su alto de botones (el splash ya no lo reserva)', () {
    expect(PantallaBienvenida.altoAbajo, 204);
    final String splash = File('lib/pantallas/splash.dart').readAsStringSync();
    expect(splash, isNot(contains('SizedBox(height: PantallaBienvenida.altoAbajo - 16)')));
  });
}
