import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/marco_entrar.dart' show cuadrosDeParejaEntrar;
import 'package:misan/servidor/modo.dart';
import 'package:misan/tema.dart';
import 'package:misan/version/aviso_apk.dart';
import 'package:misan/version/version.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.41.1 (pulido): la tarjeta de la APK, WhatsApp, «Tu celular», Perfil y «Revisa tu correo». Datos inventados.
void main() {
  const String direccion = 'https://ejemplo.test/android/ultima.json';
  const String apk = 'https://ejemplo.test/android/MiSan.apk';

  String json({String extra = '', int compilacion = 999, String version = '9.9.9'}) =>
      '{"version":"$version","compilacion":$compilacion,"url":"$apk"${extra.isEmpty ? '' : ',$extra'}}';

  void ventana(WidgetTester tester, double ancho, double alto) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 61));
  }

  group('tarjeta de la APK', () {
    late DateTime reloj;
    String? guardado;

    AvisoApk crear({String? texto, String? previo, bool abre = true}) {
      reloj = DateTime(2026, 12, 20, 8);
      guardado = previo;
      final AvisoApk a = AvisoApk();
      a.usarParaPruebas(
        direccion: direccion,
        compilacion: 142,
        leer: (Uri u) async => texto ?? json(),
        ahora: () => reloj,
        abrir: (Uri u) async => abre,
        leerAhoraNo: () async => guardado,
        guardarAhoraNo: (String v) async => guardado = v,
      );
      return a;
    }

    Future<void> pintar(WidgetTester tester, AvisoApk a) async {
      ventana(tester, 390, 844);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(body: ListView(children: <Widget>[AvisoApkEnInicio(aviso: a)])),
      ));
      await tester.pump();
    }

    testWidgets('después de «Descargar» dice qué sigue (F26)', (WidgetTester tester) async {
      final AvisoApk a = crear();
      await a.revisar();
      await pintar(tester, a);
      expect(find.text(textoPasosApk), findsNothing);
      await tester.tap(find.text('Descargar'));
      await tester.pump();
      expect(find.text(textoPasosApk), findsOneWidget);
      expect(textoPasosApk, contains('Instalar de todas formas'));
    });

    testWidgets('con solo arreglos el enlace dice «Ver todo lo que cambió» (F54)', (WidgetTester tester) async {
      final AvisoApk soloArreglos = crear(
          texto: json(extra: '"notas":"https://ejemplo.test/android/","novedades":{"arreglado":["Uno."]}'));
      await soloArreglos.revisar();
      await pintar(tester, soloArreglos);
      expect(find.text('LO ARREGLADO'), findsOneWidget);
      expect(find.text(textoVerCambiosApk), findsOneWidget);
      expect(find.text(textoVerTodoApk), findsNothing);
      final AvisoApk conNuevo = crear(
          texto: json(extra: '"notas":"https://ejemplo.test/android/","novedades":{"nuevo":["Uno."]}'));
      await conNuevo.revisar();
      await pintar(tester, conNuevo);
      expect(find.text(textoVerTodoApk), findsOneWidget);
    });

    testWidgets('ninguna letra de la tarjeta baja de 12 (F55)', (WidgetTester tester) async {
      final AvisoApk a = crear(
          texto: json(extra: '"notas":"https://ejemplo.test/android/","novedades":{"nuevo":["Uno."]}'));
      await a.revisar();
      await pintar(tester, a);
      final Iterable<Text> textos = tester.widgetList<Text>(find.descendant(
          of: find.byType(AvisoApkEnInicio), matching: find.byType(Text)));
      for (final Text t in textos) {
        final double? tam = t.style?.fontSize;
        if (tam != null) expect(tam, greaterThanOrEqualTo(12), reason: t.data);
      }
    });

    test('«Ahora no» se guarda y la tarjeta sigue escondida 3 días, no más (F56)', () async {
      final AvisoApk a = crear();
      await a.revisar();
      a.ahoraNo();
      await Future<void>.delayed(Duration.zero);
      expect(guardado, startsWith('9.9.9|'));
      // Otro arranque, dos días después: sigue escondida.
      final String viejo = guardado!;
      final AvisoApk b = crear(previo: viejo);
      reloj = reloj.add(const Duration(days: 2));
      await b.revisar();
      expect(b.visible, isFalse);
      // Cuatro días después: vuelve.
      final AvisoApk c = crear(previo: viejo);
      reloj = reloj.add(const Duration(days: 4));
      await c.revisar();
      expect(c.visible, isTrue);
    });

    test('una versión más nueva vuelve a salir aunque se haya dicho «Ahora no» (F56)', () async {
      final AvisoApk a = crear(texto: json(version: '9.9.10'), previo: '9.9.9|${DateTime(2026, 12, 20, 7).millisecondsSinceEpoch}');
      await a.revisar();
      expect(a.visible, isTrue);
    });
  });

  group('Perfil', () {
    testWidgets('versión: «de prueba» solo fuera de la dirección real (F32)', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      addTearDown(() => entornoDePruebaForzado = null);
      telefonoReal(tester);
      tester.view.physicalSize = const Size(390, 2400);
      entornoDePruebaForzado = false;
      await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
      await tester.pumpAndSettle();
      expect(find.text(textoVersion), findsOneWidget);
      expect(find.textContaining('versión conectada de prueba'), findsNothing);
      await cerrar(tester);
      entornoDePruebaForzado = true;
      await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
      await tester.pumpAndSettle();
      expect(find.text('$textoVersion · versión conectada de prueba'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('la fila del celular tiene flecha, el correo sale una vez y no hay «1 san» (F31, F64)',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['mi_celular'] = <Object?>[
        <String, Object?>{'telefono': '+18095550142', 'validado': true},
      ];
      prepararReal(f);
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
      await tester.pumpAndSettle();
      final Finder fila = find.ancestor(of: find.text('Celular'), matching: find.byType(InkWell)).first;
      expect(find.descendant(of: fila, matching: find.byIcon(Icons.chevron_right_rounded)), findsWidgets);
      expect(find.text('ana@ejemplo.com'), findsOneWidget);
      expect(find.text('Correo'), findsNothing);
      expect(find.text('1 san'), findsNothing);
      expect(find.text('Ajustes'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('«Tu celular»', () {
    Future<void> abrir(WidgetTester tester, {bool validado = false}) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['mi_celular'] = <Object?>[
        <String, Object?>{'telefono': '+18095550142', 'validado': validado},
      ];
      f.respuestasRpc['wa_estado'] = <String, Object?>{
        'disponible': true,
        'vinculado': false,
        'esperando_confirmacion': false,
        'termina_en': null,
        'desde': null,
        'celular_validado': validado,
        'numero': '18095550100',
      };
      prepararReal(f);
      ventana(tester, 390, 2000);
      // Por Perfil, que es quien lee el celular del servidor.
      await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Celular'));
      await tester.pumpAndSettle();
    }

    testWidgets('sin emoji de bandera: la sigla (F66), y la razón del botón apagado (F30)', (WidgetTester tester) async {
      await abrir(tester);
      expect(find.text('🇩🇴'), findsNothing);
      expect(find.text('DO'), findsOneWidget);
      expect(find.text('Es el número que ya tienes guardado.'), findsOneWidget);
      expect(find.text('Si cambias el número, tendrás que validarlo otra vez por WhatsApp.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el estado de la validación va arriba del campo (F67)', (WidgetTester tester) async {
      await abrir(tester, validado: true);
      final double estado = tester.getTopLeft(find.text('Validado por WhatsApp.')).dy;
      final double campo = tester.getTopLeft(find.byType(TextField)).dy;
      expect(estado, lessThan(campo));
      await cerrar(tester);
    });
  });

  group('WhatsApp', () {
    ServidorFalso conWa({bool celularValidado = false}) {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['wa_estado'] = <String, Object?>{
        'disponible': true,
        'vinculado': false,
        'esperando_confirmacion': false,
        'termina_en': null,
        'desde': null,
      };
      if (celularValidado) {
        f.respuestasRpc['mi_celular'] = <Object?>[
          <String, Object?>{'telefono': '+18095550142', 'validado': true},
        ];
      }
      return f;
    }

    testWidgets('botón apagado: dice por qué (F30)', (WidgetTester tester) async {
      prepararReal(conWa());
      ventana(tester, 390, 2000);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/como-te-avisamos'));
      await tester.pumpAndSettle();
      expect(find.text('Marca la casilla para poder conectar.'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(find.text('Marca la casilla para poder conectar.'), findsNothing);
      // Sin la oferta de «Sí, mándamelos», tampoco sale la muestra del aviso.
      expect(find.text('Así te llega un aviso'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('con el celular validado: un solo botón «Sí, mándamelos» (F29) y el título coincide con la fila (F63)',
        (WidgetTester tester) async {
      final ServidorFalso f = conWa(celularValidado: true);
      prepararReal(f);
      ventana(tester, 390, 2000);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Avisos por WhatsApp'));
      await tester.tap(find.text('Avisos por WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.text('Avisos por WhatsApp'), findsOneWidget);
      expect(find.textContaining('ya está validado'), findsOneWidget);
      expect(find.text('Sí, mándamelos'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Conectar WhatsApp'), findsNothing);
      // 0.41.2: bajo la oferta, cómo llega un aviso (la burbuja no se lee: solo «Ejemplo de aviso por WhatsApp»).
      expect(find.text('Así te llega un aviso'), findsOneWidget);
      expect(find.textContaining('toca pagar tu cuota de RD\$1,000'), findsOneWidget);
      expect(find.text('9:00 a. m.'), findsOneWidget);
      expect(find.text('Solo avisos de tu san: cuándo pagas y cuándo cobras.'), findsOneWidget);
      expect(find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == 'Ejemplo de aviso por WhatsApp'), findsOneWidget);
      expect(find.ancestor(of: find.textContaining('San de la oficina'), matching: find.byType(ExcludeSemantics)), findsWidgets);
      await cerrar(tester);
    });
  });

  group('«Revisa tu correo»', () {
    Future<void> alCodigo(WidgetTester tester) async {
      ventana(tester, 390, 844);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
      await tester.pump();
      await tester.ensureVisible(find.text('Enviarme el código'));
      await tester.tap(find.text('Enviarme el código'));
      await tester.pumpAndSettle();
    }

    testWidgets('puntos por las cifras que faltan, las escritas en su casilla (F60)', (WidgetTester tester) async {
      prepararReal(ServidorFalso());
      await alCodigo(tester);
      for (int i = 0; i < 6; i++) {
        expect(find.byKey(ValueKey<String>('punto $i')), findsOneWidget);
      }
      await tester.enterText(find.byKey(const ValueKey<String>('campo del código')), '482');
      await tester.pump();
      expect(find.text('4'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('punto 2')), findsNothing);
      expect(find.byKey(const ValueKey<String>('punto 3')), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«Pegar el código» toma las 6 cifras de lo copiado (F61)', (WidgetTester tester) async {
      prepararReal(ServidorFalso());
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
        if (c.method == 'Clipboard.getData') return <String, Object?>{'text': 'Tu código es 482 910. Vale 10 minutos.'};
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await alCodigo(tester);
      await tester.tap(find.text('Pegar el código'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey<String>('campo del código'))).controller!.text, '482910');
      expect(find.text('Pegar el código'), findsNothing);
      await cerrar(tester);
    });

    test('el adorno de teléfono deja al menos dos cuadritos a la vista a 390 px (F62)', () {
      const Size tam = Size(390, 844);
      final List<Rect> c = cuadrosDeParejaEntrar(tam);
      final int visibles = c.where((Rect r) {
        final Rect d = r.intersect(Offset.zero & tam);
        return d.width > 0 && d.height > 0 && d.width * d.height >= r.width * r.height / 2;
      }).length;
      expect(visibles, 2);
    });
  });
}
