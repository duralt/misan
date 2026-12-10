import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/paises.dart';
import 'package:misan/widgets/campo_celular.dart';

/// 0.16.1: celulares de cualquier país. Cifras escritas a mano.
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
    BanderaPais.comoEmoji = true;
    estado.paisCelular = paisPorDefecto;
    estado.reiniciarCanalesRecordatorio();
  });

  Pais pais(String iso) => paisPorIso(iso)!;

  group('validar', () {
    test('dominicano: 10 dígitos con 809, 829 o 849', () {
      expect(celularValido(pais('DO'), '8095550142'), isTrue);
      expect(celularValido(pais('DO'), '8295550142'), isTrue);
      expect(celularValido(pais('DO'), '8495550142'), isTrue);
      expect(celularValido(pais('DO'), '7875550142'), isFalse);
      expect(celularValido(pais('DO'), '809555014'), isFalse);
      expect(celularValido(pais('DO'), '80955501420'), isFalse);
      expect(celularValido(pais('DO'), '809-555-0142'), isFalse);
    });

    test('estadounidense: 10 dígitos de cualquier área', () {
      expect(celularValido(pais('US'), '2015550123'), isTrue);
      expect(celularValido(pais('US'), '201555012'), isFalse);
    });

    test('español: 9 dígitos', () {
      expect(celularValido(pais('ES'), '612345678'), isTrue);
      expect(celularValido(pais('ES'), '61234567'), isFalse);
      expect(celularValido(pais('ES'), '6123456789'), isFalse);
    });

    test('uno genérico (Suiza, 9 dígitos)', () {
      expect(celularValido(pais('CH'), '791234567'), isTrue);
      expect(celularValido(pais('CH'), '79123456'), isFalse);
      expect(celularValido(pais('CH'), '79123456a'), isFalse);
    });

    test('el error es uno solo y nombra al país', () {
      expect(errorDeCelular(pais('DO')), 'Ese número no parece de República Dominicana. Revísalo.');
      expect(errorDeCelular(pais('ES')), 'Ese número no parece de España. Revísalo.');
    });
  });

  group('leer lo escrito o pegado', () {
    test('con «+» o «00» el país se reconoce solo', () {
      expect(leerCelular('+34 612 34 56 78'), '+34612345678');
      expect(leerCelular('0034 612 34 56 78'), '+34612345678');
      expect(leerCelular('+1 (809) 555-0142'), '+18095550142');
      expect(leerCelular('+44 7123 456789'), '+447123456789');
      expect(leerCelular('+34 612 34'), isNull);
      expect(leerCelular('+999 123'), isNull);
    });

    test('sin «+» se toma el país elegido', () {
      expect(leerCelular('612 34 56 78', porDefecto: pais('ES')), '+34612345678');
      expect(leerCelular('201-555-0123', porDefecto: pais('US')), '+12015550123');
      expect(leerCelular('1 201 555 0123', porDefecto: pais('US')), '+12015550123');
      expect(leerCelular('612 34 56 78', porDefecto: pais('DO')), isNull);
    });

    test('un número viejo de 10 dígitos dominicano se entiende', () {
      expect(leerCelular('809-555-0141'), '+18095550141');
      expect(leerCelular('8295550142'), '+18295550142');
      expect(leerCelular('18495550143'), '+18495550143');
      expect(leerCelular('787-555-0143'), isNull);
      expect(leerCelular(''), isNull);
    });

    test('el +1 se reparte por área: Puerto Rico, Canadá, Jamaica, Estados Unidos', () {
      expect(paisDeE164('+18095550142')!.iso, 'DO');
      expect(paisDeE164('+17875550123')!.iso, 'PR');
      expect(paisDeE164('+14165550123')!.iso, 'CA');
      expect(paisDeE164('+18765550123')!.iso, 'JM');
      expect(paisDeE164('+12015550123')!.iso, 'US');
      expect(paisDeE164('+77012345678')!.iso, 'KZ');
      expect(paisDeE164('+79123456789')!.iso, 'RU');
      expect(paisDeE164('+34612345678')!.iso, 'ES');
    });

    test('problemaDeCelular: sin país o con el error del país', () {
      expect(problemaDeCelular(''), isNull);
      expect(problemaDeCelular('809-555-0141'), isNull);
      expect(problemaDeCelular('612 34 56 78'), 'Falta el país de este celular.');
      expect(problemaDeCelular('+34 12'), 'Ese número no parece de España. Revísalo.');
    });
  });

  group('mostrar', () {
    test('celularBonito', () {
      expect(celularBonito('+18095550142'), '+1 (809) 555-0142');
      expect(celularBonito('+34612345678'), '+34 612 34 56 78');
      expect(celularBonito('+525512345678'), '+52 55 1234 5678');
      expect(celularBonito('+573123456789'), '+57 312 345 6789');
      expect(celularBonito('+41791234567'), '+41 791 234 567');
      expect(celularBonito('809-555-0142'), '+1 (809) 555-0142');
    });

    test('celularEnmascarado deja ver el país', () {
      expect(celularEnmascarado('+34612345678'), '+34 ••• •• 56 78');
      expect(celularEnmascarado('+18095550142'), '+1 (809) •••-0142');
      expect(celularEnmascarado('+41791234567'), '+41 ••• 234 567');
    });

    test('el enlace de WhatsApp lleva el número completo, sin «+»', () {
      expect(urlWhatsApp('+34612345678'), 'https://wa.me/34612345678');
      expect(urlWhatsApp('809-555-0100'), 'https://wa.me/18095550100');
      expect(urlWhatsApp('+18095550100', texto: 'Hola, ¿vienes?'),
          'https://wa.me/18095550100?text=Hola%2C%20%C2%BFvienes%3F');
    });

    test('la bandera es el emoji de las dos letras', () {
      expect(pais('DO').bandera, '\u{1F1E9}\u{1F1F4}');
      expect(pais('ES').bandera, '\u{1F1EA}\u{1F1F8}');
    });
  });

  group('Sahara Occidental y Bonaire (0.16.3)', () {
    test('+212 con 5288 es Sahara Occidental; los demás +212, Marruecos', () {
      expect(paisDeE164('+212528812345')!.iso, 'EH');
      expect(paisDeE164('+212612345678')!.iso, 'MA');
      expect(leerCelular('+212528812345'), '+212528812345');
    });

    test('+599 con 7 de siete dígitos es Bonaire; con 9 es Curazao', () {
      expect(paisDeE164('+5997012345')!.iso, 'BQ');
      expect(paisDeE164('+59995551234')!.iso, 'CW');
      expect(paisPorIso('BQ')!.nombre, 'Bonaire');
      expect(paisPorIso('EH')!.nombre, 'Sahara Occidental');
    });
  });

  group('la lista de países', () {
    test('hay más de doscientos, sin ISO repetido, y cada ejemplo es válido y de su país', () {
      expect(paises.length, greaterThan(200));
      expect(<String>{for (final Pais p in paises) p.iso}.length, paises.length);
      for (final Pais p in paises) {
        expect(celularValido(p, p.ejemplo), isTrue, reason: p.iso);
        expect(paisDeE164(aE164(p, p.ejemplo)), p, reason: p.iso);
        expect(leerCelular(aE164(p, p.ejemplo)), aE164(p, p.ejemplo), reason: p.iso);
      }
    });

    test('primero República Dominicana, Estados Unidos, Puerto Rico y España; luego por nombre', () {
      final List<Pais> l = paisesParaElegir();
      expect(<String>[for (final Pais p in l.take(4)) p.iso], <String>['DO', 'US', 'PR', 'ES']);
      expect(l[4].nombre, 'Afganistán');
      expect(l[5].nombre, 'Albania');
      expect(l[6].nombre, 'Alemania');
    });

    test('el buscador encuentra por nombre, sin tildes, y por código', () {
      expect(<String>[for (final Pais p in paisesParaElegir('espa')) p.iso], <String>['ES']);
      expect(<String>[for (final Pais p in paisesParaElegir('REPUBLICA DOMINICANA')) p.iso], <String>['DO']);
      expect(<String>[for (final Pais p in paisesParaElegir('+34')) p.iso], <String>['ES']);
      expect(<String>[for (final Pais p in paisesParaElegir('34')) p.iso], <String>['ES']);
      expect(paisesParaElegir('+1').first.iso, 'DO');
      expect(paisesParaElegir('zzzz'), isEmpty);
    });
  });

  group('el país elegido se recuerda', () {
    test('el último país queda para el próximo campo', () {
      final AlmacenEnMemoria almacen = AlmacenEnMemoria();
      estado.limpiarEnMemoria();
      estado.usarAlmacen(almacen);
      expect(ControladorCelular().pais.iso, 'DO');
      final ControladorCelular c = ControladorCelular();
      c.pais = pais('ES');
      expect(ControladorCelular().pais.iso, 'ES');
      estado.limpiarEnMemoria();
      estado.usarAlmacen(almacen);
      expect(ControladorCelular().pais.iso, 'ES');
    });

    test('pegar «+34 612 34 56 78» en el campo cambia el país solo', () {
      estado.paisCelular = paisPorDefecto;
      final ControladorCelular c = ControladorCelular();
      c.ponerCelular('+34 612 34 56 78');
      expect(c.pais.iso, 'ES');
      expect(c.text, '612 34 56 78');
      expect(c.e164, '+34612345678');
    });
  });

  group('importar números de varios países', () {
    test('Excel con +, 00 y dominicanos de 10 dígitos', () {
      final TablaLeida t = leerTabla('Nombre\tTeléfono\tNúmeros\n'
          'Ana\t+34 612 34 56 78\t1\n'
          'Beto\t0044 7123 456789\t1\n'
          'Carla\t809-555-0141\t1\n'
          'Dani\t612 34 56 78\t1');
      expect(<String?>[for (final FilaImportada f in t.filas) f.telefonoOk],
          <String?>['+34612345678', '+447123456789', '+18095550141', null]);
      expect(problemaDeFila(t.filas.last, 1000, hayFechas: false), 'Falta el país de este celular.');
      expect(problemaDeFila(t.filas.first, 1000, hayFechas: false), isNull);
    });

    test('«ya está en este san»: se compara el número internacional completo', () {
      expect(leerCelular('809-555-0141'), leerCelular('+1 (809) 555-0141'));
      expect(leerCelular('809-555-0141') == leerCelular('+34 809 555 014'), isFalse);
    });
  });

  group('pantalla', () {
    Future<void> abrir(WidgetTester tester, {double ancho = 390}) async {
      tester.view.physicalSize = Size(ancho, 900);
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

    Finder conEtiqueta(String e) =>
        find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == e);

    String textoDelCampo(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    bool encendido(WidgetTester tester) => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirmar mi número'))
        .onPressed != null;

    testWidgets('el botón del país dice su nombre para el lector de pantalla',
        (WidgetTester tester) async {
      await abrir(tester);
      expect(conEtiqueta('País: República Dominicana, más 1. Cambiar.'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el botón del país es un botón con acción para el lector de pantalla (0.16.3)',
        (WidgetTester tester) async {
      await abrir(tester);
      final Semantics sem =
          tester.widget<Semantics>(conEtiqueta('País: República Dominicana, más 1. Cambiar.'));
      expect(sem.properties.button, isTrue);
      expect(sem.properties.onTap, isNotNull);
      await cerrar(tester);
    });

    testWidgets('un «+» a medio escribir deja el país elegido; elegir otro país lo limpia (0.16.3)',
        (WidgetTester tester) async {
      await abrir(tester);
      await tester.enterText(find.byType(TextField), '+3');
      await tester.pump();
      expect(find.text('+1'), findsOneWidget);
      expect(textoDelCampo(tester), '+3');
      await tester.tap(find.text('+1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('España'));
      await tester.pumpAndSettle();
      expect(find.text('+34'), findsOneWidget);
      expect(textoDelCampo(tester), '');
      await cerrar(tester);
    });

    testWidgets('el campo muestra el ejemplo del país como ayuda y «Celular» como etiqueta (0.16.3)',
        (WidgetTester tester) async {
      await abrir(tester);
      final InputDecoration d = tester.widget<TextField>(find.byType(TextField)).decoration!;
      expect(d.hintText, 'Ej.: 809-555-0142');
      expect(d.floatingLabelBehavior, FloatingLabelBehavior.always);
      await cerrar(tester);
    });

    testWidgets('elegir España en la hoja cambia el código y el ejemplo', (WidgetTester tester) async {
      await abrir(tester);
      await tester.tap(find.text('+1'));
      await tester.pumpAndSettle();
      expect(find.text('Elige el país'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Busca un país o un código'), 'espa');
      await tester.pumpAndSettle();
      expect(find.text('España'), findsOneWidget);
      expect(find.text('Francia'), findsNothing);
      await tester.tap(find.text('España'));
      await tester.pumpAndSettle();
      expect(find.text('+34'), findsOneWidget);
      expect(conEtiqueta('País: España, más 34. Cambiar.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '612345678');
      await tester.pump();
      expect(textoDelCampo(tester), '612 34 56 78');
      expect(encendido(tester), isTrue);
      await cerrar(tester);
    });

    testWidgets('pegar un número con «+34» cambia el país solo', (WidgetTester tester) async {
      await abrir(tester);
      await tester.enterText(find.byType(TextField), '+34 612 34 56 78');
      await tester.pump();
      expect(find.text('+34'), findsOneWidget);
      expect(textoDelCampo(tester), '612 34 56 78');
      expect(encendido(tester), isTrue);
      await cerrar(tester);
    });

    testWidgets('un número que no es del país muestra el único error', (WidgetTester tester) async {
      await abrir(tester);
      await tester.enterText(find.byType(TextField), '1115550123');
      await tester.pump();
      expect(find.text('Ese número no parece de República Dominicana. Revísalo.'), findsOneWidget);
      expect(encendido(tester), isFalse);
      await cerrar(tester);
    });

    testWidgets('sin banderas de color sale el código ISO en una pastilla, nunca un cuadro vacío',
        (WidgetTester tester) async {
      BanderaPais.comoEmoji = false;
      await abrir(tester);
      expect(find.text('DO'), findsOneWidget);
      expect(find.text('\u{1F1E9}\u{1F1F4}'), findsNothing);
      await tester.tap(find.text('+1'));
      await tester.pumpAndSettle();
      expect(find.text('ES'), findsOneWidget);
      expect(find.text('US'), findsOneWidget);
      await cerrar(tester);
    });

    for (final double ancho in <double>[320, 390]) {
      testWidgets('con letra al 200 % y $ancho px de ancho no se desborda', (WidgetTester tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await abrir(tester, ancho: ancho);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('+1'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('España'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('+34'), findsOneWidget);
        await cerrar(tester);
      });
    }
  });
}
