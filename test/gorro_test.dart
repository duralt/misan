import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/marca.dart';

/// 0.16.1: el gorro de Navidad nuevo (cono, doblez, borde de piel y pompón).
void main() {
  final GlobalKey llave = GlobalKey();

  Widget app(double tam, {bool navidad = true, bool sinAnimar = false, Color fondo = Colors.black}) => MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        builder: (BuildContext c, Widget? w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: sinAnimar),
          child: w!,
        ),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: llave,
              child: ColoredBox(
                color: fondo,
                child: SizedBox(
                  width: 400,
                  height: 400,
                  child: Center(child: MarcaMiSan(tam: tam, navidad: navidad)),
                ),
              ),
            ),
          ),
        ),
      );

  /// El color del pixel (x, y) del recuadro de 400 × 400.
  Future<List<int>> pixel(WidgetTester tester, double x, double y) async {
    final RenderRepaintBoundary r =
        llave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    late List<int> rgba;
    await tester.runAsync(() async {
      final ui.Image img = await r.toImage();
      final ByteData d = (await img.toByteData())!;
      final int i = (y.floor() * img.width + x.floor()) * 4;
      rgba = <int>[d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2)];
    });
    return rgba;
  }

  // Cifras a mano, en la rejilla de 192 de la marca. El pompón está en (110, 68) del gorro; el
  // gorro gira 14° alrededor de (50, 60), se corre (104, -50) y se achica a 192/200:
  //   x = 50 + 60·cos14° − 8·sin14° = 106.28    y = 60 + 60·sin14° + 8·cos14° = 82.28
  //   (106.28 + 104, 82.28 − 50) × 0.96 = (201.87, 30.99)  → fuera del cuadro por la derecha.
  // Un punto del cono, (60, 35): gira a (65.75, 38.16), y queda en (162.96, −11.36): por arriba.
  const double pomponX = 201.87;
  const double pomponY = 30.99;
  const double conoX = 162.96;
  const double conoY = -11.36;

  for (final double tam in <double>[24, 40, 150]) {
    testWidgets('el gorro sobresale del cuadro y no se recorta a $tam px',
        (WidgetTester tester) async {
      await tester.pumpWidget(app(tam));
      final double k = tam / 192;
      final double o = (400 - tam) / 2;
      final List<int> pompon = await pixel(tester, o + pomponX * k, o + pomponY * k);
      expect(pompon.every((int c) => c > 200), isTrue, reason: 'pompón blanco $pompon');
      final List<int> cono = await pixel(tester, o + conoX * k, o + conoY * k);
      expect(cono[0], greaterThan(200), reason: 'cono rojo $cono');
      expect(cono[1], lessThan(120), reason: 'cono rojo $cono');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('sobre una superficie clara el pompón blanco lleva contorno (0.16.3)',
      (WidgetTester tester) async {
    await tester.pumpWidget(app(150, fondo: Colors.white));
    final double k = 150 / 192;
    final double o = (400 - 150) / 2;
    // El borde del pompón: centro (201.87, 30.99) y radio 12 × 0.96 = 11.52 en la rejilla de 192.
    int masOscuro = 255;
    for (final double dx in <double>[-0.6, 0, 0.6]) {
      final List<int> p = await pixel(tester, o + (201.87 + 11.52 + dx) * k, o + 30.99 * k);
      final int m = p.reduce((int a, int b) => a < b ? a : b);
      if (m < masOscuro) masOscuro = m;
    }
    expect(masOscuro, lessThan(235), reason: 'sin contorno el borde se pierde en el blanco');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sin navidad no hay gorro en esos mismos puntos', (WidgetTester tester) async {
    await tester.pumpWidget(app(150, navidad: false));
    final double k = 150 / 192;
    final double o = (400 - 150) / 2;
    expect(await pixel(tester, o + pomponX * k, o + pomponY * k), <int>[0, 0, 0]);
    expect(await pixel(tester, o + conoX * k, o + conoY * k), <int>[0, 0, 0]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('con «reducir movimiento» el gorro es el mismo', (WidgetTester tester) async {
    await tester.pumpWidget(app(150, sinAnimar: true));
    final double k = 150 / 192;
    final double o = (400 - 150) / 2;
    final List<int> pompon = await pixel(tester, o + pomponX * k, o + pomponY * k);
    expect(pompon.every((int c) => c > 200), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  test('la temporada: del 1 de diciembre al 6 de enero', () {
    expect(esTemporadaNavidad(DateTime(2026, 11, 30)), isFalse);
    expect(esTemporadaNavidad(DateTime(2026, 12, 1)), isTrue);
    expect(esTemporadaNavidad(DateTime(2027, 1, 6)), isTrue);
    expect(esTemporadaNavidad(DateTime(2027, 1, 7)), isFalse);
    expect(esTemporadaNavidad(DateTime(2027, 7, 1)), isFalse);
  });

  testWidgets('la marca sigue llamándose «MiSan» para el lector de pantalla',
      (WidgetTester tester) async {
    await tester.pumpWidget(app(44));
    expect(find.bySemanticsLabel('MiSan'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
