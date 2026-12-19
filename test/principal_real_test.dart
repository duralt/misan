import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/nuevo.dart';
import 'package:misan/real/sesion_real.dart' show guardarInvitacion, usarAlmacenDeInvitacion;
import 'package:misan/tema.dart';
import 'package:misan/widgets/banda.dart';
import 'package:misan/widgets/grupo.dart';
import 'package:misan/widgets/marco_escritorio.dart';
import 'package:misan/widgets/piezas_telefono.dart';
import 'package:misan/widgets/tarjeta_san.dart';
import 'package:misan/version/version.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  // En computadora (desde 1024 px) se navega con el riel: no hay barra de abajo.
  Future<void> pestana(WidgetTester tester, String nombre) async {
    final Finder barra = find.byWidgetPredicate((Widget w) => w is NavigationBar || w is RielEscritorio);
    await tester.tap(find.descendant(of: barra, matching: find.text(nombre)));
    await tester.pumpAndSettle();
  }

  tearDown(() => apariencia.elegirModo(ThemeMode.system));

  testWidgets('Inicio real: cabecera «Hola, Ana» sobre el papel, barra de 4 pestañas y sus vacíos',
      (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefonoReal(tester);
    await abrir(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    for (final String n in <String>['Inicio', 'Sanes', 'Pagos', 'Perfil']) {
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(n)), findsOneWidget, reason: n);
    }
    // 0.37.0: sin banda; «Hola,» y el nombre en la cabecera, que el lector dice de una vez como encabezado.
    expect(find.byType(BandaPestana), findsNothing);
    expect(find.byType(CabeceraPestana), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Hola, Ana')), containsSemantics(isHeader: true));
    // F24: sin nada, un solo bloque con tres caminos (ya no «Nada por ahora» y «Todavía no estás en ningún san»).
    expect(find.text('Nada por ahora'), findsNothing);
    expect(find.text('Empieza tu primer san'), findsOneWidget);
    expect(find.bySemanticsLabel('Empieza tu primer san'), findsOneWidget);
    expect(find.text('Empezar un san nuevo'), findsOneWidget);
    expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
    expect(find.text('Unirme con un código'), findsOneWidget);
    expect(find.text('Probar números en la calculadora'), findsOneWidget);
    // 0.41.2: la ronda con su frase, bajo la calculadora.
    expect(find.text('Chin a chin, todos llegan.'), findsOneWidget);
    expect(find.text('Aquí verás cuánto pones y cuándo cobras.'), findsOneWidget);
    expect(find.byType(Fila), findsWidgets);
    await cerrar(tester);
  });

  testWidgets('con un san del servidor sale su fila', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.text('San de ejemplo'), findsOneWidget);
    // 0.37.0: el estado va en una píldora junto al nombre, dentro de la tarjeta del san.
    expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('En marcha')), findsNothing); // F52: «En marcha» sin píldora
    expect(find.text('Todavía no estás en ningún san.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«Nuevo san» ofrece «Crear un san» y «Unirme con un código»; la campana, la pantalla de Avisos',
      (WidgetTester tester) async {
    // Con una invitación sin terminar en Inicio ya no es «primera vez» (esa tiene sus tres caminos a la vista).
    usarAlmacenDeInvitacion(AlmacenEnMemoria());
    guardarInvitacion('K7M2QX9P');
    addTearDown(() => usarAlmacenDeInvitacion(const AlmacenNulo()));
    prepararReal(servidorConSesion());
    telefonoReal(tester);
    await abrir(tester);
    await tester.tap(find.text('Nuevo san'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Unirme con un código')), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Pasar un san que ya empezó')), findsOneWidget);
    await tester.tap(find.text('Empezar un san nuevo'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaNuevoSan), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaNuevoSan), findsNothing);
    await tester.tap(find.byTooltip('Avisos'));
    await tester.pumpAndSettle();
    expect(find.text('No tienes avisos.'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await cerrar(tester);
  });

  testWidgets('las 4 pestañas no llegan a ninguna pantalla de la maqueta', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefonoReal(tester);
    await abrir(tester);
    await pestana(tester, 'Sanes');
    expect(find.text('Aquí verás tus sanes'), findsOneWidget);
    expect(find.text('Todavía no estás en ninguno.'), findsOneWidget);
    await pestana(tester, 'Pagos');
    expect(find.text('Nada por ahora'), findsOneWidget);
    expect(find.text('Cuando tengas cuotas que pagar o pagos que confirmar, salen aquí.'), findsOneWidget);
    await pestana(tester, 'Perfil');
    expect(find.text('Tu cuenta'), findsOneWidget);
    await pestana(tester, 'Inicio');
    for (final String t in <String>['San de la oficina', 'San de Contabilidad', 'Yokasta', 'Demostración']) {
      expect(find.textContaining(t), findsNothing, reason: t);
    }
    await cerrar(tester);
  });

  testWidgets('Perfil: iniciales, nombre, correo, versión y cambiar el nombre guarda con una sola llamada',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    telefonoReal(tester);
    // Más alto: con la fila del celular y la de «Avisos por WhatsApp», la versión queda abajo.
    tester.view.physicalSize = const Size(390, 2000);
    await abrir(tester, '/perfil');
    expect(find.text('AP'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsWidgets);
    expect(find.text('ana@ejemplo.com'), findsWidgets);
    expect(find.text('Tu cuenta'), findsOneWidget);
    expect(find.text('Apariencia'), findsWidgets);
    expect(find.text('$textoVersion · versión conectada de prueba'), findsOneWidget);
    await tester.tap(find.text('Nombre'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Beatriz');
    await tester.pump();
    f.demora = const Duration(milliseconds: 50);
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    await tester.tap(find.text('Guardar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(f.llamadas.where((String l) => l.startsWith('cambiar')).length, 1);
    expect(find.text('Beatriz Pérez'), findsWidgets);
    expect(find.text('Tus datos'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Apariencia se abre desde Perfil dentro del modo real', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefonoReal(tester);
    tester.view.physicalSize = const Size(390, 1600);
    await abrir(tester, '/perfil');
    await tester.tap(find.text('Apariencia').last);
    await tester.pumpAndSettle();
    expect(find.text('Color de la app'), findsOneWidget);
    await cerrar(tester);
  });

  for (final ThemeMode modo in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
    for (final Size tam in const <Size>[Size(360, 640), Size(1280, 800)]) {
      testWidgets('sin desbordes en $modo a ${tam.width.toInt()}×${tam.height.toInt()}', (WidgetTester tester) async {
        final ServidorFalso f = servidorConSesion();
        ponerSanDeEjemplo(f, nombre: 'San de ejemplo con un nombre bastante largo para probar el ancho');
        prepararReal(f);
        apariencia.elegirModo(modo);
        tester.view.physicalSize = tam;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await abrir(tester);
        expect(tester.takeException(), isNull);
        for (final String n in <String>['Sanes', 'Pagos', 'Perfil', 'Inicio']) {
          await pestana(tester, n);
          expect(tester.takeException(), isNull, reason: n);
        }
        await cerrar(tester);
      });
    }
  }
}
