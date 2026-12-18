import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/tema.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.36.2: «Entrar» con la marca de MiSan (maqueta en docs/maquetas/entrar).
void main() {
  void ventana(WidgetTester tester, double ancho, double alto, {double teclado = 0}) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = FakeViewPadding(bottom: teclado);
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Finder tarjeta() => find.ancestor(of: find.text('Entra con tu correo'), matching: find.byType(Container)).last;

  Color colorDe(WidgetTester tester, String texto) =>
      tester.widget<Text>(find.text(texto)).style!.color!;

  testWidgets('se leen la marca, el lema, el título, el campo y el botón; el botón va bajo el campo, dentro de la tarjeta',
      (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 390, 844);
    await abrir(tester);
    expect(find.text('MiSan'), findsOneWidget);
    expect(find.text(lemaMiSan), findsOneWidget);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(find.text('Enviarme el código'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Correo'), findsOneWidget);
    final Rect campo = tester.getRect(find.byType(TextField));
    final Rect boton = tester.getRect(find.byType(FilledButton));
    final Rect tarj = tester.getRect(tarjeta());
    expect(boton.top, greaterThanOrEqualTo(campo.bottom));
    expect(boton.top - campo.bottom, lessThan(24));
    expect(tarj.contains(boton.topLeft) && tarj.contains(boton.bottomRight), isTrue);
    expect(tarj.contains(campo.topLeft) && tarj.contains(campo.bottomRight), isTrue);
    expect(find.text('Tú y tu grupo ponen el dinero; MiSan lleva las anotaciones.'), findsOneWidget);
    expect(find.text('© ${DateTime.now().year} MiSan · misan.do'), findsOneWidget);
    expect(find.textContaining('ONAPI'), findsNothing);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('aviso de sesión vencida: píldora tranquila, no del color del error', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 390, 844);
    await abrir(tester);
    sesionReal.vencida();
    await tester.pumpAndSettle();
    const String aviso = 'Tu sesión venció. Entra otra vez.';
    expect(find.text(aviso), findsOneWidget);
    expect(colorDe(tester, aviso), const Color(0xFF6B4A00));
    expect(colorDe(tester, aviso), isNot(tester.element(find.text(aviso)).col.error));
    final Finder pildora = find.ancestor(of: find.text(aviso), matching: find.byType(DecoratedBox)).first;
    final BoxDecoration d = tester.widget<DecoratedBox>(pildora).decoration as BoxDecoration;
    expect(d.color, const Color(0xFFFCEBC2));
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    await cerrar(tester);
  });

  testWidgets('un error de verdad sale en rojo y sin píldora', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 390, 844);
    await abrir(tester);
    await tester.enterText(find.byType(TextField), 'sin-arroba');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    const String error = 'Escribe un correo válido.';
    expect(find.text(error), findsOneWidget);
    expect(colorDe(tester, error), tester.element(find.text(error)).col.error);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    await cerrar(tester);
  });

  final List<({String nombre, double w, double h, double teclado, double texto})> casos =
      <({String nombre, double w, double h, double teclado, double texto})>[
    (nombre: '320×568', w: 320, h: 568, teclado: 0, texto: 1),
    (nombre: '390×844', w: 390, h: 844, teclado: 0, texto: 1),
    (nombre: '390×844 con teclado', w: 390, h: 844, teclado: 320, texto: 1),
    (nombre: '390×844 con texto al 130 %', w: 390, h: 844, teclado: 0, texto: 1.3),
    (nombre: '320×568 con texto al 130 % y teclado', w: 320, h: 568, teclado: 320, texto: 1.3),
  ];
  for (final c in casos) {
    for (final bool conAviso in <bool>[false, true]) {
      testWidgets('sin desbordes a ${c.nombre}${conAviso ? ' con aviso' : ''}', (WidgetTester tester) async {
        prepararReal(ServidorFalso());
        ventana(tester, c.w, c.h, teclado: c.teclado);
        tester.platformDispatcher.textScaleFactorTestValue = c.texto;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await abrir(tester);
        if (conAviso) {
          sesionReal.vencida();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
        // Todo se alcanza desplazando: el botón y el pie existen.
        await tester.ensureVisible(find.text('Enviarme el código'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final Rect boton = tester.getRect(find.byType(FilledButton));
        expect(boton.left, greaterThanOrEqualTo(0));
        expect(boton.right, lessThanOrEqualTo(c.w));
        await cerrar(tester);
      });
    }
  }

  testWidgets('sin desbordes con el código (320×568, texto al 130 %)', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await abrir(tester);
    await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
    await tester.pump();
    await tester.ensureVisible(find.text('Enviarme el código'));
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('a 1440×900 la tarjeta mide como mucho 420 y queda centrada, y el fondo ocupa todo el ancho',
      (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 1440, 900);
    await abrir(tester);
    final Rect tarj = tester.getRect(tarjeta());
    expect(tarj.width, lessThanOrEqualTo(420));
    expect(tarj.width, greaterThan(300));
    expect(tarj.center.dx, closeTo(720, 1));
    // La columna de 640 de siempre no encierra esta pantalla: el contenido llega a los dos bordes.
    expect(tester.getSize(find.byType(Scaffold).first).width, 1440);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('a 800×1000 el fondo ocupa todo el ancho, la tarjeta mide ≤420 y está centrada, y el adorno va recortado',
      (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 800, 1000);
    await abrir(tester);
    expect(tester.getSize(find.byType(Scaffold).first).width, 800);
    final Rect tarj = tester.getRect(tarjeta());
    expect(tarj.width, lessThanOrEqualTo(420));
    expect(tarj.center.dx, closeTo(400, 1));
    // Nada pintado fuera del marco: el adorno está dentro de un recorte.
    final Finder adorno = find.byWidgetPredicate(
        (Widget w) => w is CustomPaint && w.painter.runtimeType.toString() == '_PintorAdorno');
    final Finder recortes = find.ancestor(of: adorno, matching: find.byType(ClipRect));
    expect(tester.widget<ClipRect>(recortes.first).child, tester.widget(adorno));
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  for (final Size tam in const <Size>[Size(1440, 900), Size(800, 1000)]) {
    testWidgets('a ${tam.width.toInt()}×${tam.height.toInt()} el bloque queda centrado en vertical sobre el pie',
        (WidgetTester tester) async {
      prepararReal(ServidorFalso());
      ventana(tester, tam.width, tam.height);
      await abrir(tester);
      final double arriba = tester.getRect(find.text('MiSan')).top;
      final double abajo = tester.getRect(find.text('Tú y tu grupo ponen el dinero; MiSan lleva las anotaciones.')).bottom;
      final double pie = tester.getRect(find.textContaining('misan.do')).top;
      expect((arriba + abajo) / 2, closeTo(pie / 2, 40));
      expect(arriba, greaterThanOrEqualTo(56));
      expect(tester.getRect(find.textContaining('misan.do')).bottom, greaterThan(tam.height - 80));
      await cerrar(tester);
    });
  }

  testWidgets('a 390×844 la marca sigue arriba', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 390, 844);
    await abrir(tester);
    expect(tester.getRect(find.text('MiSan')).top, lessThan(140));
    await cerrar(tester);
  });

  testWidgets('el paso del código conserva volver, correo, botón, «Pedir otro código» y el error',
      (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 390, 844);
    await abrir(tester);
    await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(find.text('ana@ejemplo.com'), findsOneWidget);
    expect(find.byTooltip('Volver'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('campo del código')), findsOneWidget);
    expect(find.text('Código'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(find.text('Pedir otro código en 60 s'), findsOneWidget);
    expect(find.text('MiSan'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '999999');
    await tester.pump();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Código incorrecto o vencido.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    expect(find.text('Pedir otro código'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Entra con tu correo'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el adorno no se lee y el título es un encabezado con nodo propio', (WidgetTester tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    prepararReal(ServidorFalso());
    ventana(tester, 390, 844);
    await abrir(tester);
    final titulo = tester.getSemantics(find.text('Entra con tu correo'));
    expect(titulo, containsSemantics(isHeader: true, label: 'Entra con tu correo'));
    // Ningún nodo de lectura sale de los pintores de adorno.
    final Finder adorno = find.byWidgetPredicate(
        (Widget w) => w is CustomPaint && w.painter.runtimeType.toString() == '_PintorAdorno');
    expect(adorno, findsOneWidget);
    expect(find.ancestor(of: adorno, matching: find.byType(ExcludeSemantics)), findsWidgets);
    expect(tester.getSemantics(find.text('MiSan')).label, 'MiSan');
    h.dispose();
    await cerrar(tester);
  });
}
