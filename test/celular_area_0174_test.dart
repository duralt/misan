import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/paises.dart';
import 'package:misan/widgets/campo_celular.dart';

/// 0.17.4: el país del +1 se reconoce por el código de área, y por el «+» o «00». Números inventados.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.reiniciarCanalesRecordatorio();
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
    estado.paisCelular = paisPorDefecto;
    estado.reiniciarCanalesRecordatorio();
  });

  group('paisDelMasUno', () {
    test('por código de área', () {
      expect(paisDelMasUno('978')!.iso, 'US');
      expect(paisDelMasUno('809')!.iso, 'DO');
      expect(paisDelMasUno('829')!.iso, 'DO');
      expect(paisDelMasUno('849')!.iso, 'DO');
      expect(paisDelMasUno('787')!.iso, 'PR');
      expect(paisDelMasUno('939')!.iso, 'PR');
      expect(paisDelMasUno('416')!.iso, 'CA');
      expect(paisDelMasUno('876')!.iso, 'JM');
      expect(paisDelMasUno('242')!.iso, 'BS');
    });

    test('con menos de 3 cifras o un área imposible, nulo', () {
      expect(paisDelMasUno('97'), isNull);
      expect(paisDelMasUno('911'), isNull);
      expect(paisDelMasUno('155'), isNull);
    });

    test('la tabla tiene los códigos que no son de Estados Unidos', () {
      expect(areasDelMasUno.length, greaterThan(80));
      expect(areasDelMasUno.containsKey('978'), isFalse);
      expect(areasDelMasUno['257']!.iso, 'CA');
    });
  });

  group('en el campo', () {
    Future<void> abrir(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/registro/telefono'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }

    ControladorCelular ctl(WidgetTester tester) =>
        tester.widget<CampoCelular>(find.byType(CampoCelular)).controlador;

    Future<void> escribir(WidgetTester tester, String t) async {
      await tester.enterText(find.byType(TextField), t);
      await tester.pump();
    }

    testWidgets('con RD elegido, 978 555 0142 pasa a Estados Unidos y avisa', (WidgetTester tester) async {
      await abrir(tester);
      expect(ctl(tester).pais.iso, 'DO');
      await escribir(tester, '9785550142');
      expect(ctl(tester).pais.iso, 'US');
      expect(ctl(tester).e164, '+19785550142');
      expect(find.text('Parece un número de Estados Unidos. Cambiamos el país.'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con Estados Unidos elegido, 809 555 0142 pasa a República Dominicana', (WidgetTester tester) async {
      estado.paisCelular = paisPorIso('US')!;
      await abrir(tester);
      await escribir(tester, '8095550142');
      expect(ctl(tester).pais.iso, 'DO');
      expect(ctl(tester).e164, '+18095550142');
      await cerrar(tester);
    });

    testWidgets('787 es Puerto Rico, 416 Canadá y 876 Jamaica', (WidgetTester tester) async {
      await abrir(tester);
      for (final (String n, String iso) in <(String, String)>[
        ('7875550142', 'PR'),
        ('4165550142', 'CA'),
        ('8765550142', 'JM'),
      ]) {
        await escribir(tester, '');
        await escribir(tester, n);
        expect(ctl(tester).pais.iso, iso, reason: n);
      }
      await cerrar(tester);
    });

    testWidgets('+34 612 555 014 pegado con RD elegido: España y el campo con el número local',
        (WidgetTester tester) async {
      await abrir(tester);
      await escribir(tester, '+34 612 555 014');
      expect(ctl(tester).pais.iso, 'ES');
      expect(ctl(tester).text, '612 55 50 14');
      expect(ctl(tester).e164, '+34612555014');
      await cerrar(tester);
    });

    testWidgets('0052 55 5555 0142 es México', (WidgetTester tester) async {
      await abrir(tester);
      await escribir(tester, '0052 55 5555 0142');
      expect(ctl(tester).pais.iso, 'MX');
      expect(ctl(tester).e164, '+525555550142');
      await cerrar(tester);
    });

    testWidgets('con México elegido, 809 555 0142 NO cambia el país', (WidgetTester tester) async {
      estado.paisCelular = paisPorIso('MX')!;
      await abrir(tester);
      await escribir(tester, '8095550142');
      expect(ctl(tester).pais.iso, 'MX');
      expect(find.textContaining('Parece un número de'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('si se vuelve a elegir a mano RD con 978 escrito, no cambia solo otra vez',
        (WidgetTester tester) async {
      await abrir(tester);
      await escribir(tester, '9785550142');
      expect(ctl(tester).pais.iso, 'US');
      ctl(tester).pais = paisPorIso('DO')!;
      await tester.pump();
      await escribir(tester, '978555014');
      await escribir(tester, '9785550143');
      expect(ctl(tester).pais.iso, 'DO');
      await cerrar(tester);
    });
  });
}
