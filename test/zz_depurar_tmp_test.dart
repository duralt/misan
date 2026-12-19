import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'nuevo_ayuda.dart';

void main() {
  testWidgets('depurar 320', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
    await tester.pumpAndSettle();
    void ver(String paso) {
      final String t = find.byType(Text, skipOffstage: false).evaluate().map((e) => (e.widget as Text).data ?? '').where((s) => s.startsWith('Pregunta') || s.startsWith('¿') || s == 'Atrás' || s == 'Seguir' || s.startsWith('Así')).join(' | ');
      // ignore: avoid_print
      print('DEP $paso => $t');
    }
    await tocarTexto(tester, 'Crear un san'); ver('a');
    await escribirCampo(tester, 'Nombre del san', 'X'); await seguirPregunta(tester); ver('nombre');
    await tocarTexto(tester, 'No, cada quien lleva los números que quiera'); ver('modal');
    await escribirCampo(tester, 'Cada número paga (RD\$)', '1000'); await seguirPregunta(tester); ver('cuota');
    await tocarTexto(tester, 'Quincenal'); await seguirPregunta(tester); ver('frec');
    await seguirPregunta(tester); ver('primero');
    await seguirPregunta(tester); ver('cuantas');
    await tocarTexto(tester, 'Varios en la misma fecha'); ver('varios');
    await tocarTexto(tester, '10 por fecha · 10 fechas'); ver('10');
    if (find.text('¿Cómo se decide quién cobra primero?').evaluate().isNotEmpty) { await tocarTexto(tester, 'Que lo sortee la app'); ver('orden'); }
    // ignore: avoid_print
    print('DEP sintope=${find.text('Sin tope').evaluate().isNotEmpty}');
    if (find.text('Sin tope').evaluate().isNotEmpty) { await tocarTexto(tester, 'Sin tope'); } else {
      final Finder hasta = find.textContaining('Hasta ').first;
      await tester.ensureVisible(hasta); await tester.pumpAndSettle(); await tester.tap(hasta); await tester.pumpAndSettle(); }
    ver('maximo');
    await tocarTexto(tester, 'Cada quien elige al entrar'); ver('elige');
    await tocarTexto(tester, 'Directo a quien cobra'); ver('directo');
    await tocarTexto(tester, 'No'); ver('no');
  });
}
