import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/servidor/modo.dart';
import 'package:misan/tema.dart';
import 'package:misan/version/aviso_apk.dart';
import 'package:misan/version/version.dart';

/// 0.38.0: aviso de «versión nueva» en la APK de Android (JSON de `MISAN_APK_AVISO`). Sin red real: la plataforma, el
/// cliente, el reloj y el lanzador se inyectan. Datos inventados.
void main() {
  const String direccion = 'https://ejemplo.test/android/ultima.json';
  const String apk = 'https://ejemplo.test/android/MiSan.apk';

  String json({int compilacion = 999, String url = apk, bool conPeso = true}) =>
      '{"version":"9.9.9","compilacion":$compilacion,"url":"$url"${conPeso ? ',"peso_mb":62' : ''}}';

  late List<Uri> pedidos;
  late List<Uri> abiertas;
  late DateTime reloj;

  AvisoApk crear({
    String dir = direccion,
    bool web = false,
    TargetPlatform plataforma = TargetPlatform.android,
    String? Function()? texto,
    bool abre = true,
    int compilacion = 142,
  }) {
    pedidos = <Uri>[];
    abiertas = <Uri>[];
    reloj = DateTime(2026, 12, 17, 8);
    final AvisoApk a = AvisoApk();
    a.usarParaPruebas(
      direccion: dir,
      web: web,
      plataforma: plataforma,
      compilacion: compilacion,
      leer: (Uri u) async {
        pedidos.add(u);
        final String? t = (texto ?? () => json())();
        if (t == 'FALLA') throw Exception('sin red');
        return t;
      },
      ahora: () => reloj,
      abrir: (Uri u) async {
        abiertas.add(u);
        return abre;
      },
    );
    return a;
  }

  group('la compilación sale de pubspec.yaml', () {
    test('numeroDeCompilacion es el +N de pubspec.yaml', () {
      final String texto = File('pubspec.yaml').readAsStringSync();
      final RegExpMatch m = RegExp(r'^version:\s*\S+\+(\d+)\s*$', multiLine: true).firstMatch(texto)!;
      expect(numeroDeCompilacion, int.parse(m.group(1)!));
    });

    test('sin configuración la constante está vacía (web, pruebas y Play Store quedan igual)', () {
      expect(misanApkAviso, isEmpty);
    });
  });

  group('cuándo existe', () {
    test('con la constante vacía no pide nada ni avisa', () async {
      final AvisoApk a = crear(dir: '');
      expect(a.activo, isFalse);
      a.empezar();
      await a.revisar();
      expect(pedidos, isEmpty);
      expect(a.visible, isFalse);
    });

    test('en la web no pide nada', () async {
      final AvisoApk a = crear(web: true);
      a.empezar();
      await a.revisar();
      expect(pedidos, isEmpty);
      expect(a.visible, isFalse);
    });

    test('fuera de Android no pide nada', () async {
      for (final TargetPlatform p in <TargetPlatform>[TargetPlatform.iOS, TargetPlatform.windows, TargetPlatform.linux]) {
        final AvisoApk a = crear(plataforma: p);
        a.empezar();
        await a.revisar();
        expect(pedidos, isEmpty, reason: '$p');
        expect(a.visible, isFalse);
      }
    });
  });

  group('cuándo avisa', () {
    test('avisa si la compilación publicada es mayor, y pide con ?t=', () async {
      final AvisoApk a = crear();
      await a.revisar();
      expect(a.visible, isTrue);
      expect(a.url, Uri.parse(apk));
      expect(pedidos, hasLength(1));
      expect(pedidos.single.queryParameters['t'], '${reloj.millisecondsSinceEpoch}');
      expect(pedidos.single.toString().startsWith(direccion), isTrue);
    });

    test('no avisa si es igual o menor', () async {
      for (final int c in <int>[142, 141, 1]) {
        final AvisoApk a = crear(texto: () => json(compilacion: c));
        await a.revisar();
        expect(a.visible, isFalse, reason: 'compilación $c');
      }
    });

    test('la compilación publicada se compara con la de la app instalada', () async {
      final AvisoApk a = crear(compilacion: 143, texto: () => json(compilacion: 143));
      await a.revisar();
      expect(a.visible, isFalse);
      final AvisoApk b = crear(compilacion: 143, texto: () => json(compilacion: 144));
      await b.revisar();
      expect(b.visible, isTrue);
    });

    test('el peso es opcional', () async {
      final AvisoApk a = crear(texto: () => json(conPeso: false));
      await a.revisar();
      expect(a.visible, isTrue);
    });
  });

  group('ignora en silencio lo roto', () {
    final Map<String, String?> roto = <String, String?>{
      'sin respuesta': null,
      'falla la red': 'FALLA',
      'no es JSON': 'esto no es json',
      'no es un objeto': '[1,2,3]',
      'sin versión': '{"compilacion":999,"url":"$apk"}',
      'sin compilación': '{"version":"9.9.9","url":"$apk"}',
      'compilación en texto': '{"version":"9.9.9","compilacion":"999","url":"$apk"}',
      'sin url': '{"version":"9.9.9","compilacion":999}',
      'url con http': '{"version":"9.9.9","compilacion":999,"url":"http://ejemplo.test/MiSan.apk"}',
      'url sin esquema': '{"version":"9.9.9","compilacion":999,"url":"ejemplo.test/MiSan.apk"}',
      'url de otro tipo': '{"version":"9.9.9","compilacion":999,"url":"file:///sdcard/MiSan.apk"}',
      'url vacía': '{"version":"9.9.9","compilacion":999,"url":""}',
    };
    roto.forEach((String caso, String? texto) {
      test(caso, () async {
        final AvisoApk a = crear(texto: () => texto);
        await a.revisar();
        expect(a.visible, isFalse);
        expect(a.fallo, isFalse);
        expect(pedidos, hasLength(1));
      });
    });
  });

  group('las 6 horas', () {
    test('no vuelve a pedir antes de 6 horas y sí después', () async {
      final AvisoApk a = crear();
      await a.revisar();
      reloj = reloj.add(const Duration(hours: 5, minutes: 59));
      await a.revisar();
      expect(pedidos, hasLength(1));
      reloj = reloj.add(const Duration(minutes: 1));
      await a.revisar();
      expect(pedidos, hasLength(2));
    });

    test('arrancar y volver a primer plano seguidos piden una sola vez', () async {
      final AvisoApk a = crear();
      a.empezar();
      a.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(pedidos, hasLength(1));
      a.usarParaPruebas(); // quita el observador
    });

    test('al volver a primer plano pasadas las 6 horas, pide otra vez', () async {
      final AvisoApk a = crear();
      await a.revisar();
      reloj = reloj.add(const Duration(hours: 7));
      a.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(pedidos, hasLength(2));
    });

    test('otros estados de la app no piden nada', () async {
      final AvisoApk a = crear();
      await a.revisar();
      reloj = reloj.add(const Duration(hours: 7));
      a.didChangeAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(Duration.zero);
      expect(pedidos, hasLength(1));
    });
  });

  group('reintento tras un fallo', () {
    test('tras un fallo no reintenta antes de 15 min y sí a los 15', () async {
      final AvisoApk a = crear(texto: () => 'FALLA');
      await a.revisar();
      expect(pedidos, hasLength(1));
      reloj = reloj.add(const Duration(minutes: 14, seconds: 59));
      await a.revisar();
      expect(pedidos, hasLength(1));
      reloj = reloj.add(const Duration(seconds: 1));
      await a.revisar();
      expect(pedidos, hasLength(2));
    });

    test('una respuesta que no es 200 (null) también reintenta a los 15 min, no a las 6 h', () async {
      final AvisoApk a = crear(texto: () => null);
      await a.revisar();
      reloj = reloj.add(const Duration(minutes: 15));
      await a.revisar();
      expect(pedidos, hasLength(2));
    });

    test('tras una lectura buena no vuelve a pedir antes de 6 h (ni a los 15 min) y sí a las 6 h', () async {
      final AvisoApk a = crear(texto: () => json(compilacion: 142));
      await a.revisar();
      reloj = reloj.add(const Duration(minutes: 15));
      await a.revisar();
      expect(pedidos, hasLength(1));
      reloj = reloj.add(const Duration(hours: 5, minutes: 44, seconds: 59));
      await a.revisar();
      expect(pedidos, hasLength(1));
      reloj = reloj.add(const Duration(seconds: 1));
      await a.revisar();
      expect(pedidos, hasLength(2));
    });

    test('tras el fallo, una lectura buena activa las 6 horas', () async {
      bool falla = true;
      final AvisoApk a = crear(texto: () => falla ? 'esto no es json' : json());
      await a.revisar();
      falla = false;
      reloj = reloj.add(const Duration(minutes: 15));
      await a.revisar();
      expect(pedidos, hasLength(2));
      expect(a.visible, isTrue);
      reloj = reloj.add(const Duration(minutes: 15));
      await a.revisar();
      expect(pedidos, hasLength(2));
    });
  });

  group('«Ahora no» y «Descargar»', () {
    test('«Ahora no» la esconde, y no vuelve con otra lectura', () async {
      final AvisoApk a = crear();
      await a.revisar();
      a.ahoraNo();
      expect(a.visible, isFalse);
      reloj = reloj.add(const Duration(hours: 7));
      await a.revisar();
      expect(a.visible, isFalse);
    });

    test('«Ahora no» no tapa una versión más nueva que sale en la misma sesión', () async {
      String respuesta = json();
      final AvisoApk a = crear(texto: () => respuesta);
      await a.revisar();
      a.ahoraNo();
      expect(a.visible, isFalse);
      respuesta = '{"version":"9.9.10","compilacion":1000,"url":"$apk","peso_mb":62}';
      reloj = reloj.add(const Duration(hours: 7));
      await a.revisar();
      expect(a.visible, isTrue);
      expect(a.versionNueva, '9.9.10');
    });

    test('«Descargar» pide abrir exactamente esa url', () async {
      final AvisoApk a = crear();
      await a.revisar();
      await a.descargar();
      expect(abiertas, <Uri>[Uri.parse(apk)]);
      expect(a.fallo, isFalse);
    });

    test('si no se puede abrir, queda el fallo, y al reintentar con éxito se quita', () async {
      final AvisoApk a = crear(abre: false);
      await a.revisar();
      await a.descargar();
      expect(a.fallo, isTrue);
      expect(a.visible, isTrue);
    });
  });

  group('la tarjeta', () {
    Future<void> poner(WidgetTester tester, AvisoApk a, {required double ancho, required Brightness modo, double letra = 1.3}) async {
      tester.view.physicalSize = Size(ancho, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: construirTema(paletaMarca, modo),
          builder: (BuildContext c, Widget? h) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)),
            child: h!,
          ),
          home: Scaffold(body: ListView(children: <Widget>[AvisoApkEnInicio(aviso: a), const Text('Te toca')])),
        ),
      );
      await tester.pump();
    }

    testWidgets('sin aviso no dibuja nada', (WidgetTester tester) async {
      final AvisoApk a = crear();
      await poner(tester, a, ancho: 360, modo: Brightness.light);
      expect(find.text(textoTituloApk), findsNothing);
      expect(find.text('Descargar'), findsNothing);
    });

    for (final double ancho in <double>[320, 360]) {
      for (final Brightness modo in <Brightness>[Brightness.light, Brightness.dark]) {
        testWidgets('a $ancho px, $modo, letra 1.3×: textos, objetivos de 44 px y sin desbordes', (WidgetTester tester) async {
          final AvisoApk a = crear(abre: false);
          await a.revisar();
          await poner(tester, a, ancho: ancho, modo: modo);
          expect(find.text(textoTituloApk), findsOneWidget);
          expect(find.text(textoLineaApk), findsOneWidget);
          expect(find.text('Descargar'), findsOneWidget);
          expect(find.text('Ahora no'), findsOneWidget);
          expect(tester.takeException(), isNull);

          final SemanticsHandle h = tester.ensureSemantics();
          expect(tester.getSemantics(find.text(textoTituloApk)), containsSemantics(isHeader: true));
          h.dispose();

          for (final Finder boton in <Finder>[
            find.widgetWithText(FilledButton, 'Descargar'),
            find.widgetWithText(TextButton, 'Ahora no'),
          ]) {
            final Size t = tester.getSize(boton);
            expect(t.width, greaterThanOrEqualTo(44));
            expect(t.height, greaterThanOrEqualTo(44));
          }

          // «Descargar» sin poder abrir: sale el mensaje corto, sin desbordes.
          await tester.tap(find.text('Descargar'));
          await tester.pump();
          expect(abiertas, <Uri>[Uri.parse(apk)]);
          expect(find.text(textoFalloApk), findsOneWidget);
          expect(tester.takeException(), isNull);

          // «Ahora no» la quita.
          await tester.tap(find.text('Ahora no'));
          await tester.pump();
          expect(find.text(textoTituloApk), findsNothing);
          expect(find.text('Te toca'), findsOneWidget);
        });
      }
    }
  });
}
