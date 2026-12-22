import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'nuevo_ayuda.dart';
import 'package:misan/ayudas.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/ayuda.dart';
import 'package:misan/widgets/desglose.dart';

/// 0.15.10: el «?» que explica cada función. Una sola pieza, todos los textos en `ayudas.dart`.
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.reiniciarCanalesRecordatorio();
  });

  tearDown(() {
    rolesDePrueba = null;
    estado.limpiarArmados();
    estado.reiniciarCanalesRecordatorio();
  });

  /// Como `testWidgets`, pero con la semántica encendida desde el principio (para los nombres
  /// que oye el lector de pantalla).
  void prueba(String nombre, Future<void> Function(WidgetTester) cuerpo) {
    testWidgets(nombre, (WidgetTester tester) async {
      final SemanticsHandle semantica = tester.ensureSemantics();
      await cuerpo(tester);
      semantica.dispose();
    });
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// El «?» de [ayuda] está en pantalla una vez, mide 48 como mínimo, abre su hoja con el título
  /// y el texto, y la hoja se cierra con «Entendido».
  Future<void> comprobar(WidgetTester tester, TextoAyuda ayuda) async {
    final Finder boton = find.byTooltip('¿Qué es ${ayuda.titulo}?');
    expect(boton, findsOneWidget, reason: ayuda.titulo);
    expect(find.bySemanticsLabel('¿Qué es ${ayuda.titulo}?'), findsWidgets, reason: ayuda.titulo);
    final Size tam = tester.getSize(boton);
    expect(tam.width >= 48 && tam.height >= 48, isTrue, reason: '${ayuda.titulo}: $tam');
    await tester.ensureVisible(boton);
    await tester.tap(boton);
    await tester.pumpAndSettle();
    // Se busca dentro de la hoja: el mismo texto puede estar también en la pantalla de atrás.
    Finder enHoja(String texto) =>
        find.descendant(of: find.byType(BottomSheet), matching: find.text(texto));
    expect(enHoja(ayuda.titulo), findsOneWidget, reason: ayuda.titulo);
    expect(enHoja(ayuda.texto), findsOneWidget, reason: ayuda.titulo);
    final String? ejemplo = ayuda.ejemplo;
    if (ejemplo != null) expect(enHoja(ejemplo), findsOneWidget);
    expect(enHoja('Entendido'), findsOneWidget);
    await tester.tap(enHoja('Entendido'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing, reason: ayuda.titulo);
  }

  group('la pieza', () {
    Widget app(TextoAyuda a, {double letra = 1}) => MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          builder: (BuildContext c, Widget? h) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: h!),
          home: Scaffold(body: Center(child: BotonAyuda(a))),
        );

    prueba('abre la hoja con título, texto y ejemplo, y se cierra con «Entendido»',
        (WidgetTester tester) async {
      await tester.pumpWidget(app(Ayudas.porNumeros));
      await comprobar(tester, Ayudas.porNumeros);
      await tester.pumpWidget(app(Ayudas.seRifa));
      await comprobar(tester, Ayudas.seRifa);
    });

    prueba('la hoja tiene un solo botón y ningún enlace', (WidgetTester tester) async {
      await tester.pumpWidget(app(Ayudas.ganancia));
      await tester.tap(find.byType(BotonAyuda));
      await tester.pumpAndSettle();
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('Por ejemplo: con 5 %, de una entrega de RD\$20,000 son RD\$1,000.'),
          findsOneWidget);
    });

    prueba('con letra al 200 % la hoja se lee entera (se desliza si no cabe)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final TextoAyuda a in Ayudas.todas) {
        await tester.pumpWidget(app(a, letra: 2));
        await tester.tap(find.byType(BotonAyuda));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: a.titulo);
        final Finder entendido = find.text('Entendido');
        await tester.scrollUntilVisible(entendido, 100,
            scrollable: find.descendant(
                of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)));
        expect(entendido, findsOneWidget, reason: a.titulo);
        await tester.tap(entendido);
        await tester.pumpAndSettle();
      }
    });
  });

  group('los textos viven en un solo archivo', () {
    final List<File> fuentes = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart') && !f.path.endsWith('lib/ayudas.dart'))
        .toList();
    final String codigo = fuentes.map((File f) => f.readAsStringSync()).join('\n');

    test('cada clave se usa en alguna pantalla', () {
      final RegExp clave = RegExp(r'static const TextoAyuda (\w+) =');
      final List<String> claves = <String>[
        for (final RegExpMatch m in clave.allMatches(File('lib/ayudas.dart').readAsStringSync()))
          m.group(1)!,
      ];
      expect(claves.length, Ayudas.todas.length);
      for (final String k in claves) {
        expect(codigo.contains('Ayudas.$k'), isTrue, reason: 'Ayudas.$k no se usa');
      }
    });

    test('ningún «?» usa texto escrito fuera de ese archivo', () {
      // Todo `BotonAyuda(` (menos su propia clase) recibe una clave de `Ayudas`, y nadie crea
      // un `TextoAyuda` fuera de `ayudas.dart`.
      final RegExp uso = RegExp(r'BotonAyuda\(([^)]*)\)');
      int usos = 0;
      for (final RegExpMatch m in uso.allMatches(codigo)) {
        final String arg = m.group(1)!.trim();
        if (arg == 'this.ayuda, {super.key, this.alTocar, this.etiqueta}') continue;
        usos++;
        expect(arg.startsWith('Ayudas.') || arg == 'explica' || arg == 'ayuda', isTrue,
            reason: 'BotonAyuda($arg)');
      }
      expect(usos >= 10, isTrue);
      expect(codigo.contains('TextoAyuda('), isFalse);
    });

    test('todas tienen título, texto y los montos van con RD\$', () {
      final Set<String> titulos = <String>{};
      for (final TextoAyuda a in Ayudas.todas) {
        expect(a.titulo.trim(), isNotEmpty);
        expect(a.texto.trim(), isNotEmpty);
        expect(titulos.add(a.titulo), isTrue, reason: 'título repetido: ${a.titulo}');
        final String? e = a.ejemplo;
        if (e != null) expect(e.startsWith('Por ejemplo: '), isTrue, reason: a.titulo);
        expect(a.texto.contains('él ') || a.texto.contains('ella'), isFalse);
      }
    });
  });

  group('en su pantalla', () {
    prueba('Nuevo san: «Igual para todos» y «Por números»', (WidgetTester tester) async {
      await abrir(tester, '/nuevo');
      await tocarTexto(tester, 'Crear un san');
      await escribirCampo(tester, 'Nombre del san', 'San de la cuadra');
      await seguirPregunta(tester);
      await comprobar(tester, Ayudas.igualParaTodos);
      await comprobar(tester, Ayudas.porNumeros);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    prueba('Nuevo san: la ganancia', (WidgetTester tester) async {
      await abrir(tester, '/nuevo');
      await llegarAlResumen(tester,
          nombre: 'San de la cuadra', porNumeros: true, cadaQuienElige: true, pararEnComision: true);
      await comprobar(tester, Ayudas.ganancia);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    prueba('Plus: «Por san»', (WidgetTester tester) async {
      await abrir(tester, '/plus');
      await comprobar(tester, Ayudas.plusPorSan);
      await cerrar(tester);
    });

    prueba('Cuotas: «Recordar» sale una sola vez', (WidgetTester tester) async {
      await abrir(tester, '/cuotas');
      expect(find.text('Recordar'), findsWidgets);
      await comprobar(tester, Ayudas.recordar);
      await cerrar(tester);
    });

    prueba('San por números: «Dividir mi número»', (WidgetTester tester) async {
      // En un san que organizas no divides tu número: el botón sale donde solo participas.
      rolesDePrueba = <String, Rol>{'contabilidad': Rol.participas};
      await abrir(tester, '/san/contabilidad/miembros');
      await comprobar(tester, Ayudas.dividirNumero);
      await cerrar(tester);
    });

    prueba('Desglose: «Te llegan», y la tarjeta se sigue leyendo de una vez',
        (WidgetTester tester) async {
      final DesgloseCobro d = desgloseDeCobro(oficina, Gente.yokasta, 5)!;
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(body: DesgloseCobroTarjeta(d)),
      ));
      expect(find.text('Te llegan'), findsOneWidget);
      expect(find.bySemanticsLabel(d.paraLector), findsOneWidget);
      await comprobar(tester, Ayudas.teLlegan);
    });
  });
}
