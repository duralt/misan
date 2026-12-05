import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';

/// 0.15.1: cada quien ve lo suyo. El rol va por san: en el San familiar solo participas y en el
/// de la oficina organizas.
void main() {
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

  tearDown(() {
    sanesDePrueba = null;
    estado.limpiarRevisiones();
  });

  void pantalla(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
    pantalla(tester);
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

  Future<void> menu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
  }

  const String sinPermiso = 'Esto lo hace quien organiza este san.';

  group('quién organiza', () {
    test('en cada san es la persona real', () {
      expect(familiar.organizadora, Gente.altagracia);
      expect(familiar.organizadora.corto, familiar.administradora);
      expect(oficina.organizadora, Gente.yokasta);
      expect(puedeOrganizar(familiar), isFalse);
      expect(puedeOrganizar(oficina), isTrue);
      expect(sanesQueAdministras, <San>[oficina, contabilidad, barrio]);
    });

    test('«Te lo pasa …» nombra a quien organiza el san, no a Yokasta', () {
      expect(desgloseDeCobro(familiar, Gente.yokasta, 7)!.organiza, 'Altagracia R.');
      expect(desgloseDeCobro(oficina, Gente.yokasta, 5)!.organiza, 'Yokasta R.');
    });

    testWidgets('el San familiar dice quién lo organiza', (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      expect(find.text('Lo administra Altagracia R.'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('San familiar (solo participas)', () {
    testWidgets('no salen «Recordar», «Cambiar turnos» ni la hoja de recordar',
        (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      expect(find.textContaining('Recordar'), findsNothing);
      expect(find.text('Cambiar turnos'), findsNothing);
      expect(find.text('Pedir cambio'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el menú solo trae el estado de cuenta', (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      await menu(tester);
      expect(find.text('Estado de cuenta (PDF)'), findsOneWidget);
      expect(find.text('Guardar como plantilla'), findsNothing);
      expect(find.text('Exportar a Excel'), findsNothing);
      expect(find.text('Preparar el próximo san'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('sí salen su turno con el desglose, pagar y el reglamento',
        (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      expect(find.text('Menos tu cuota de esa fecha'), findsOneWidget);
      expect(find.text('Te llegan'), findsOneWidget);
      expect(find.text('Ya pagué mi cuota'), findsOneWidget);
      expect(find.byTooltip('Cómo funciona este san'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Miembros: sin «Invitar», sin cuentas de otros y sin acciones',
        (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      expect(find.text('Invitar'), findsNothing);
      expect(find.textContaining('cobra en '), findsNothing);
      expect(find.text('Turno 3 · cobra el 5 dic'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('tocar a otra persona abre solo su nombre, su turno y su fecha',
        (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      await tester.tap(find.text(Gente.carolina.nombre));
      await tester.pumpAndSettle();
      expect(find.text(Gente.carolina.nombre), findsOneWidget);
      expect(find.text('Turno 3 · cobra el 5 dic'), findsOneWidget);
      expect(find.text('Cuotas'), findsNothing);
      expect(find.text('Ver comprobante'), findsNothing);
      expect(find.textContaining('Cobra en'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('tocar tu propio renglón abre lo tuyo, con tu historial',
        (WidgetTester tester) async {
      await abrir(tester, '/san/familiar');
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      await tester.tap(find.text('Turno 8 · cobra el 9 ene'));
      await tester.pumpAndSettle();
      expect(find.text('Cuotas'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('las rutas de quien organiza dicen «$sinPermiso»', (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      await irA(tester, '/proximo', familiar);
      expect(find.text(sinPermiso), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      await irA(tester, '/armar', familiar);
      expect(find.text(sinPermiso), findsOneWidget);
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      await irA(tester, '/recordatorios/familiar', null);
      expect(find.text(sinPermiso), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('/recordatorios/familiar por enlace directo tampoco abre',
        (WidgetTester tester) async {
      await abrir(tester, '/recordatorios/familiar');
      expect(find.text(sinPermiso), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('/validar: nunca la lista de cuotas de todos', (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      await irA(tester, '/validar', familiar);
      expect(find.textContaining('Solo '), findsOneWidget);
      expect(find.textContaining('puede confirmar estos pagos'), findsOneWidget);
      expect(find.text('Wanda E.'), findsNothing);
      expect(find.text('Marcar todos como llegados'), findsNothing);
      expect(estado.pagosParaRevisar(familiar), isEmpty);
      await cerrar(tester);
    });

    test('no puede confirmar pagos que no le llegan a él', () {
      expect(estado.puedeConfirmar(familiar), isFalse);
      expect(estado.puedeConfirmar(oficina), isTrue);
    });
  });

  group('San de la oficina (organizas)', () {
    testWidgets('salen «Recordar a los N», «Cambiar turnos» y el menú completo',
        (WidgetTester tester) async {
      await abrir(tester, '/san/oficina');
      expect(find.textContaining('Recordar a'), findsOneWidget);
      expect(find.text('Cambiar turnos'), findsOneWidget);
      await menu(tester);
      expect(find.text('Estado de cuenta (PDF)'), findsOneWidget);
      expect(find.text('Guardar como plantilla'), findsOneWidget);
      expect(find.text('Exportar a Excel'), findsOneWidget);
      expect(find.text('Preparar el próximo san'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Miembros: la cuenta y el historial de cada quien', (WidgetTester tester) async {
      await abrir(tester, '/san/oficina');
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      expect(find.textContaining('cobra en '), findsWidgets);
      await tester.tap(find.text(Gente.wanda.nombre));
      await tester.pumpAndSettle();
      expect(find.text('Cuotas'), findsWidgets);
      expect(find.textContaining('Cobra en'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('las rutas de organizar sí abren', (WidgetTester tester) async {
      await abrir(tester, '/recordatorios/oficina');
      expect(find.text(sinPermiso), findsNothing);
      await cerrar(tester);
    });
  });

  group('quien no organiza ningún san', () {
    testWidgets('Inicio sin «Para organizar»', (WidgetTester tester) async {
      sanesDePrueba = <San>[familiar];
      await abrir(tester, '/inicio');
      expect(find.textContaining('Para organizar'), findsNothing);
      expect(find.text('Aprobar un cambio de turno'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('Inicio con sus sanes sí tiene «Para organizar»', (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      expect(find.textContaining('Para organizar'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Perfil sin «A tu gente»', (WidgetTester tester) async {
      sanesDePrueba = <San>[familiar];
      await abrir(tester, '/perfil');
      await tester.scrollUntilVisible(find.text('A ti'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('A ti'), findsOneWidget);
      expect(find.text('A tu gente'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('Avisos sin «Cuando alguien se atrasa»', (WidgetTester tester) async {
      sanesDePrueba = <San>[familiar];
      await abrir(tester, '/como-te-avisamos');
      expect(find.text('Cuando alguien se atrasa'), findsNothing);
      expect(find.text('Cuando confirman tu pago'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Avisos de quien organiza, sin el paréntesis', (WidgetTester tester) async {
      await abrir(tester, '/como-te-avisamos');
      expect(find.text('Cuando alguien se atrasa'), findsOneWidget);
      expect(find.textContaining('si administras'), findsNothing);
      await cerrar(tester);
    });

    test('Sanes: cada san abre su propia pantalla', () {
      expect(rutaDeSan(oficina), '/san/oficina');
      expect(rutaDeSan(familiar), '/san/familiar');
      expect(rutaDeSan(contabilidad), '/san/contabilidad');
      expect(rutaDeSan(barrio), '/san/barrio');
    });
  });

  group('Armar: la hoja de una persona con el desglose', () {
    test('lo que le llega es lo que cobra menos su cuota de esa fecha, también con medios', () {
      final Armado a = armadoCooperativa();
      int con = 0;
      for (final PersonaArmada p in a.personas) {
        final List<Puesto> suyos = <Puesto>[
          for (final Puesto q in a.puestos)
            if (q.personaId == p.id && q.fecha != null) q,
        ];
        final String? linea = a.lineaLleganDe(p.id);
        if (suyos.isEmpty) {
          expect(linea, isNull);
          continue;
        }
        con++;
        final int cuota = a.numerosDe(p.id) * 1000 ~/ 2;
        if (suyos.length == 1) {
          final int cobra = suyos.first.numeros * 10000 ~/ 2;
          expect(linea, 'Le llegan ${rd(cobra - cuota)} (menos su cuota de esa fecha).');
        } else {
          expect(linea, startsWith('Le llegan el '));
          expect(linea, endsWith('(menos su cuota de cada fecha).'));
        }
      }
      expect(con, greaterThan(5));
    });

    testWidgets('en la hoja de una persona sale «Le llegan …»', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 7000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/armar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Yokasta R. 5 · Ana Lucía F. 3 · Ramón P. 2'));
      await tester.pump();
      await tester.tap(find.text('Ramón Peña'));
      await tester.pumpAndSettle();
      expect(find.text('Le llegan RD\$18,000 (menos su cuota de esa fecha).'), findsOneWidget);
      await cerrar(tester);
    });
  });
}
