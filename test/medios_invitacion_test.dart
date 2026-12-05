import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/pantallas/estado_cuenta.dart';
import 'package:misan/pantallas/invitacion.dart';
import 'package:misan/pantallas/numeros.dart';
import 'package:misan/tema.dart';

/// Medio número (0.12.1): la invitación, el estado de cuenta y los textos de las pantallas del san.
void main() {
  // La fuente de pruebas (Ahem) falsea los desbordes: se cargan las reales.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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

  Widget envolver(Widget hijo) => MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(body: ListView(children: <Widget>[hijo])),
      );

  SanNuevo invitacion({required int ocupados, int apartados = 0}) => SanNuevo(
        nombre: 'San de medios',
        cuota: 1000,
        participantes: 10,
        calendario: calendarioDeFrecuencia('mensual'),
        primerPago: DateTime(2027, 1, 12),
        organiza: Gente.yokasta,
        modalidad: ModalidadSan.porNumeros,
        topeNumeros: 10,
        numerosPorFecha: 20,
        numerosOcupados: ocupados,
        apartados: apartados,
        asignaNumeros: apartados > 0 ? AsignaNumeros.organizadora : AsignaNumeros.cadaQuien,
        medios: true,
      );

  IconButton boton(WidgetTester tester, String tooltip) => tester.widget<IconButton>(
      find.byWidgetPredicate((Widget w) => w is IconButton && w.tooltip == tooltip));

  testWidgets('invitación con medios: quedan ½ y el contador no deja pasar de lo que queda',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(envolver(TarjetaInvitacion(san: invitacion(ocupados: 199))));
    expect(find.text('Cupo de 100 números · quedan ½'), findsOneWidget);
    expect(find.text('Hasta 5 números por persona'), findsOneWidget);
    expect(find.text('½'), findsOneWidget);
    expect(boton(tester, 'Agregar medio número').onPressed, isNull);
    expect(boton(tester, 'Quitar medio número').onPressed, isNull);
    expect(find.textContaining('Pagas RD\$500 cada'), findsWidgets);
    expect(find.textContaining('cobras RD\$5,000 en tu fecha'), findsOneWidget);
  });

  testWidgets('invitación con medios: con 1½ libres se elige de ½ en ½, de ½ a 1½',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(envolver(TarjetaInvitacion(san: invitacion(ocupados: 197))));
    expect(find.text('Cupo de 100 números · quedan 1½'), findsOneWidget);
    // Arranca en lo más que se puede (4 > 1½): 1½.
    expect(find.text('1½'), findsOneWidget);
    expect(boton(tester, 'Agregar medio número').onPressed, isNull);
    await tester.tap(find.byWidgetPredicate((Widget w) => w is IconButton && w.tooltip == 'Quitar medio número'));
    await tester.pump();
    expect(find.text('1'), findsWidgets);
    await tester.tap(find.byWidgetPredicate((Widget w) => w is IconButton && w.tooltip == 'Quitar medio número'));
    await tester.pump();
    expect(find.text('½'), findsOneWidget);
    expect(boton(tester, 'Quitar medio número').onPressed, isNull);
    expect(boton(tester, 'Agregar medio número').onPressed, isNotNull);
  });

  testWidgets('invitación con medios y números apartados: «te apartó medio número»',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(envolver(TarjetaInvitacion(san: invitacion(ocupados: 100, apartados: 1))));
    expect(find.text('Yokasta R. te apartó medio número'), findsOneWidget);
    expect(find.text('Pagas RD\$500 cada fecha · cobras RD\$5,000 una vez'), findsOneWidget);
    expect(find.text('Sí, entro con medio número'), findsOneWidget);
  });

  testWidgets('invitación sin medios: igual que antes', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(envolver(TarjetaInvitacion(san: sanCooperativa)));
    expect(find.text('Yokasta R. te apartó 5 números'), findsOneWidget);
    expect(find.text('Pagas RD\$5,000 cada fecha · cobras RD\$50,000 una vez'), findsOneWidget);
  });

  group('un san traído con ½, 1 y 1½', () {
    final San san = sanDeImportacion(
        const <FilaImportada>[
          FilaImportada(nombre: 'Ana Pérez', telefono: '809-555-0141', numeros: 1, medio: true, fechaTexto: '17/12/2026'),
          FilaImportada(nombre: 'Beto Gil', telefono: '809-555-0142', numeros: 0, medio: true, fechaTexto: '17/12/2026'),
          FilaImportada(nombre: 'Carla Soto', telefono: '809-555-0143', numeros: 1, fechaTexto: '24/12/2026'),
          FilaImportada(nombre: 'Dani Paz', telefono: '809-555-0144', numeros: 1, fechaTexto: '24/12/2026'),
        ],
        1000);

    testWidgets('estado de cuenta: 1½ y medio número con sus montos', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Miembro ana = san.participaciones[0].miembro;
      final Miembro beto = san.participaciones[1].miembro;
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaEstadoCuenta(san: san, miembro: ana),
      ));
      expect(find.textContaining('1½ números · pagas RD\$1,500 por fecha · cobras RD\$3,000'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaEstadoCuenta(san: san, miembro: beto),
      ));
      expect(find.textContaining('medio número · pagas RD\$500 por fecha · cobras RD\$1,000'), findsOneWidget);
    });

    testWidgets('Miembros: ½, 1 y 1½ salen con la palabra y con montos exactos', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaSanNumeros(pestana: 2, san: san),
      ));
      await tester.pump();
      expect(find.textContaining('1½ números · RD\$1,500 por fecha'), findsOneWidget);
      expect(find.textContaining('medio número · RD\$500 por fecha'), findsOneWidget);
      expect(find.textContaining('1 número · RD\$1,000 por fecha'), findsNWidgets(2));
      expect(find.text('4 participantes · 4 números'), findsOneWidget);
    });
  });
}
