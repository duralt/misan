import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/pantallas/dividir.dart';
import 'package:misan/pantallas/invitacion.dart';
import 'package:misan/tema.dart';

/// 0.15.7: quien solo participa crea su san, y «Dividir mi número».
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El estado se crea la primera vez que se toca: que sea con los roles normales.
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
    rolesDePrueba = null;
    estado.limpiarDivisiones();
    estado.limpiarPedidosPropios();
    estado.reiniciarCanalesRecordatorio();
  });

  const String sinPermiso = 'Esto lo hace quien organiza este san.';

  void soloParticipa() {
    rolesDePrueba = <String, Rol>{for (final San s in sanesTodos) s.id: Rol.participas};
  }

  void pantalla(WidgetTester tester, [double alto = 2400]) {
    tester.view.physicalSize = Size(390, alto);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta, {double alto = 2400}) async {
    pantalla(tester, alto);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> irA(WidgetTester tester, String ruta, Object? args) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed(ruta, arguments: args);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> demo(WidgetTester tester, String titulo) async {
    final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.scrollUntilVisible(find.text(titulo), 80, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(titulo));
    await tester.pump();
    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  /// Un san por números de muestra: cada número paga RD$2,000 por fecha y cobra RD$20,000.
  ContextoDivision contexto({
    int mitades = 2,
    int cuota = 2000,
    bool empezo = false,
    Miembro de = Gente.yokasta,
    String clave = 'contabilidad',
    String? sanId = 'contabilidad',
  }) =>
      ContextoDivision(
        clave: clave,
        sanId: sanId,
        sanNombre: 'San de Contabilidad',
        mitades: mitades,
        cuotaNumero: cuota,
        cobroNumero: cuota * 10,
        fecha: 'dom 27 dic 2026',
        empezo: empezo,
        organiza: Gente.yokasta,
        enlace: 'misan.do/u/CONTA2026',
        de: de,
      );

  DivisionDeNumero crear(ContextoDivision c, {int pasa = 1, String nombre = 'Nena R.'}) =>
      estado.crearDivision(c, nombre: nombre, celular: '809-555-0188', mitadesPasa: pasa);

  group('quien solo participa crea su propio san', () {
    testWidgets('«Nuevo san» sale en Sanes y en Inicio; en el san creado organiza, en los otros no',
        (WidgetTester tester) async {
      soloParticipa();
      await abrir(tester, '/sanes');
      expect(find.text('Nuevo san'), findsOneWidget);
      await cerrar(tester);
      await abrir(tester, '/inicio');
      expect(find.byTooltip('Nuevo san'), findsOneWidget);
      await cerrar(tester);

      // Crea uno por números, «Cada quien al entrar»: lleva a Invitar, que es de quien organiza.
      await abrir(tester, '/nuevo');
      await tester.tap(find.text('Por números'));
      await tester.pump();
      await tester.tap(find.text('Cada quien al entrar'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear san'));
      await tester.pumpAndSettle();
      expect(find.text(sinPermiso), findsNothing);
      expect(tester.takeException(), isNull);
      await cerrar(tester);

      // El san nuevo se organiza; los demás siguen sin poder.
      expect(puedeOrganizar(sanEnFormacion(sanEquipo)), isTrue);
      expect(sanesQueAdministras, isEmpty);
      await abrir(tester, '/inicio');
      await irA(tester, '/invitar', sanEquipo);
      expect(find.text(sinPermiso), findsNothing);
      await cerrar(tester);
      await abrir(tester, '/invitar');
      expect(find.text(sinPermiso), findsOneWidget);
      await cerrar(tester);
      await abrir(tester, '/san/contabilidad');
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar como plantilla'), findsNothing);
      expect(find.textContaining('Invitar'), findsNothing);
      await cerrar(tester);
    });
  });

  group('las cuentas de dividir', () {
    test('un número en dos: medio y medio, y las cuentas suman lo de antes', () {
      final DivisionDeNumero d = crear(contexto());
      expect(d.lineaTuya, 'Tú: medio número · pagas RD\$1,000 por fecha · te llegan RD\$9,000');
      expect(d.lineaDeLaOtra,
          'Nena R.: medio número · paga RD\$1,000 por fecha · le llegan RD\$9,000');
      expect(d.cuotaDe(d.mitadesTuyas) + d.cuotaDe(d.mitadesPasa), d.cuotaDe(2));
      expect(d.netoDe(d.mitadesTuyas) + d.netoDe(d.mitadesPasa), d.netoDe(2));
      expect(d.cobroDe(d.mitadesTuyas) + d.cobroDe(d.mitadesPasa), d.cobroDe(2));
    });

    test('2 de 4 números: dos y dos, y suman lo de antes', () {
      final DivisionDeNumero d = crear(contexto(mitades: 8), pasa: 4);
      expect(d.lineaTuya, 'Tú: 2 números · pagas RD\$4,000 por fecha · te llegan RD\$36,000');
      expect(d.lineaDeLaOtra,
          'Nena R.: 2 números · paga RD\$4,000 por fecha · le llegan RD\$36,000');
      expect(d.cuotaDe(4) + d.cuotaDe(4), d.cuotaDe(8));
      expect(d.netoDe(4) + d.netoDe(4), d.netoDe(8));
    });

    test('cuadra con el desglose de cobro del san: lo que le llega a quien lleva todo', () {
      soloParticipa();
      final ContextoDivision c = contextoDeSan(contabilidad)!;
      final int n = contabilidad.numerosDe(Gente.yokasta);
      final DivisionDeNumero d = crear(c, pasa: 2);
      expect(c.mitades, n * 2);
      expect(d.netoDe(c.mitades), contabilidad.cobroDeUnidades(n) - contabilidad.cuotaDe(Gente.yokasta));
    });

    test('divisiones posibles: de 1 número ½ y ½; de 2, 1 y 1; de ½ no hay', () {
      expect(contexto(mitades: 1).puedeDividir, isFalse);
      expect(contexto(mitades: 2).puedeDividir, isTrue);
      expect(contexto(mitades: 4).puedeDividir, isTrue);
      // Nadie queda con 1½: un total de 1½ no se divide.
      expect(contexto(mitades: 3).puedeDividir, isFalse);
      // La mitad de la cuota tiene que ser en pesos enteros.
      expect(contexto(cuota: 1001).puedeDividir, isFalse);
      expect(contexto(cuota: 1000).puedeDividir, isTrue);
    });

    test('solo hay botón en el san por números, no en el igual, ni en el que se rifa, ni en el que organizas',
        () {
      expect(contextoDeSan(oficina), isNull);
      expect(contextoDeSan(familiar), isNull);
      // En un san que organizas no divides tu número: ahí repartes en Armar.
      expect(contextoDeSan(contabilidad), isNull);
      expect(contextoDeSan(barrio), isNull);
      soloParticipa();
      expect(contextoDeSan(contabilidad), isNotNull);
      // En el que se rifa no se divide ni se lleva medio número.
      expect(contextoDeSan(barrio), isNull);
      expect(contextoDeSan(contabilidad)!.etiqueta, 'Dividir mis números');
    });
  });

  group('los estados', () {
    test('espera, aceptó la otra, aceptada', () {
      final DivisionDeNumero d = crear(contexto(mitades: 4), pasa: 2);
      expect(d.textoEstado, 'Esperando a Nena R.');
      expect(estado.divisionActiva('contabilidad')?.id, d.id);
      estado.respondeLaOtra(d.id, acepta: true);
      expect(estado.divisionPorId(d.id)!.textoEstado, 'Nena R. aceptó. Falta quien organiza.');
      expect(estado.simulaQuienOrganiza(d.id, acepta: true), isTrue);
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.aceptada);
      expect(estado.divisionActiva('contabilidad'), isNull);
      expect(estado.mitadesCedidas('contabilidad'), 2);
    });

    test('quien organiza no aceptó', () {
      final DivisionDeNumero d = crear(contexto());
      estado.simulaQuienOrganiza(d.id, acepta: false);
      expect(estado.divisionPorId(d.id)!.textoEstado,
          'Quien organiza no aceptó la división. Tu número sigue completo.');
      expect(estado.mitadesCedidas('contabilidad'), 0);
    });

    test('la otra persona no aceptó', () {
      final DivisionDeNumero d = crear(contexto());
      estado.respondeLaOtra(d.id, acepta: false);
      expect(estado.divisionPorId(d.id)!.textoEstado,
          'Nena R. no aceptó. Tu número sigue completo.');
    });

    test('cancelar deja el número completo y una sola división a la vez', () {
      final DivisionDeNumero d = crear(contexto());
      expect(estado.divisionActiva('contabilidad'), isNotNull);
      estado.cancelarDivision(d.id);
      expect(estado.divisionActiva('contabilidad'), isNull);
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.cancelada);
      expect(estado.mitadesCedidas('contabilidad'), 0);
    });

    test('con el san ya andando, aceptar deja la solicitud esperando el pago', () {
      final DivisionDeNumero d = crear(contexto(mitades: 10, de: Gente.franklin, empezo: true), pasa: 4);
      estado.respondeLaOtra(d.id, acepta: true);
      expect(estado.simulaQuienOrganiza(d.id, acepta: true), isTrue);
      final DivisionDeNumero despues = estado.divisionPorId(d.id)!;
      expect(despues.abierta, isTrue);
      expect(despues.orgAcepto, isTrue);
      expect(despues.fase, EstadoDivision.esperaPago);
      expect(estado.mitadesCedidas('contabilidad'), 0);
    });
  });

  group('la hoja de tres pasos', () {
    Future<void> abrirHoja(WidgetTester tester, ContextoDivision c) async {
      pantalla(tester);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        onGenerateRoute: (RouteSettings s) => MaterialPageRoute<void>(
          settings: s,
          builder: (BuildContext _) => s.name == '/division'
              ? PantallaDivision(id: s.arguments! as String)
              : Scaffold(
                  body: Builder(
                    builder: (BuildContext ctx) => TextButton(
                      onPressed: () => dividirMiNumero(ctx, c),
                      child: const Text('abrir'),
                    ),
                  ),
                ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    Future<void> paso1(WidgetTester tester) async {
      expect(find.text('¿Con quién lo divides?'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed,
          isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Nena R.');
      await tester.pump();
      // El celular también es obligatorio.
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed,
          isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Celular'), '809-555-0188');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
    }

    testWidgets('un número: salta «¿Cuánto le pasas?», resume y manda la invitación',
        (WidgetTester tester) async {
      await abrirHoja(tester, contexto());
      await paso1(tester);
      expect(find.text('¿Cuánto le pasas?'), findsNothing);
      expect(find.text('Tú: medio número · pagas RD\$1,000 por fecha · te llegan RD\$9,000'),
          findsOneWidget);
      expect(find.text('Nena R.: medio número · paga RD\$1,000 por fecha · le llegan RD\$9,000'),
          findsOneWidget);
      expect(find.text('Cobran en la misma fecha.'), findsOneWidget);
      expect(find.text('Quien organiza tiene que aceptar a Nena R.'), findsOneWidget);
      expect(find.text('Pedir la división'), findsNothing);
      await tester.tap(find.text('Enviar invitación'));
      await tester.pumpAndSettle();
      expect(find.text('Esperando a Nena R.'), findsOneWidget);
      expect(estado.divisiones.length, 1);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelaste la división. Tu número sigue completo.'), findsOneWidget);
    });

    testWidgets('cuatro números: se elige de 1 en 1 número y nunca sale 1½',
        (WidgetTester tester) async {
      await abrirHoja(tester, contexto(mitades: 8));
      await paso1(tester);
      expect(find.text('¿Cuánto le pasas?'), findsOneWidget);
      // Por defecto, la mitad: 2 números.
      expect(find.text('2 números'), findsOneWidget);
      expect(find.text('Te quedas con 2 números.'), findsOneWidget);
      await tester.tap(find.byTooltip('Más'));
      await tester.pump();
      expect(find.text('3 números'), findsOneWidget);
      expect(find.text('Te quedas con 1 número.'), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_rounded)).onPressed,
          isNull);
      await tester.tap(find.byTooltip('Menos'));
      await tester.tap(find.byTooltip('Menos'));
      await tester.pump();
      expect(find.text('1 número'), findsOneWidget);
      expect(find.textContaining('½'), findsNothing);
      expect(
          tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove_rounded)).onPressed,
          isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('Tú: 3 números · pagas RD\$6,000 por fecha · te llegan RD\$54,000'),
          findsOneWidget);
      expect(find.text('Nena R.: 1 número · paga RD\$2,000 por fecha · le llegan RD\$18,000'),
          findsOneWidget);
    });

    testWidgets('tres números: 2 y 1 (o 1 y 2), nunca 1½', (WidgetTester tester) async {
      await abrirHoja(tester, contexto(mitades: 6));
      await paso1(tester);
      expect(find.text('1 número'), findsOneWidget);
      await tester.tap(find.byTooltip('Más'));
      await tester.pump();
      expect(find.text('2 números'), findsOneWidget);
      expect(find.textContaining('½'), findsNothing);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_rounded)).onPressed,
          isNull);
    });

    testWidgets('dos números: 1 y 1', (WidgetTester tester) async {
      await abrirHoja(tester, contexto(mitades: 4));
      await paso1(tester);
      expect(find.text('1 número'), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_rounded)).onPressed,
          isNull);
      expect(
          tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove_rounded)).onPressed,
          isNull);
    });

    testWidgets('con el san ya empezado: se le pide a quien organiza', (WidgetTester tester) async {
      await abrirHoja(tester, contexto(empezo: true));
      await paso1(tester);
      expect(
          find.text(
              'El san ya empezó. Se lo pedimos a quien organiza, que revisa las cuentas antes de aceptar.'),
          findsOneWidget);
      expect(find.text('Enviar invitación'), findsNothing);
      await tester.tap(find.text('Pedir la división'));
      await tester.pumpAndSettle();
      expect(find.text('Esperando a Nena R.'), findsOneWidget);
    });
  });

  group('en la app', () {
    testWidgets('quien solo participa ve «Dividir mis números» en el menú y en su fila; en el san igual no',
        (WidgetTester tester) async {
      soloParticipa();
      await abrir(tester, '/san/contabilidad');
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Dividir mis números'), findsOneWidget);
      expect(find.text('Guardar como plantilla'), findsNothing);
      await cerrar(tester);
      await abrir(tester, '/san/contabilidad/miembros');
      expect(find.text('Dividir mis números'), findsOneWidget);
      await cerrar(tester);
      await abrir(tester, '/san/barrio');
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dividir'), findsNothing);
      await cerrar(tester);
      for (final String ruta in <String>['/san/familiar', '/san/oficina']) {
        await abrir(tester, ruta);
        await tester.tap(find.byTooltip('Más opciones'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Dividir'), findsNothing, reason: ruta);
        expect(find.textContaining('próximamente'), findsNothing, reason: ruta);
        await cerrar(tester);
      }
    });

    testWidgets('con una división en espera el botón dice «División en espera» y abre su estado',
        (WidgetTester tester) async {
      soloParticipa();
      crear(contextoDeSan(contabilidad)!, pasa: 2);
      await abrir(tester, '/san/contabilidad');
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Dividir mis números'), findsNothing);
      await tester.tap(find.text('División en espera'));
      await tester.pumpAndSettle();
      expect(find.text('Esperando a Nena R.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('quien organiza ve la solicitud en Inicio; quien solo participa, ni la solicitud ni el celular',
        (WidgetTester tester) async {
      final DivisionDeNumero d =
          crear(contexto(mitades: 10, de: Gente.franklin, empezo: true), pasa: 4);
      expect(estado.divisionesPorOrganizar.map((DivisionDeNumero x) => x.id), <String>[d.id]);
      await abrir(tester, '/inicio', alto: 3000);
      // «Para organizar» muestra tres tareas: la división puede estar detrás de «Ver N más».
      final Finder verMas = find.textContaining(RegExp(r'^Ver \d+ más$'));
      if (verMas.evaluate().isNotEmpty) {
        await tester.tap(verMas);
        await tester.pump();
      }
      expect(find.text('Aceptar una división'), findsOneWidget);
      expect(find.text('San de Contabilidad · Franklin T. con Nena R.'), findsOneWidget);
      await tester.tap(find.text('Aceptar una división'));
      await tester.pumpAndSettle();
      expect(find.text('Franklin T. con Nena R.'), findsOneWidget);
      expect(find.text('Celular de Nena R.: +1 (809) 555-0188'), findsOneWidget);
      expect(find.textContaining('Nena R. le paga a Franklin T. RD\$'), findsOneWidget);
      expect(find.text('No aceptar'), findsOneWidget);
      // El san ya anda: «Aceptar» deja la solicitud esperando que Nena R. pague.
      await tester.tap(find.text('Aceptar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Aceptaste. Falta que Nena R. le pague a Franklin T.'), findsOneWidget);
      expect(estado.divisionPorId(d.id)!.abierta, isTrue);
      expect(estado.divisionPorId(d.id)!.orgAcepto, isTrue);
      await cerrar(tester);

      soloParticipa();
      expect(estado.divisionesPorOrganizar, isEmpty);
      await abrir(tester, '/inicio', alto: 3000);
      expect(find.text('Aceptar una división'), findsNothing);
      await irA(tester, '/division', d.id);
      expect(find.text(sinPermiso), findsOneWidget);
      expect(find.textContaining('555-0188'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('quien organiza acepta un san sin empezar: queda hecha; «No aceptar» la rechaza',
        (WidgetTester tester) async {
      final DivisionDeNumero a = crear(contexto(mitades: 10, de: Gente.franklin), pasa: 4);
      estado.respondeLaOtra(a.id, acepta: true);
      await abrir(tester, '/inicio', alto: 3000);
      await irA(tester, '/division', a.id);
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(estado.divisionPorId(a.id)!.fase, EstadoDivision.aceptada);
      expect(estado.divisionesPorOrganizar, isEmpty);
      await cerrar(tester);

      final DivisionDeNumero b = crear(contexto(mitades: 10, de: Gente.franklin), pasa: 4);
      await abrir(tester, '/inicio', alto: 3000);
      await irA(tester, '/division', b.id);
      await tester.tap(find.text('No aceptar'));
      await tester.pumpAndSettle();
      expect(estado.divisionPorId(b.id)!.fase, EstadoDivision.orgNoAcepto);
      await cerrar(tester);
    });

    testWidgets('quien recibe la invitación ve la línea de arriba y sus cuentas, y acepta',
        (WidgetTester tester) async {
      final DivisionDeNumero d = crear(contexto(clave: 'familiar', sanId: null));
      await abrir(tester, '/inicio');
      await irA(tester, '/division/invitada', d.id);
      expect(find.text('Yokasta R. te invita a llevar la mitad de su número en «San de Contabilidad».'),
          findsOneWidget);
      expect(find.text('Pagas RD\$1,000 por fecha'), findsOneWidget);
      expect(find.text('Te llegan RD\$9,000'), findsOneWidget);
      expect(find.text('Cobras el dom 27 dic 2026'), findsOneWidget);
      await tester.tap(find.text('Aceptar'));
      await tester.pump();
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.aceptoOtra);
      await cerrar(tester);
    });
  });

  group('la invitación del San del almacén y la demostración', () {
    Widget envolver() => MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          onGenerateRoute: (RouteSettings s) => MaterialPageRoute<void>(
            settings: s,
            builder: (BuildContext _) => s.name == '/division'
                ? PantallaDivision(id: s.arguments! as String)
                : Scaffold(body: ListView(children: <Widget>[TarjetaInvitacion(san: sanAlmacen)])),
          ),
        );

    Future<void> hastaAceptada(WidgetTester tester) async {
      pantalla(tester, 4000);
      await tester.pumpWidget(envolver());
      await tester.pump();
      expect(find.text('Dividir mi número'), findsNothing);
      await tester.tap(find.text('Pedir mi puesto'));
      await tester.pump();
      expect(find.text('Dividir mi número'), findsNothing);
      await demo(tester, 'Me aceptaron');
      expect(find.textContaining('Ya estás dentro de'), findsOneWidget);
    }

    testWidgets('después de aceptar la invitación sale «Dividir mi número» y se puede dividir',
        (WidgetTester tester) async {
      await hastaAceptada(tester);
      expect(find.text('¿Lo vas a llevar con alguien?'), findsOneWidget);
      // Pidió 2 números: «Dividir mis números».
      await tester.tap(find.text('Dividir mis números'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Nena R.');
      await tester.enterText(find.widgetWithText(TextField, 'Celular'), '809-555-0188');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cuánto le pasas?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
      // 2 números de RD$1,000 por fecha, cada uno cobra RD$10,000: 1 y 1. El almacén tiene ganancia
      // de 5 %: de RD$10,000 se descuentan RD$1,000 de cuota y RD$500 de ganancia.
      expect(find.text('Tú: 1 número · pagas RD\$1,000 por fecha · te llegan RD\$8,500'),
          findsOneWidget);
      await tester.tap(find.text('Enviar invitación'));
      await tester.pumpAndSettle();
      expect(find.text('Esperando a Nena R.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('las dos acciones de Perfil › Demostración llevan la división hasta aceptada',
        (WidgetTester tester) async {
      await hastaAceptada(tester);
      await tester.tap(find.text('Dividir mis números'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Nena R.');
      await tester.enterText(find.widgetWithText(TextField, 'Celular'), '809-555-0188');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar invitación'));
      await tester.pumpAndSettle();
      await demo(tester, 'Hacer que la otra persona acepte la división');
      expect(find.text('Nena R. aceptó. Falta quien organiza.'), findsOneWidget);
      await demo(tester, 'Hacer que quien organiza acepte la división');
      expect(find.text('Listo: Nena R. y tú llevan su parte en la misma fecha.'), findsOneWidget);
      expect(estado.mitadesCedidas(sanAlmacen.codigo), 2);
      await cerrar(tester);
    });
  });

  group('los números van de medio o enteros', () {
    test('el control sube ½ → 1 → 2 → 3… y baja 3 → 2 → 1 → ½, nunca pasa por 1½', () {
      final List<int> sube = <int>[1];
      while (sube.last < 8) {
        sube.add(siguienteCantidad(sube.last, 2));
      }
      // En mitades: ½, 1, 2, 3, 4.
      expect(sube, <int>[1, 2, 4, 6, 8]);
      final List<int> baja = <int>[8];
      while (baja.last > 1) {
        baja.add(anteriorCantidad(baja.last, 2));
      }
      expect(baja, <int>[8, 6, 4, 2, 1]);
      expect(sube.every((int u) => cantidadValida(u, 2)), isTrue);
      expect(baja.every((int u) => cantidadValida(u, 2)), isTrue);
      // Un 1½ que llegue de fuera sube a 2 y baja a 1.
      expect(siguienteCantidad(3, 2), 4);
      expect(anteriorCantidad(3, 2), 2);
      // Sin medios, de 1 en 1.
      expect(siguienteCantidad(4), 5);
      expect(anteriorCantidad(4), 3);
    });

    test('el modelo rechaza 1½ y 2½, y acepta ½, 1, 2, 3…', () {
      for (final int u in <int>[1, 2, 4, 6, 8, 20]) {
        expect(cantidadValida(u, 2), isTrue, reason: '$u');
      }
      for (final int u in <int>[3, 5, 7, 19]) {
        expect(cantidadValida(u, 2), isFalse, reason: '$u');
      }
      expect(cantidadValida(3), isTrue);
    });

    Armado armado(List<int> numeros) => Armado(
          fechas: <DateTime>[DateTime(2027, 1, 12), DateTime(2027, 2, 12)],
          personas: <PersonaArmada>[
            PersonaArmada('p0', Gente.ana),
            PersonaArmada('p1', Gente.ramon),
          ],
          puestos: <Puesto>[
            for (int i = 0; i < numeros.length; i++) Puesto('p$i', numeros[i], i),
          ],
          cupo: 8,
          porFecha: 4,
          tope: 6,
          cuota: 1000,
          escala: 2,
        );

    test('un san sin terminar con 1½ marca a esa persona y no se borra', () {
      final Armado a = armado(<int>[3, 1]);
      expect(a.personasConCantidadMala.map((PersonaArmada p) => p.id), <String>['p0']);
      expect(a.cuadra, isFalse);
      expect(a.razones.first,
          'Ana Lucía F. lleva 1½ números. Los números van de medio o enteros: ½, 1, 2, 3…');
      expect(a.puestos.length, 2);
      expect(armado(<int>[4, 1]).personasConCantidadMala, isEmpty);
    });

    test('Excel y foto: 1.5 y 2.5 quedan marcados; ½, 1 y 2 pasan', () {
      FilaImportada fila(String celda) {
        final CantidadLeida c = leerCantidad(celda);
        return FilaImportada(
            nombre: 'Luis R.', numeros: c.enteros, medio: c.medio, fraccion: c.fraccion);
      }

      for (final String mala in <String>['1.5', '2,5', '1½', '0.25']) {
        expect(problemaDeFila(fila(mala), 1000, hayFechas: false), textoMediosOEnteros,
            reason: mala);
      }
      for (final String buena in <String>['½', '0.5', '1', '2', '5.00']) {
        expect(problemaDeFila(fila(buena), 1000, hayFechas: false), isNull, reason: buena);
      }
    });

    test('las sugerencias de cupo con medios no traen 1½', () {
      // Caben 3 números (6 mitades), hasta 3 por persona.
      final List<List<(int, int)>> formas = sugerenciasCupo(6, 6, 2);
      expect(formas, isNotEmpty);
      for (final List<(int, int)> f in formas) {
        for (final (int, int) g in f) {
          expect(cantidadValida(g.$2, 2), isTrue, reason: '$f');
        }
      }
    });

    test('«Dividir mi número» de 3 números: nadie queda con 1½', () {
      final DivisionDeNumero d = crear(contexto(mitades: 6), pasa: 2);
      expect(d.mitadesTuyas, 4);
      expect(cantidadValida(d.mitadesTuyas, 2) && cantidadValida(d.mitadesPasa, 2), isTrue);
    });
  });
}
