import 'dart:ui' show Size;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';

void main() {
  void pantalla(WidgetTester tester, Size tam) {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  void telefono(WidgetTester tester) => pantalla(tester, const Size(390, 844));

  Future<void> abrir(WidgetTester tester, String ruta) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Desmonta la app para que se cancelen los relojes de las pantallas.
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets('arranca en Inicio', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pumpAndSettle();
    expect(find.text('Mis sanes'), findsOneWidget);
  });

  testWidgets('la pestaña Sanes lista el san de la oficina', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Sanes'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('San de la oficina'), findsWidgets);
  });

  testWidgets('la pestaña Perfil muestra la cuenta de cobro', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Perfil'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta de cobro'), findsOneWidget);
  });

  // Todas las rutas, viejas y nuevas, a 390×844 y a 320×640, sin excepciones ni desbordes.
  const List<String> rutas = <String>[
    '/',
    '/sanes',
    '/pagos',
    '/perfil',
    '/san/oficina',
    '/san/familiar',
    '/cuotas',
    '/cambio',
    '/recordatorios',
    '/validar',
    '/pagar',
    '/cuenta',
    '/nuevo',
    '/avisos',
    '/orden',
    '/bienvenida',
    '/registro/telefono',
    '/registro/codigo',
    '/registro/datos',
    '/registro/cuenta',
    '/registro/terminos',
    '/registro/seguridad',
    '/bloqueo',
    '/unirme',
    '/miembro',
    '/notificaciones',
    '/estado',
    '/terminos',
    '/invitar',
    '/invitacion',
    '/u/K7M2QX9P',
    '/san/primas',
  ];
  const Map<String, Size> tamanos = <String, Size>{
    '390x844': Size(390, 844),
    '320x640': Size(320, 640),
  };
  for (final MapEntry<String, Size> t in tamanos.entries) {
    for (final String ruta in rutas) {
      testWidgets('abre $ruta a ${t.key}', (WidgetTester tester) async {
        pantalla(tester, t.value);
        await abrir(tester, ruta);
        expect(tester.takeException(), isNull);
        await cerrar(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('registro: un teléfono inválido mantiene el botón apagado',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/registro/telefono');
    bool encendido() => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviarme el código'))
        .onPressed != null;
    expect(encendido(), isFalse);
    await tester.enterText(find.byType(TextField), '8005550123');
    await tester.pump();
    expect(find.text('Usa un número dominicano (809, 829 u 849).'), findsOneWidget);
    expect(encendido(), isFalse);
    await tester.enterText(find.byType(TextField), '80955');
    await tester.pump();
    expect(encendido(), isFalse);
    await tester.enterText(find.byType(TextField), '8095550123');
    await tester.pump();
    expect(encendido(), isTrue);
    await cerrar(tester);
  });

  testWidgets('registro: el código 000000 no pasa', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/registro/codigo');
    await tester.enterText(find.byType(TextField), '000000');
    await tester.pump();
    await tester.tap(find.text('Verificar código'));
    await tester.pump();
    expect(find.text('Ese código no es correcto. Te quedan 2 intentos.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('nuevo san: el botón sigue apagado sin nombre ni cuota',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/nuevo');
    bool encendido(String texto) => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, texto))
        .onPressed != null;
    expect(encendido('Seguir'), isFalse);
    await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
    await tester.pump();
    expect(encendido('Seguir'), isFalse);
    await tester.enterText(find.byType(TextField).last, '1500');
    await tester.pump();
    expect(encendido('Seguir'), isTrue);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Crear san'), findsOneWidget);
    expect(encendido('Crear san'), isTrue);
    await cerrar(tester);
  });

  testWidgets('invitación: Sí, entro y No, gracias están en la tarjeta',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/u/K7M2QX9P');
    expect(find.text('Sí, entro'), findsOneWidget);
    expect(find.text('No, gracias'), findsOneWidget);
    expect(find.textContaining('te invitó a formar parte de'), findsOneWidget);
    await cerrar(tester);
  });

  test('estado: pedir otra captura pasa la cuota a pendiente', () {
    final EstadoApp e = EstadoApp();
    e.pedirOtraCaptura(Gente.wanda);
    final CuotaMiembro c =
        e.cuotasOficina.firstWhere((CuotaMiembro q) => q.miembro == Gente.wanda);
    expect(c.estado, EstadoCuota.pendiente);
    expect(c.detalle, 'Le pediste otra captura');
    expect(e.debenOficina, 4);
  });
}
