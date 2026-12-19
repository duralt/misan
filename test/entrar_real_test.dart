import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/real/principal_real.dart' show PantallaPrincipalReal;
import 'package:misan/main.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester) async {
    telefonoReal(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Future<void> pedirCorreo(WidgetTester tester, String correo) async {
    await tester.enterText(find.byType(TextField), correo);
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
  }

  testWidgets('sin sesión, cualquier ruta lleva a «Entra con tu correo»', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    await abrir(tester);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(find.textContaining('Google'), findsNothing);
    expect(find.textContaining('Apple'), findsNothing);
    await cerrar(tester);
  });

  test('correo vacío o sin @: «Escribe un correo válido.» y cero llamadas', () async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    expect(await sesionReal.pedir(''), isFalse);
    expect(sesionReal.error, 'Escribe un correo válido.');
    expect(await sesionReal.pedir('ana.ejemplo.com'), isFalse);
    expect(sesionReal.error, 'Escribe un correo válido.');
    expect(f.llamadas, isEmpty);
  });

  testWidgets('el código bueno abre la sesión y lleva a Inicio', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.vencerSesion();
    prepararReal(f);
    await abrir(tester);
    await pedirCorreo(tester, 'ana@ejemplo.com');
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(find.text('ana@ejemplo.com'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(sesionReal.actual?.correo, 'ana@ejemplo.com');
    // F24: sin sanes, Inicio es el bloque «Empieza tu primer san».
    expect(find.bySemanticsLabel('Empieza tu primer san'), findsOneWidget);
    expect(f.llamadas.where((String l) => l.startsWith('entrarConCodigo')).length, 1);
    await cerrar(tester);
  });

  testWidgets('código malo: enseña el mensaje del servidor y sigue en la pantalla', (WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    await abrir(tester);
    await pedirCorreo(tester, 'ana@ejemplo.com');
    await tester.enterText(find.byType(TextField), '999999');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Código incorrecto o vencido.'), findsOneWidget);
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(sesionReal.actual, isNull);
    await cerrar(tester);
  });

  testWidgets('sin red al pedir el código: «Sin conexión. Inténtalo otra vez.» y se puede reintentar',
      (WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    await abrir(tester);
    f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    await pedirCorreo(tester, 'ana@ejemplo.com');
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa tu correo'), findsOneWidget);
    await cerrar(tester);
  });

  test('dos toques seguidos en «Entrar»: una sola llamada', () async {
    final ServidorFalso f = ServidorFalso()..demora = const Duration(milliseconds: 10);
    prepararReal(f);
    expect(await sesionReal.pedir('ana@ejemplo.com'), isTrue);
    final Future<bool> a = sesionReal.entrar('123456');
    final Future<bool> b = sesionReal.entrar('123456');
    expect(await b, isFalse);
    expect(await a, isTrue);
    expect(f.llamadas.where((String l) => l.startsWith('entrarConCodigo')).length, 1);
  });

  testWidgets('«Pedir otro código» se activa a los 60 s', (WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    await abrir(tester);
    await pedirCorreo(tester, 'ana@ejemplo.com');
    expect(find.text('Pedir otro código'), findsNothing);
    await tester.pump(const Duration(seconds: 59));
    expect(find.text('Pedir otro código'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pedir otro código'), findsOneWidget);
    await tester.tap(find.text('Pedir otro código'));
    await tester.pump();
    await tester.pump();
    expect(f.llamadas.where((String l) => l.startsWith('pedirCodigo')).length, 2);
    // Vuelve la espera.
    expect(find.text('Pedir otro código'), findsNothing);
    await cerrar(tester);
    // El aviso «Te mandamos otro código» deja un reloj de 3 s: se deja correr.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('doble toque en «Entrar» en la pantalla: una sola llamada', (WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    await abrir(tester);
    await pedirCorreo(tester, 'ana@ejemplo.com');
    f.demora = const Duration(milliseconds: 100);
    await tester.enterText(find.byType(TextField), '999999');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    await tester.tap(find.text('Entrar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(f.llamadas.where((String l) => l.startsWith('entrarConCodigo')).length, 1);
    await cerrar(tester);
    await tester.pump(const Duration(seconds: 61));
  });

  // Desde 0.18.2 «/u/<clave>» es la invitación real y «/invitacion», «Te invitaron» (véase
  // invitacion_real_test.dart).
  for (final String ruta in <String>['/invitacion', '/u', '/registro']) {
    testWidgets('modo real sin sesión: $ruta lleva a Entrar y no enseña nada de la maqueta',
        (WidgetTester tester) async {
      prepararReal(ServidorFalso());
      telefonoReal(tester);
      await tester.pumpWidget(MisanApp(rutaInicial: ruta));
      await tester.pumpAndSettle();
      expect(find.text('Entra con tu correo'), findsOneWidget);
      expect(find.textContaining('San de la oficina'), findsNothing);
      expect(find.textContaining('invitación'), findsNothing);
      await cerrar(tester);
    });

    if (ruta != '/invitacion')
    testWidgets('modo real con sesión: $ruta lleva a Inicio y no enseña nada de la maqueta',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      telefonoReal(tester);
      await tester.pumpWidget(MisanApp(rutaInicial: ruta));
      await tester.pumpAndSettle();
      // Llega a las pestañas del modo real (Inicio o Sanes), con su barra de abajo.
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(PantallaPrincipalReal), findsOneWidget);
      expect(find.textContaining('San de la oficina'), findsNothing);
      await cerrar(tester);
    });
  }
}
