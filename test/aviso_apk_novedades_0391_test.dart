import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/tema.dart';
import 'package:misan/version/aviso_apk.dart';

/// 0.39.1: `ultima.json` puede traer `apk`, `notas`, `fecha` y `novedades`; la tarjeta las enseña. Sin red real.
/// Datos inventados.
void main() {
  const String direccion = 'https://ejemplo.test/android/ultima.json';
  const String apkDirecto = 'https://ejemplo.test/android/MiSan-0.39.1-146.apk';
  const String paginaNotas = 'https://ejemplo.test/android/';
  const String urlDeSiempre = 'https://ejemplo.test/android/MiSan.apk';

  late List<Uri> abiertas;
  late List<Uri> notasAbiertas;

  String json({String extra = ''}) =>
      '{"version":"0.39.1","compilacion":146,"url":"$urlDeSiempre","peso_mb":43${extra.isEmpty ? '' : ',$extra'}}';

  String lista(List<String> l) => '[${l.map((String t) => '"$t"').join(',')}]';

  Future<AvisoApk> crear(String texto, {bool notasFalla = false}) async {
    abiertas = <Uri>[];
    notasAbiertas = <Uri>[];
    final AvisoApk a = AvisoApk();
    a.usarParaPruebas(
      direccion: direccion,
      compilacion: 145,
      leer: (Uri u) async => texto,
      ahora: () => DateTime(2026, 12, 19, 8),
      abrir: (Uri u) async {
        abiertas.add(u);
        return true;
      },
      abrirNotas: (Uri u) async {
        notasAbiertas.add(u);
        return !notasFalla;
      },
    );
    await a.revisar();
    return a;
  }

  group('lectura de los campos nuevos', () {
    test('sin campos nuevos: todo vacío y «Descargar» va a url', () async {
      final AvisoApk a = await crear(json());
      expect(a.visible, isTrue);
      expect(a.apk, isNull);
      expect(a.notas, isNull);
      expect(a.fecha, isNull);
      expect(a.nuevo, isEmpty);
      expect(a.arreglado, isEmpty);
      expect(a.hayNovedades, isFalse);
      expect(a.destinoDescarga, Uri.parse(urlDeSiempre));
    });

    test('con todos los campos', () async {
      final AvisoApk a = await crear(json(
        extra: '"apk":"$apkDirecto","notas":"$paginaNotas","fecha":"2026-12-19",'
            '"novedades":{"nuevo":${lista(<String>['Uno.', 'Dos.'])},"arreglado":${lista(<String>['Tres.'])}}',
      ));
      expect(a.apk, Uri.parse(apkDirecto));
      expect(a.notas, Uri.parse(paginaNotas));
      expect(a.fecha, '2026-12-19');
      expect(a.versionNueva, '0.39.1');
      expect(a.nuevo, <String>['Uno.', 'Dos.']);
      expect(a.arreglado, <String>['Tres.']);
      expect(a.destinoDescarga, Uri.parse(apkDirecto));
    });

    test('apk de otro anfitrión se ignora y el aviso sigue', () async {
      final AvisoApk a = await crear(json(extra: '"apk":"https://otro.test/android/MiSan.apk"'));
      expect(a.visible, isTrue);
      expect(a.apk, isNull);
      expect(a.destinoDescarga, Uri.parse(urlDeSiempre));
    });

    test('apk con http, sin .apk o que no es texto se ignora', () async {
      for (final String malo in <String>[
        '"apk":"http://ejemplo.test/android/MiSan.apk"',
        '"apk":"https://ejemplo.test/android/MiSan.zip"',
        '"apk":"https://ejemplo.test/android/"',
        '"apk":42',
        '"apk":""',
      ]) {
        final AvisoApk a = await crear(json(extra: malo));
        expect(a.visible, isTrue, reason: malo);
        expect(a.apk, isNull, reason: malo);
      }
    });

    test('notas inválidas (otro anfitrión, http, no texto) quedan sin enlace', () async {
      for (final String malo in <String>[
        '"notas":"https://otro.test/novedades"',
        '"notas":"http://ejemplo.test/android/"',
        '"notas":"ejemplo.test/android/"',
        '"notas":7',
      ]) {
        final AvisoApk a = await crear(json(extra: '$malo,"novedades":{"nuevo":["Algo."]}'));
        expect(a.visible, isTrue, reason: malo);
        expect(a.notas, isNull, reason: malo);
        expect(a.nuevo, <String>['Algo.']);
      }
    });

    test('los textos se limpian: sin saltos de línea, recortados a 120 y máximo 6', () async {
      final String largo = 'a' * 300;
      final AvisoApk a = await crear(json(
        extra: r'"novedades":{"nuevo":["  Con\nsalto   y\t espacios  ","' +
            largo +
            r'","","   ",5,null,"3","4","5","6","7","8"],"arreglado":"no es lista"}',
      ));
      expect(a.nuevo, hasLength(6));
      expect(a.nuevo.first, 'Con salto y espacios');
      expect(a.nuevo[1].length, lessThanOrEqualTo(120));
      expect(a.nuevo[1].endsWith('…'), isTrue);
      expect(a.nuevo.every((String t) => !t.contains('\n') && t == t.trim()), isTrue);
      expect(a.nuevo.sublist(2), <String>['3', '4', '5', '6']);
      expect(a.arreglado, isEmpty);
    });

    test('novedades que no es objeto se ignora', () async {
      final AvisoApk a = await crear(json(extra: '"novedades":["x"]'));
      expect(a.visible, isTrue);
      expect(a.hayNovedades, isFalse);
    });
  });

  group('acciones', () {
    test('«Descargar» abre el apk si es válido', () async {
      final AvisoApk a = await crear(json(extra: '"apk":"$apkDirecto"'));
      await a.descargar();
      expect(abiertas, <Uri>[Uri.parse(apkDirecto)]);
    });

    test('«Descargar» abre url si no hay apk válido', () async {
      final AvisoApk a = await crear(json(extra: '"apk":"https://otro.test/x.apk"'));
      await a.descargar();
      expect(abiertas, <Uri>[Uri.parse(urlDeSiempre)]);
    });

    test('verNotas abre notas', () async {
      final AvisoApk a = await crear(json(extra: '"notas":"$paginaNotas"'));
      await a.verNotas();
      expect(notasAbiertas, <Uri>[Uri.parse(paginaNotas)]);
      expect(abiertas, isEmpty);
    });

    test('verNotas sin notas válidas no abre nada', () async {
      final AvisoApk a = await crear(json());
      await a.verNotas();
      expect(notasAbiertas, isEmpty);
    });
  });

  group('la tarjeta', () {
    Future<void> poner(WidgetTester tester, AvisoApk a, {required double ancho, required Brightness modo, double letra = 1.3}) async {
      tester.view.physicalSize = Size(ancho, 1400);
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

    final String completo = json(
      extra: '"apk":"$apkDirecto","notas":"$paginaNotas","fecha":"2026-12-19","novedades":{"nuevo":'
          '${lista(<String>[
        'Adjunta el comprobante y toma fotos.',
        'Importa tu lista desde Excel y guarda el cuadre en el teléfono.',
        'Los enlaces de invitación abren la app.',
        'Esta cuarta no se ve.',
      ])},"arreglado":${lista(<String>['Algo arreglado.'])}}',
    );

    testWidgets('sin novedades: la tarjeta de siempre, sin rótulo ni enlace', (WidgetTester tester) async {
      final AvisoApk a = await crear(json());
      await poner(tester, a, ancho: 360, modo: Brightness.light);
      expect(find.text(textoTituloApk), findsOneWidget);
      expect(find.text(textoLineaApk), findsOneWidget);
      expect(find.text('LO NUEVO'), findsNothing);
      expect(find.text('LO ARREGLADO'), findsNothing);
      expect(find.text(textoVerTodoApk), findsNothing);
      expect(find.byType(Divider), findsNothing);
      expect(find.text('0.39.1'), findsNothing);
    });

    for (final double ancho in <double>[320, 390]) {
      for (final Brightness modo in <Brightness>[Brightness.light, Brightness.dark]) {
        testWidgets('con novedades a $ancho px, $modo, letra 1.3×: solo 3 viñetas, sin desbordes', (WidgetTester tester) async {
          final AvisoApk a = await crear(completo);
          await poner(tester, a, ancho: ancho, modo: modo);
          expect(find.text(textoTituloApk), findsOneWidget);
          expect(find.text('LO NUEVO'), findsOneWidget);
          expect(find.text('0.39.1'), findsOneWidget);
          expect(find.text('Adjunta el comprobante y toma fotos.'), findsOneWidget);
          expect(find.text('Importa tu lista desde Excel y guarda el cuadre en el teléfono.'), findsOneWidget);
          expect(find.text('Los enlaces de invitación abren la app.'), findsOneWidget);
          expect(find.text('Esta cuarta no se ve.'), findsNothing);
          expect(find.text('Algo arreglado.'), findsNothing);
          expect(find.text(textoVerTodoApk), findsOneWidget);
          expect(find.text(textoLineaApk), findsOneWidget);
          expect(find.text('Descargar'), findsOneWidget);
          expect(find.text('Ahora no'), findsOneWidget);
          expect(tester.takeException(), isNull);

          final Size t = tester.getSize(find.widgetWithText(TextButton, textoVerTodoApk));
          expect(t.height, greaterThanOrEqualTo(44));
        });
      }
    }

    testWidgets('solo arreglado: el rótulo es LO ARREGLADO con esas viñetas', (WidgetTester tester) async {
      final AvisoApk a = await crear(json(extra: '"novedades":{"nuevo":[],"arreglado":${lista(<String>['Se arregló esto.', 'Y esto.'])}}'));
      await poner(tester, a, ancho: 360, modo: Brightness.light);
      expect(find.text('LO ARREGLADO'), findsOneWidget);
      expect(find.text('LO NUEVO'), findsNothing);
      expect(find.text('Se arregló esto.'), findsOneWidget);
      expect(find.text('Y esto.'), findsOneWidget);
      expect(find.text(textoVerTodoApk), findsNothing, reason: 'sin notas no hay enlace');
      expect(tester.takeException(), isNull);
    });

    testWidgets('notas inválido: sin «Ver todo lo nuevo»', (WidgetTester tester) async {
      final AvisoApk a = await crear(json(extra: '"notas":"https://otro.test/x","novedades":{"nuevo":["Algo."]}'));
      await poner(tester, a, ancho: 360, modo: Brightness.dark);
      expect(find.text('Algo.'), findsOneWidget);
      expect(find.text(textoVerTodoApk), findsNothing);
    });

    testWidgets('«Descargar» usa apk y «Ver todo lo nuevo» abre notas', (WidgetTester tester) async {
      final AvisoApk a = await crear(completo);
      await poner(tester, a, ancho: 360, modo: Brightness.light);
      await tester.tap(find.text(textoVerTodoApk));
      await tester.pump();
      expect(notasAbiertas, <Uri>[Uri.parse(paginaNotas)]);
      expect(abiertas, isEmpty);
      await tester.tap(find.text('Descargar'));
      await tester.pump();
      expect(abiertas, <Uri>[Uri.parse(apkDirecto)]);
    });

    testWidgets('accesibilidad: título como encabezado, lista y enlace con nombre', (WidgetTester tester) async {
      final AvisoApk a = await crear(completo);
      await poner(tester, a, ancho: 360, modo: Brightness.light);
      final SemanticsHandle h = tester.ensureSemantics();
      expect(tester.getSemantics(find.text(textoTituloApk)), containsSemantics(isHeader: true));
      Finder con(String etiqueta) =>
          find.byWidgetPredicate((Widget w) => w is Semantics && (w.properties.label ?? '').startsWith(etiqueta));
      expect(con('Lo nuevo en la versión 0.39.1: 3 cosas'), findsOneWidget);
      expect(
        tester.getSemantics(con(textoVerTodoApk)),
        containsSemantics(isLink: true, isButton: true, hasTapAction: true),
      );
      h.dispose();
    });
  });
}
