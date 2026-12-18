import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/grupo.dart';
import 'package:misan/widgets/iconos.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.39.2: «Celular» de Perfil lleva el ícono del celular y «Validado por WhatsApp» queda en una sola línea bajo el
/// número. Datos inventados.
void main() {
  // La letra de verdad: con la de las pruebas cada letra mide lo que su tamaño y nada cabe.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final FontLoader l = FontLoader('IBMPlexSans');
    for (final String a in <String>[
      'IBMPlexSans-Regular.ttf',
      'IBMPlexSans-Medium.ttf',
      'IBMPlexSans-SemiBold.ttf',
      'IBMPlexSans-Bold.ttf',
    ]) {
      l.addFont(Future<ByteData>.value(ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
    }
    await l.load();
  });

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 61));
  }

  Future<void> montarFila(WidgetTester tester, {required bool ancho}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: construirTema(paletaMarca, Brightness.light),
      home: MediaQuery(
        data: const MediaQueryData(size: Size(360, 800), textScaler: TextScaler.linear(1.3)),
        child: Scaffold(
          body: Fila(
            titulo: 'Celular',
            subtitulo: 'Validado por WhatsApp',
            subtituloIcono: Icons.check_rounded,
            fin: const Text('+1 (809) 555-0123'),
            subtituloAncho: ancho,
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('Perfil real: la fila «Celular» lleva el ícono del celular, no el de la persona',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mi_celular'] = <Object?>[
      <String, Object?>{'telefono': '+18095550123', 'validado': true},
    ];
    f.respuestasRpc['wa_estado'] = <String, Object?>{
      'disponible': true,
      'vinculado': true,
      'esperando_confirmacion': false,
      'termina_en': null,
      'desde': null,
      'celular_validado': true,
      'numero': '18095550100',
    };
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Validado por WhatsApp'), findsOneWidget);
    final Finder fila = find.ancestor(of: find.text('Celular'), matching: find.byType(Fila));
    expect(fila, findsOneWidget);
    final Widget? inicio = tester.widget<Fila>(fila).inicio;
    expect(inicio, isA<CuadritoIcono>());
    expect((inicio! as CuadritoIcono).icono, IconoMiSan.telefono);
    expect((inicio as CuadritoIcono).icono, isNot(IconoMiSan.persona));
    await cerrar(tester);
  });

  testWidgets('subtituloAncho: el subtítulo en una sola línea, bajo el valor, sin desbordes (360, letra 1.3)',
      (WidgetTester tester) async {
    await montarFila(tester, ancho: true);
    expect(tester.takeException(), isNull);
    final Rect valor = tester.getRect(find.text('+1 (809) 555-0123'));
    final Rect sub = tester.getRect(find.text('Validado por WhatsApp'));
    final Rect titulo = tester.getRect(find.text('Celular'));
    final RenderParagraph p = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text('Validado por WhatsApp'), matching: find.byType(RichText)).first);
    expect(p.size.height, closeTo(p.getMaxIntrinsicHeight(double.infinity), 0.5));
    expect(sub.top, greaterThanOrEqualTo(valor.bottom));
    expect(sub.top, greaterThanOrEqualTo(titulo.bottom));
    expect(sub.left, lessThan(valor.left));
    expect(valor.right, lessThanOrEqualTo(360));
    expect(sub.right, lessThanOrEqualTo(360));
  });

  testWidgets('sin subtituloAncho: el subtítulo sigue a la izquierda del valor, como hoy', (WidgetTester tester) async {
    await montarFila(tester, ancho: false);
    expect(tester.takeException(), isNull);
    final Rect valor = tester.getRect(find.text('+1 (809) 555-0123'));
    final Rect sub = tester.getRect(find.text('Validado por WhatsApp'));
    expect(sub.right, lessThanOrEqualTo(valor.left));
  });
}
