import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/importar.dart' show argumentoMigrar;
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;
import 'package:misan/pantallas/real/unirme_real.dart';
import 'package:misan/tema.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';

/// 0.41.1: «Unirme con un código» con 8 casillas, y «Nuevo san» con «Atrás» en la barra, nombres y montos
/// sugeridos y «Lo que llevas». Solo nombres inventados.
void main() {
  group('Unirme con un código', () {
    final List<String> rutas = <String>[];

    Future<void> abrirUnirme(WidgetTester tester) async {
      rutas.clear();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: const PantallaUnirmeReal(),
        onGenerateRoute: (RouteSettings s) {
          rutas.add(s.name ?? '');
          return MaterialPageRoute<void>(settings: s, builder: (_) => const Scaffold(body: Text('abierta')));
        },
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('0.41.2: la ronda con «Primero ves, después aceptas.» reemplaza la nota del enlace',
        (WidgetTester tester) async {
      await abrirUnirme(tester);
      expect(find.text('Primero ves, después aceptas.'), findsOneWidget);
      expect(find.text('Te muestro el san y quién te invita.'), findsOneWidget);
      expect(find.text('Si te mandaron un enlace, tócalo: abre tu invitación directo.'), findsNothing);
    });

    Finder campo() => find.byKey(const ValueKey<String>('campo del código de invitación'));

    testWidgets('escribir el código en minúsculas y tocar «Buscar invitación» abre /u/K7M2QX9P',
        (WidgetTester tester) async {
      await abrirUnirme(tester);
      await tester.enterText(campo(), 'k7m2');
      await tester.pump();
      await tester.enterText(campo(), 'k7m2qx9p');
      await tester.pump();
      expect(tester.widget<TextField>(campo()).controller!.text, 'K7M2QX9P');
      await tester.tap(find.text('Buscar invitación'));
      await tester.pumpAndSettle();
      expect(rutas, contains('/u/K7M2QX9P'));
    });

    testWidgets('con 3 letras, «Buscar invitación» pide las 8 y el error se borra al escribir',
        (WidgetTester tester) async {
      await abrirUnirme(tester);
      await tester.enterText(campo(), 'k7m');
      await tester.pump();
      await tester.tap(find.text('Buscar invitación'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe las 8 letras y números del código.'), findsOneWidget);
      expect(rutas, isNot(contains(startsWith('/u/'))));
      await tester.enterText(campo(), 'k7m2');
      await tester.pump();
      expect(find.text('Escribe las 8 letras y números del código.'), findsNothing);
    });

    testWidgets('pegar un enlace entero en el campo abre /u/K7M2QX9P y deja el campo vacío',
        (WidgetTester tester) async {
      await abrirUnirme(tester);
      await tester.enterText(campo(), 'https://app.misan.do/#/u/K7M2QX9P');
      await tester.pumpAndSettle();
      expect(rutas, contains('/u/K7M2QX9P'));
      // La pantalla de Unirme quedó debajo de la invitación abierta: se busca también fuera de la vista.
      final Finder debajo = find.byKey(const ValueKey<String>('campo del código de invitación'), skipOffstage: false);
      expect(tester.widget<TextField>(debajo).controller!.text, '');
    });

    testWidgets('pegar algo sin código dice que no encontró uno', (WidgetTester tester) async {
      await abrirUnirme(tester);
      await tester.enterText(campo(), '////////');
      await tester.pumpAndSettle();
      expect(find.text('No encontré un código en lo que pegaste.'), findsOneWidget);
    });
  });

  group('Nuevo san', () {
    Future<void> abrir(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
    }

    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
    }

    String textoDelCampo(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('«Atrás» no está en la primera pregunta; en la segunda vuelve al nombre intacto',
        (WidgetTester tester) async {
      await abrir(tester);
      await tocarTexto(tester, 'Crear un san');
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      expect(find.text('Atrás'), findsNothing);
      await escribirCampo(tester, 'Nombre del san', 'San de Ana Méndez');
      await seguirPregunta(tester);
      expect(find.text('¿Todos llevan lo mismo?'), findsOneWidget);
      expect(find.text('Atrás'), findsOneWidget);
      await tocarTexto(tester, 'Atrás');
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      expect(textoDelCampo(tester), 'San de Ana Méndez');
      await cerrar(tester);
    });

    testWidgets('tocar un nombre sugerido lo pone en el campo y no avanza', (WidgetTester tester) async {
      await abrir(tester);
      await tocarTexto(tester, 'Crear un san');
      expect(find.text('Nombres sugeridos'), findsOneWidget);
      await tocarTexto(tester, 'San de la familia');
      expect(textoDelCampo(tester), 'San de la familia');
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('tocar «RD\$1,000» deja la cuota en 1000', (WidgetTester tester) async {
      await abrir(tester);
      await tocarTexto(tester, 'Crear un san');
      await escribirCampo(tester, 'Nombre del san', 'San de Luis Peña');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      expect(find.text('¿De cuánto es la cuota de cada persona?'), findsOneWidget);
      expect(find.text('Montos sugeridos'), findsOneWidget);
      await tocarTexto(tester, 'RD\$1,000');
      expect(textoDelCampo(tester), '1000');
      expect(find.text('¿De cuánto es la cuota de cada persona?'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«Lo que llevas» muestra el nombre en la segunda pregunta y la cuota en la tercera',
        (WidgetTester tester) async {
      await abrir(tester);
      await tocarTexto(tester, 'Crear un san');
      expect(find.text('Lo que llevas'), findsNothing);
      await escribirCampo(tester, 'Nombre del san', 'San de Ana Méndez');
      await seguirPregunta(tester);
      expect(find.text('Lo que llevas'), findsOneWidget);
      expect(find.text('Nombre'), findsOneWidget);
      expect(find.text('San de Ana Méndez'), findsOneWidget);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      expect(find.text('Todos llevan'), findsOneWidget);
      expect(find.text('Lo mismo'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('Propuesta D', () {
    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
    }

    testWidgets('«¿Dónde lo llevas hoy?» muestra «Tu san sigue por donde va.»', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      expect(find.text('¿Dónde lo llevas hoy?'), findsOneWidget);
      expect(find.text('Tu san sigue por donde va.'), findsOneWidget);
      expect(find.text('No empiezas de cero.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«¿Ya tienes tu lista en Excel?» muestra la tabla de ejemplo', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Traerlo de Excel');
      expect(find.text('¿Ya tienes tu lista en Excel?'), findsOneWidget);
      await tester.ensureVisible(find.text('Una fila por persona, con estas columnas'));
      expect(find.text('Una fila por persona, con estas columnas'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('importar un san que ya empezó, sin filas: título, aviso y la muestra sin nombres en la semántica',
        (WidgetTester tester) async {
      final SemanticsHandle semantica = tester.ensureSemantics();
      prepararReal(servidorConSesion());
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      claveNavegador.currentState!.pushNamed('/importar', arguments: argumentoMigrar);
      await tester.pumpAndSettle();
      expect(find.text('Sube la lista de tu san que ya empezó.'), findsOneWidget);
      expect(find.text('No le mandamos ningún mensaje a nadie por lo de antes.'), findsOneWidget);
      expect(find.text('Una fila por persona, con estas columnas'), findsOneWidget);
      final String arbol = tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!.toStringDeep();
      expect(arbol, isNot(contains('Ana Méndez')));
      expect(arbol, contains('Ejemplo de lista'));
      await cerrar(tester);
      semantica.dispose();
    });
  });
}
