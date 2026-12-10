import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader, LogicalKeyboardKey, TextInputAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/inicio.dart';
import 'package:misan/sin_terminar.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/teclado.dart';

/// 0.15.6: pantalla ancha en columna, lector de pantalla, teclado físico y letra al 200 %.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Future<void> cargar(String familia, List<String> archivos) async {
      final FontLoader l = FontLoader(familia);
      for (final String a in archivos) {
        l.addFont(Future<ByteData>.value(
            ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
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

  tearDown(() {
    rolesDePrueba = null;
    estado.limpiarRevisiones();
    sinTerminar.usarAlmacen(AlmacenEnMemoria());
  });

  void ventana(WidgetTester tester, double ancho, double alto) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  group('1 · pantalla ancha: una columna centrada de 640', () {
    testWidgets('a 1100×800 Inicio mide 640 y está centrada; a 390 ocupa todo',
        (WidgetTester tester) async {
      ventana(tester, 1100, 800);
      await abrir(tester, '/inicio');
      expect(tester.getSize(find.byType(PantallaInicio)).width, 640);
      expect(tester.getCenter(find.byType(PantallaInicio)).dx, closeTo(550, 0.5));
      // Dentro de la columna, MediaQuery dice 640: nada se calcula con la ventana.
      final BuildContext dentro = tester.element(find.byType(PantallaInicio));
      expect(MediaQuery.sizeOf(dentro).width, 640);
      await cerrar(tester);

      ventana(tester, 390, 844);
      await abrir(tester, '/inicio');
      expect(tester.getSize(find.byType(PantallaInicio)).width, 390);
      expect(tester.getTopLeft(find.byType(PantallaInicio)).dx, 0);
      await cerrar(tester);
    });

    testWidgets('en 640 justos (teléfono grande) no cambia nada', (WidgetTester tester) async {
      ventana(tester, 640, 844);
      await abrir(tester, '/inicio');
      expect(tester.getSize(find.byType(PantallaInicio)).width, 640);
      expect(find.byType(ColumnaCentrada), findsOneWidget);
      expect(tester.getTopLeft(find.byType(PantallaInicio)).dx, 0);
      await cerrar(tester);
    });

    testWidgets('las hojas y los avisos quedan dentro de la columna', (WidgetTester tester) async {
      ventana(tester, 1100, 800);
      await abrir(tester, '/inicio');
      final BuildContext contexto = tester.element(find.byType(PantallaInicio));
      avisar(contexto, 'Aviso de prueba');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final Rect aviso = tester.getRect(find.byType(SnackBar));
      expect(aviso.left, greaterThanOrEqualTo(230));
      expect(aviso.right, lessThanOrEqualTo(870));
      await tester.pump(const Duration(seconds: 4));
      await cerrar(tester);
    });
  });

  group('2 · lector de pantalla', () {
    testWidgets('en Inicio, «Te toca» y «Para organizar» son encabezados',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      ventana(tester, 390, 2400);
      await abrir(tester, '/inicio');
      expect(tester.getSemantics(find.text('Te toca')), containsSemantics(isHeader: true));
      expect(find.textContaining('Para organizar ('), findsOneWidget);
      expect(tester.getSemantics(find.textContaining('Para organizar (')),
          containsSemantics(isHeader: true));
      await cerrar(tester);
      h.dispose();
    });

    testWidgets('el aviso se anuncia como región viva', (WidgetTester tester) async {
      ventana(tester, 390, 844);
      await abrir(tester, '/inicio');
      avisar(tester.element(find.byType(PantallaInicio)), 'Algo pasó');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
          find.descendant(
              of: find.byType(SnackBar),
              matching: find.byWidgetPredicate(
                  (Widget w) => w is Semantics && w.properties.liveRegion == true)),
          findsWidgets);
      await tester.pump(const Duration(seconds: 4));
      await cerrar(tester);
    });

    testWidgets('el teclado del PIN apagado sigue en el árbol, como deshabilitado',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(
          body: TecladoPin(activo: false, alDigito: (String _) {}, alBorrar: () {}),
        ),
      ));
      expect(find.bySemanticsLabel('5'), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('5')),
          containsSemantics(isButton: true, hasEnabledState: true, isEnabled: false));
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(
          body: TecladoPin(alDigito: (String _) {}, alBorrar: () {}),
        ),
      ));
      expect(tester.getSemantics(find.bySemanticsLabel('5')),
          containsSemantics(isButton: true, hasEnabledState: true, isEnabled: true));
      h.dispose();
    });
  });

  group('3 · teclado físico', () {
    testWidgets('en el PIN, escribir 1234 con el teclado lo completa y Retroceso borra',
        (WidgetTester tester) async {
      final List<String> pin = <String>[];
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(
          body: TecladoPin(
            alDigito: pin.add,
            alBorrar: () => pin.isEmpty ? null : pin.removeLast(),
          ),
        ),
      ));
      await tester.pump();
      for (final LogicalKeyboardKey k in <LogicalKeyboardKey>[
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.numpad3,
        LogicalKeyboardKey.digit4,
      ]) {
        await tester.sendKeyEvent(k);
      }
      expect(pin.join(), '1234');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      expect(pin.join(), '123');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(pin.join(), '123');
    });

    testWidgets('el PIN de entrar se llena con el teclado físico', (WidgetTester tester) async {
      ventana(tester, 390, 844);
      await abrir(tester, '/entrar/pin');
      for (final LogicalKeyboardKey k in <LogicalKeyboardKey>[
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ]) {
        await tester.sendKeyEvent(k);
      }
      await tester.pump();
      final SemanticsHandle h = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel('4 de 6 dígitos'), findsOneWidget);
      h.dispose();
      await cerrar(tester);
    });

    testWidgets('Enter en el correo hace lo mismo que «Enviarme el código»',
        (WidgetTester tester) async {
      ventana(tester, 390, 844);
      await abrir(tester, '/entrar/correo');
      await tester.enterText(find.byType(TextField), 'yokasta@gmail.com');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Escribe el código que te llegó a y•••@gmail.com'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Enter en el código hace lo mismo que «Verificar código»',
        (WidgetTester tester) async {
      ventana(tester, 390, 844);
      await abrir(tester, '/registro/codigo');
      await tester.enterText(find.byType(TextField), '000000');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('Ese código no es correcto. Te quedan 2 intentos.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Enter en el celular válido sigue al código', (WidgetTester tester) async {
      ventana(tester, 390, 844);
      await abrir(tester, '/registro/telefono');
      await tester.enterText(find.byType(TextField), '8095550123');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Verificar código'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('4 · letra al 200 %', () {
    // (nombre, ruta, argumentos, botón principal o nulo)
    final List<(String, String, Object?, String?)> casos = <(String, String, Object?, String?)>[
      ('Bienvenida', '/bienvenida', null, 'Crear mi cuenta'),
      ('Registro: método', '/registro', null, null),
      ('Registro: código', '/registro/codigo', null, 'Verificar código'),
      ('Registro: PIN', '/registro/seguridad', null, null),
      ('Inicio', '/inicio', null, null),
      ('Sanes', '/sanes', null, 'Nuevo san'),
      ('Pagos', '/pagos', null, 'Descargar estado de cuenta'),
      ('Perfil', '/perfil', null, 'Cerrar sesión'),
      ('San de turnos: Turnos', '/san', null, null),
      ('San de turnos: Cuotas', '/cuotas', null, null),
      ('San por números', '/san/contabilidad', null, null),
      ('San que se rifa', '/san/barrio', null, null),
      ('Confirmar pagos', '/validar', null, null),
      ('Invitación', '/invitacion', null, 'Sí, entro'),
      ('Nuevo san: primera pregunta', '/nuevo', null, 'Crear un san'),
      ('Armar', '/armar', null, null),
    ];

    for (final (String nombre, String ruta, Object? _, String? boton) in casos) {
      testWidgets('$nombre: sin desbordes y con el botón principal entero',
          (WidgetTester tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        ventana(tester, 390, 844);
        await abrir(tester, ruta);
        expect(tester.takeException(), isNull, reason: nombre);
        if (boton != null) {
          if (find.text(boton).evaluate().isEmpty) {
            await tester.scrollUntilVisible(find.text(boton), 300,
                scrollable: find.byType(Scrollable).first);
          }
          final Finder b = find.text(boton).first;
          await tester.ensureVisible(b);
          await tester.pump();
          final Rect r = tester.getRect(b);
          expect(r.left, greaterThanOrEqualTo(0), reason: nombre);
          expect(r.right, lessThanOrEqualTo(390), reason: nombre);
          expect(r.top, greaterThanOrEqualTo(0), reason: nombre);
          expect(r.bottom, lessThanOrEqualTo(844), reason: nombre);
        }
        expect(tester.takeException(), isNull, reason: nombre);
        await tester.pump(const Duration(seconds: 4));
        await cerrar(tester);
      });
    }

    testWidgets('Confirmar pagos: el visor uno por uno', (WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      ventana(tester, 390, 844);
      await abrir(tester, '/validar');
      await tester.ensureVisible(find.text('Por revisar').first);
      await tester.pump();
      await tester.tap(find.text('Por revisar').first, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Me llegó'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final Rect r = tester.getRect(find.text('Me llegó'));
      expect(r.right, lessThanOrEqualTo(390));
      expect(r.bottom, lessThanOrEqualTo(844));
      await cerrar(tester);
    });

    testWidgets('la app no fija la escala de letra', (WidgetTester tester) async {
      final String fuente = File('lib/main.dart').readAsStringSync();
      expect(fuente.contains('TextScaler.linear'), isFalse);
      expect(fuente.contains('textScaleFactor'), isFalse);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      ventana(tester, 390, 844);
      await abrir(tester, '/inicio');
      expect(MediaQuery.textScalerOf(tester.element(find.byType(PantallaInicio))).scale(10),
          closeTo(20, 0.01));
      await cerrar(tester);
    });
  });
}
