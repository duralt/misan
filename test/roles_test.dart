import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/barrio.dart' show ArgumentosEntrega;
import 'package:misan/pantallas/estado_cuenta.dart' show ArgumentosEstado;
import 'package:misan/pantallas/miembro.dart' show ArgumentosMiembro;
import 'package:misan/pantallas/orden.dart' show ArgumentosOrden;
import 'package:misan/sin_terminar.dart';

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
    rolesDePrueba = null;
    estado.limpiarRevisiones();
  });

  void pantalla(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta, {double alto = 2400}) async {
    pantalla(tester);
    tester.view.physicalSize = Size(390, alto);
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
      expect(find.text('Tu propia cuota no te la pagas a ti.'), findsOneWidget);
      expect(find.text('Te llegan'), findsOneWidget);
      expect(find.text('Ya pagué mi cuota'), findsOneWidget);
      expect(find.byTooltip('¿Cómo funciona este san?'), findsOneWidget);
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
      final List<CuotaHistorial> suyas = estado.historialDe(familiar, Gente.yokasta);
      expect(suyas, isNotEmpty);
      expect(find.text('${suyas.where((CuotaHistorial q) => q.confirmada).length} de ${suyas.length}'),
          findsOneWidget);
      expect(find.text('cuotas confirmadas'), findsOneWidget);
      expect(find.textContaining('Cobra en'), findsOneWidget);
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
      final List<CuotaHistorial> deWanda = estado.historialDe(oficina, Gente.wanda);
      expect(deWanda, isNotEmpty);
      expect(find.text('${deWanda.where((CuotaHistorial q) => q.confirmada).length} de ${deWanda.length}'),
          findsOneWidget);
      expect(find.text('cuotas confirmadas'), findsOneWidget);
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
        final String? linea = a.lineaLleganDe(p.id, moneda: Moneda.dop);
        if (suyos.isEmpty) {
          expect(linea, isNull);
          continue;
        }
        con++;
        final int cuota = a.numerosDe(p.id) * 1000 ~/ 2;
        if (suyos.length == 1) {
          final int cobra = suyos.first.numeros * 10000 ~/ 2;
          expect(linea, 'Le llegan ${pesos(cobra - cuota)} (menos su cuota de esa fecha).');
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
      await tester.tap(find.text('Yokasta R. · 5 números, Ana Lucía F. · 3 números, Ramón P. · 2 números'));
      await tester.pump();
      await tester.tap(find.text('Ramón Peña'));
      await tester.pumpAndSettle();
      expect(find.text('Le llegan RD\$18,000 (menos su cuota de esa fecha).'), findsOneWidget);
      await cerrar(tester);
    });
  });

  /// Lo que solo hace quien organiza: ninguna de estas etiquetas puede salir para quien solo
  /// participa. «Recordar» e «Invitar» se buscan como texto que empieza así (no «Recordatorios»).
  const List<String> deOrganizar = <String>[
    'Invitar',
    'Recordar',
    'Rifar la entrega',
    'Aprobar',
    'Rechazar',
    'Cambiar turnos',
    'Preparar el próximo san',
    'Guardar como plantilla',
    'Cuadre del san',
    'Sacar del san',
    'Lo tomo yo',
    'La cubro yo',
    'Descargar este cuadre (Excel)',
    'Exportar a Excel',
    'Mandar a cada quien su parte',
    'Ver como si pagaran',
  ];

  /// Lo que sí hace quien solo participa (0.15.7): pedirle a otra persona que se quede con parte de
  /// su número. «Enviar invitación» está dentro de esa hoja.
  const List<String> deParticipar = <String>[
    'Dividir mi número',
    'Dividir mis números',
    'Enviar invitación',
    'Pedir salir del san',
    'Mi cuadre',
  ];

  void soloParticipa() {
    rolesDePrueba = <String, Rol>{for (final San s in sanesTodos) s.id: Rol.participas};
  }

  group('segunda pasada: todos los tipos de san y todas las rutas', () {
    test('la lista de rutas de la app es la misma que la tabla de main.dart', () {
      final String fuente = File('lib/main.dart').readAsStringSync();
      final String tabla = fuente.substring(
          fuente.indexOf('switch (ruta) {'), fuente.indexOf('default:', fuente.indexOf('switch (ruta) {')));
      final Set<String> deLaTabla = <String>{
        for (final RegExpMatch m in RegExp(r"case '(/[^']*)':").allMatches(tabla)) m.group(1)!,
      };
      expect(MisanApp.rutasConNombre.toSet(), deLaTabla);
      expect(deLaTabla.length, greaterThan(50));
    });

    test('lo de participar existe en lib/ y nunca está entre las acciones de organizar', () {
      final StringBuffer fuente = StringBuffer();
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is File && f.path.endsWith('.dart')) fuente.write(f.readAsStringSync());
      }
      final String todo = fuente.toString();
      for (final String etiqueta in deParticipar) {
        expect(todo.contains(etiqueta), isTrue, reason: '«$etiqueta» no está en lib/');
        expect(deOrganizar.any((String o) => etiqueta.contains(o)), isFalse, reason: etiqueta);
      }
    });

    test('cada etiqueta prohibida existe de verdad en lib/ (si no, la prueba no vigila nada)', () {
      final StringBuffer fuente = StringBuffer();
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is File && f.path.endsWith('.dart')) fuente.write(f.readAsStringSync());
      }
      final String todo = fuente.toString();
      for (final String etiqueta in deOrganizar) {
        expect(todo.contains(etiqueta), isTrue, reason: '«$etiqueta» no está en lib/');
      }
    });

    testWidgets('rutas con argumentos y san sin terminar: nada de organizar para quien solo participa',
        (WidgetTester tester) async {
      soloParticipa();
      rolesDePrueba![cooperativa.id] = Rol.participas;
      rolesDePrueba!['nuevo-${sanCooperativa.codigo}'] = Rol.participas;
      final List<(String, Object?)> casos = <(String, Object?)>[
        ('/armar', cooperativa), // San: el que se está armando
        ('/armar', familiar),
        ('/proximo', cooperativa),
        ('/validar', contabilidad),
        ('/pagar', contabilidad),
        ('/pagar', ArgumentosEntrega(barrio, Transferencia(Gente.yokasta, Gente.junior, 1000), DateTime(2026, 12, 5))),
        ('/invitar', sanCooperativa), // SanNuevo
        ('/miembro', const ArgumentosMiembro(sanId: 'contabilidad', miembro: Gente.junior)),
        ('/estado', const ArgumentosEstado(sanId: 'oficina')),
        ('/salida', 'salida-1'),
        ('/orden', const ArgumentosOrden(titulo: 'Orden', nombres: <String>['Ana', 'Luis'])),
        ('/nuevo', 'cooperativa'), // texto: id de un san sin terminar
      ];
      for (final (String ruta, Object? args) in casos) {
        await abrir(tester, '/inicio');
        await irA(tester, ruta, args);
        for (final String etiqueta in deOrganizar) {
          expect(find.textContaining(etiqueta), findsNothing, reason: '$ruta ${args.runtimeType} · «$etiqueta»');
        }
        expect(tester.takeException(), isNull, reason: '$ruta ${args.runtimeType}');
        await cerrar(tester);
      }
    });

    testWidgets('/invitar decide con el rol del san, también el que se está creando',
        (WidgetTester tester) async {
      // Lo organiza ella en los datos, pero en esta prueba su rol ahí es solo participar.
      expect(sanCooperativa.organiza, Gente.yokasta);
      await abrir(tester, '/inicio');
      await irA(tester, '/invitar', sanCooperativa);
      expect(find.text(sinPermiso), findsNothing);
      await cerrar(tester);
      rolesDePrueba = <String, Rol>{'nuevo-${sanCooperativa.codigo}': Rol.participas};
      await abrir(tester, '/inicio');
      await irA(tester, '/invitar', sanCooperativa);
      expect(find.text(sinPermiso), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('en todas las rutas, quien solo participa no ve ninguna acción de organizar',
        (WidgetTester tester) async {
      soloParticipa();
      expect(sanesQueAdministras, isEmpty);
      // También con un san sin terminar guardado: sus filas no ofrecen nada de organizar.
      sinTerminar.guardar(SinTerminar(
        id: 'cooperativa',
        origen: OrigenSinTerminar.demo,
        nombre: 'San de la cooperativa',
        tocado: sinTerminar.hoy,
        armado: armadoCooperativa(),
      ));
      addTearDown(() => sinTerminar.borrar('cooperativa'));
      final List<String> rutas = <String>[
        ...MisanApp.rutasConNombre,
        '/recordatorios/oficina',
        '/recordatorios/contabilidad',
        '/recordatorios/barrio',
        '/u/R9T4-ALMC',
      ];
      for (final String ruta in rutas) {
        await abrir(tester, ruta);
        for (final String etiqueta in deOrganizar) {
          expect(find.textContaining(etiqueta), findsNothing, reason: '$ruta · «$etiqueta»');
        }
        await cerrar(tester);
      }
    });

    testWidgets('con el estado normal, en los sanes que organizas esas acciones sí salen',
        (WidgetTester tester) async {
      await abrir(tester, '/san/oficina');
      expect(find.textContaining('Recordar a'), findsOneWidget);
      expect(find.text('Cambiar turnos'), findsOneWidget);
      await cerrar(tester);

      await abrir(tester, '/san/barrio');
      expect(find.textContaining('Rifar la entrega del'), findsOneWidget);
      expect(find.text('La rifamos con papelito'), findsOneWidget);
      await cerrar(tester);

      await abrir(tester, '/san/contabilidad/mes', alto: 9000);
      expect(find.textContaining('Ver como si pagaran'), findsOneWidget);
      expect(find.textContaining('Mandar a cada quien su parte'), findsOneWidget);
      await cerrar(tester);

      await abrir(tester, '/inicio');
      expect(find.text('Aprobar un cambio de turno'), findsOneWidget);
      await cerrar(tester);

      await abrir(tester, '/cambio');
      expect(find.text('Aprobar cambio'), findsOneWidget);
      expect(find.text('Rechazar'), findsOneWidget);
      await cerrar(tester);

      await abrir(tester, '/invitar');
      expect(find.textContaining('Invitar'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('San que se rifa, solo participas: ni rifar, ni papelito, ni confirmar de todos',
        (WidgetTester tester) async {
      soloParticipa();
      await abrir(tester, '/san/barrio');
      expect(find.textContaining('Rifar'), findsNothing);
      expect(find.text('La rifamos con papelito'), findsNothing);
      expect(find.text('Confirmar pagos'), findsNothing);
      expect(find.textContaining('Se rifa entre quienes faltan por cobrar'), findsOneWidget);
      expect(find.byTooltip('¿Cómo funciona?'), findsOneWidget);
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      expect(find.textContaining('cobra en '), findsNothing);
      expect(find.textContaining('Falta por cobrar · cobra'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('San por números, solo participas: lo tuyo sí; el plan de todos y sus cuentas no',
        (WidgetTester tester) async {
      soloParticipa();
      await abrir(tester, '/san/contabilidad/mes');
      expect(find.textContaining('¿Quién le paga a quién?'), findsOneWidget);
      expect(find.textContaining('Se recogen'), findsNothing);
      expect(find.textContaining('Para '), findsNothing);
      expect(find.text('Lo tuyo'), findsOneWidget);
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      expect(find.textContaining('Falta su pago'), findsNothing);
      expect(find.textContaining('Ya pagó'), findsNothing);
      expect(find.text('¿Cómo cobras en este san?'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('con el rol de organizar, el san por números sí trae el plan y sus cuentas',
        (WidgetTester tester) async {
      await abrir(tester, '/san/contabilidad/mes', alto: 9000);
      expect(find.textContaining('Se recogen'), findsOneWidget);
      await tester.tap(find.text('Miembros'));
      await tester.pump();
      expect(find.text('¿Cómo cobras en este san?'), findsOneWidget);
      expect(find.textContaining('Ya pagó'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('/cambio: quien solo participa ve que no tiene ningún pedido',
        (WidgetTester tester) async {
      soloParticipa();
      await abrir(tester, '/cambio');
      expect(find.text('No tienes ningún pedido de cambio de turno.'), findsOneWidget);
      expect(find.text('Aprobar cambio'), findsNothing);
      expect(find.text('Rechazar'), findsNothing);
      expect(estado.cambio, EstadoCambio.pendiente);
      await cerrar(tester);
    });

    testWidgets('/proximo, /invitar y /orden sin argumentos no asumen un san',
        (WidgetTester tester) async {
      soloParticipa();
      for (final String ruta in <String>['/proximo', '/invitar', '/orden']) {
        await abrir(tester, ruta);
        expect(find.text(sinPermiso), findsOneWidget, reason: ruta);
        await cerrar(tester);
      }
      rolesDePrueba = null;
      await abrir(tester, '/proximo');
      expect(find.text(sinPermiso), findsNothing);
      await cerrar(tester);
    });

    testWidgets('los resúmenes dicen el rol real: «participas» o «administras»',
        (WidgetTester tester) async {
      soloParticipa();
      await abrir(tester, '/sanes');
      expect(find.text('Se rifa · participas'), findsOneWidget);
      expect(find.text('Por números · participas'), findsOneWidget);
      expect(find.text('Se rifa · administras'), findsNothing);
      expect(find.text('Por números · administras'), findsNothing);
      expect(find.text('${sanesTodos.length} sanes · administras 0'), findsOneWidget);
      await cerrar(tester);
      rolesDePrueba = null;
      await abrir(tester, '/sanes');
      expect(find.text('Se rifa · administras'), findsOneWidget);
      expect(find.text('Por números · administras'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Inicio, Sanes y Pagos solo muestran los sanes que la persona tiene',
        (WidgetTester tester) async {
      sanesDePrueba = <San>[familiar];
      for (final String ruta in <String>['/inicio', '/sanes', '/pagos']) {
        await abrir(tester, ruta);
        expect(find.textContaining(barrio.nombre), findsNothing, reason: ruta);
        expect(find.textContaining(contabilidad.nombre), findsNothing, reason: ruta);
        expect(find.textContaining(oficina.nombre), findsNothing, reason: ruta);
        await cerrar(tester);
      }
    });

    testWidgets('«Te van a pagar» mira todos los sanes por números', (WidgetTester tester) async {
      await abrir(tester, '/pagos');
      expect(find.textContaining('Cobro del '), findsWidgets);
      await cerrar(tester);
    });
  });
}
