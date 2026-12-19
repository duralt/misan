import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/persona_real.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    telefonoReal(tester);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Finder campo(String etiqueta) => find.widgetWithText(TextField, etiqueta);

  testWidgets('persona sin nombre: pide datos y guarda con una sola llamada a cambiar', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester);
    expect(find.text('Tus datos'), findsOneWidget);
    await tester.enterText(campo('Nombre'), 'Ana');
    await tester.enterText(campo('Apellido'), 'Pérez');
    await tester.pump();
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    f.demora = const Duration(milliseconds: 50);
    // Doble toque: una sola llamada.
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    await tester.tap(find.text('Continuar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(f.llamadas.where((String l) => l.startsWith('cambiar')).length, 1);
    expect(f.tablas['personas']!.first['nombre'], 'Ana');
    expect(f.tablas['personas']!.first['apellido'], 'Pérez');
    expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('nombre de 61 letras: el botón no deja y no se llama', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester);
    await tester.enterText(campo('Nombre'), 'A' * 61);
    await tester.enterText(campo('Apellido'), 'Pérez');
    await tester.pump();
    await tester.tap(find.text('Continuar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(f.llamadas.where((String l) => l.startsWith('cambiar')), isEmpty);
    expect(find.textContaining('máximo 60'), findsOneWidget);
    await cerrar(tester);
  });

  test('guardarNombre con 61 letras no llama al servidor', () async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await expectLater(guardarNombre('A' * 61, 'Pérez'), throwsA(isA<ErrorDeServidor>()));
    await expectLater(guardarNombre('Ana', ''), throwsA(isA<ErrorDeServidor>()));
    expect(f.llamadas, isEmpty);
  });

  testWidgets('lista vacía: «Empieza tu primer san» con sus tres caminos y el aviso fijo', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester);
    expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
    expect(find.bySemanticsLabel('Empieza tu primer san'), findsOneWidget);
    expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
    expect(find.text('Versión de prueba'), findsNothing);
    expect(find.text('Dividir un número llega después.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con sanes los muestra por nombre', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando'));
    prepararReal(f);
    await abrir(tester);
    expect(find.text('San de ejemplo'), findsOneWidget);
    expect(find.bySemanticsLabel('Empieza tu primer san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sin red al abrir: dice «Sin conexión» y deja reintentar', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    await abrir(tester);
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el perfil enseña nombre y correo; «Cerrar sesión» pide confirmación y vuelve a «Tu correo»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.text('Ana Pérez'), findsWidgets);
    expect(find.text('ana@ejemplo.com'), findsWidgets);
    // Con la fila del celular, «Cerrar sesión» queda más abajo: se baja hasta verlo.
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(sesionReal.actual, isNotNull);
    expect(f.llamadas, isNot(contains('salir')));
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cerrar sesión')));
    await tester.pumpAndSettle();
    expect(sesionReal.actual, isNull);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(f.llamadas, contains('salir'));
    await cerrar(tester);
  });

  testWidgets('sesión vencida a mitad de «Tus datos»: vuelve a Entrar y no se pierde lo escrito',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester);
    await tester.enterText(campo('Nombre'), 'Ana');
    await tester.pump();
    f.vencerSesion();
    await tester.pumpAndSettle();
    expect(find.text('Entra con tu correo'), findsOneWidget);
    // Entra otra vez.
    await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sesión vencida en la lectura de sanes al abrir Inicio', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    telefonoReal(tester);
    f.demora = const Duration(milliseconds: 10);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pump(const Duration(milliseconds: 15));
    // miPersona ya respondió; la siguiente llamada es la de los sanes.
    f.fallarCon(ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true));
    await tester.pumpAndSettle();
    expect(sesionReal.actual, isNull);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(find.text('Tu sesión venció. Entra otra vez.'), findsOneWidget);
    expect(find.textContaining('Hola'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sesión vencida al guardar «Tus datos»: va a Entrar y no se pierde lo escrito',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester);
    await tester.enterText(campo('Nombre'), 'Ana');
    await tester.enterText(campo('Apellido'), 'Pérez');
    await tester.pump();
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    f.fallarCon(ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(sesionReal.actual, isNull);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(find.text('Tu sesión venció. Entra otra vez.'), findsOneWidget);
    expect(f.tablas['personas']!.first['nombre'], '');
    // Vuelve a entrar y lo escrito sigue ahí.
    await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Pérez'), findsOneWidget);
    await cerrar(tester);
  });
}
