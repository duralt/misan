import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/version/aviso_apk.dart' show maxLetrasNovedad;
import 'package:misan/widgets/codigo_correo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.45.4: el código del correo puede traer 6 u 8 cifras. Datos inventados.
void main() {
  final Finder campo = find.byKey(const ValueKey<String>('campo del código'));

  Future<ServidorFalso> alCodigo(WidgetTester tester, String bueno) async {
    final ServidorFalso f = ServidorFalso(codigoBueno: bueno);
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 61));
  }

  int entradas(ServidorFalso f) => f.llamadas.where((String l) => l.startsWith('entrarConCodigo')).length;

  String escrito(WidgetTester tester) => tester.widget<TextField>(campo).controller!.text;

  bool botonActivo(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Entrar')).onPressed != null;

  test('el código se saca de lo copiado', () {
    expect(codigoDeCorreoEn('482910'), '482910');
    expect(codigoDeCorreoEn('4829 1037'), '48291037');
    expect(codigoDeCorreoEn('4829-1037'), '48291037');
    expect(codigoDeCorreoEn('Tu código es 482 910. Vale 10 minutos.'), '482910');
    expect(codigoDeCorreoEn('Código 48291037, vale 10 minutos'), '48291037');
    expect(codigoDeCorreoEn('1234567'), isNull);
    expect(codigoDeCorreoEn('sin cifras'), isNull);
  });

  testWidgets('6 cifras escritas: no entra solo; con el botón sí', (WidgetTester tester) async {
    final ServidorFalso f = await alCodigo(tester, '482910');
    await teclearCodigo(tester, '482910');
    expect(entradas(f), 0);
    expect(botonActivo(tester), isTrue);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(entradas(f), 1);
    expect(sesionReal.actual, isNotNull);
    await cerrar(tester);
  });

  testWidgets('7 cifras no dejan enviar, ni con Enter', (WidgetTester tester) async {
    final ServidorFalso f = await alCodigo(tester, '48291037');
    await teclearCodigo(tester, '4829103');
    expect(botonActivo(tester), isFalse);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(entradas(f), 0);
    await cerrar(tester);
  });

  testWidgets('8 cifras escritas: entra solo', (WidgetTester tester) async {
    final ServidorFalso f = await alCodigo(tester, '48291037');
    await teclearCodigo(tester, '48291037');
    await tester.pumpAndSettle();
    expect(entradas(f), 1);
    expect(sesionReal.actual, isNotNull);
    await cerrar(tester);
  });

  testWidgets('6 cifras de golpe (pegadas o autocompletadas): entra solo', (WidgetTester tester) async {
    final ServidorFalso f = await alCodigo(tester, '482910');
    await tester.enterText(campo, '482910');
    await tester.pumpAndSettle();
    expect(entradas(f), 1);
    expect(sesionReal.actual, isNotNull);
    await cerrar(tester);
  });

  testWidgets('8 cifras pegadas con espacios: quedan limpias y entra solo', (WidgetTester tester) async {
    final ServidorFalso f = await alCodigo(tester, '48291037');
    await tester.enterText(campo, ' 4829 1037 ');
    await tester.pumpAndSettle();
    expect(entradas(f), 1);
    expect(sesionReal.actual, isNotNull);
    await cerrar(tester);
  });

  testWidgets('«Pegar el código» con 8 cifras separadas entra', (WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      if (c.method == 'Clipboard.getData') return <String, Object?>{'text': '4829-1037'};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final ServidorFalso f = await alCodigo(tester, '48291037');
    await tester.tap(find.text('Pegar el código'));
    await tester.pumpAndSettle();
    expect(entradas(f), 1);
    await cerrar(tester);
  });

  testWidgets('código malo pegado: se borra y se puede pegar otro', (WidgetTester tester) async {
    final ServidorFalso f = await alCodigo(tester, '48291037');
    await tester.enterText(campo, '11111111');
    await tester.pumpAndSettle();
    expect(escrito(tester), '');
    await tester.enterText(campo, '48291037');
    await tester.pumpAndSettle();
    expect(entradas(f), 2);
    expect(sesionReal.actual, isNotNull);
    await cerrar(tester);
  });

  test('las novedades 0.45.4 son cortas y están traducidas', () {
    Map<String, dynamic> leer(String ruta) => jsonDecode(File(ruta).readAsStringSync()) as Map<String, dynamic>;
    final List<String> lineas = (leer('novedades/0.45.4.json')['arreglado'] as List<dynamic>).cast<String>();
    expect(lineas, isNotEmpty);
    for (final String idioma in <String>['en', 'fr']) {
      final Map<String, dynamic> c = leer('assets/idiomas/$idioma.json');
      for (final String l in lineas) {
        expect(l.length, lessThan(maxLetrasNovedad));
        expect(c[l], isNotEmpty);
        expect((c[l] as String).length, lessThan(maxLetrasNovedad));
      }
    }
  });
}
