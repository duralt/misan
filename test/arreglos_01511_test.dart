import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/excel.dart';
import 'package:misan/pantallas/dividir.dart';
import 'package:misan/pantallas/foto.dart';
import 'package:misan/sin_terminar.dart';
import 'package:misan/tema.dart';

/// 0.15.11: «Dividir mi número» de verdad: aceptar cambia el san, cada quien llega a su
/// pantalla, solo quien organiza acepta, y las cantidades no admiten 1½.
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
    rolesDePrueba = null;
    filasDeFotoDePrueba = null;
    estado.limpiarDivisiones();
    estado.reiniciarCanalesRecordatorio();
  });

  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> irA(WidgetTester tester, String ruta, Object? args) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed(ruta, arguments: args);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Una división de [de] en el san de la cooperativa (sin empezar, lo organiza Yokasta).
  DivisionDeNumero deLaCooperativa() {
    final DivisionDeNumero d = estado.sembrarDivisionPorOrganizar()!;
    expect(d.contexto.clave, 'cooperativa');
    return d;
  }

  group('1 · aceptar una división cambia el san', () {
    test('quien dividió baja a su parte, la persona nueva entra y cobra en la misma fecha', () {
      final San antes = sanDeDivision('cooperativa')!;
      final DivisionDeNumero d = deLaCooperativa();
      final Miembro de = d.contexto.de;
      final int unidades = d.mitadesPasa * antes.escala ~/ 2;
      expect(estado.respondeQuienOrganiza(d.id, acepta: true), isTrue);
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.aceptada);

      final San despues = sanDeDivision('cooperativa')!;
      final Miembro nueva = estado.miembroDeDivision(d);
      expect(despues.numerosDe(de), antes.numerosDe(de) - unidades);
      expect(despues.numerosDe(nueva), unidades);
      // La suma no cambia: lo que pagaban y cobraban entre los dos es igual a lo de antes.
      expect(despues.totalNumeros, antes.totalNumeros);
      expect(despues.cuotaDe(de) + despues.cuotaDe(nueva), antes.cuotaDe(de));
      expect(despues.cobroDe(de) + despues.cobroDe(nueva), antes.cobroDe(de));
      // Cobran en la misma fecha.
      int fechaDe(San s, Miembro m) =>
          s.cobros.indexWhere((List<Cobro> f) => f.any((Cobro c) => c.miembro == m));
      expect(fechaDe(despues, nueva), fechaDe(antes, de));
      expect(fechaDe(despues, de), fechaDe(antes, de));
      // Ninguna fecha cambia de total.
      int suma(List<Cobro> f) => f.fold(0, (int a, Cobro c) => a + c.numeros);
      expect(despues.cobros.map(suma).toList(), antes.cobros.map(suma).toList());
      // Y lo ven los dos en Miembros.
      expect(despues.participaciones.map((Participacion p) => p.miembro), contains(nueva));
    });

    test('sin divisiones aceptadas, el san es el mismo; rechazada o en espera, tampoco cambia', () {
      expect(identical(sanConDivisiones(contabilidad), contabilidad), isTrue);
      final DivisionDeNumero d = deLaCooperativa();
      final int total = sanDeDivision('cooperativa')!.participaciones.length;
      expect(sanDeDivision('cooperativa')!.participaciones.length, total);
      estado.respondeQuienOrganiza(d.id, acepta: false);
      expect(sanDeDivision('cooperativa')!.participaciones.length, total);
    });

    test('con el san ya andando, aceptar espera el pago y no cambia el san todavía', () {
      final DivisionDeNumero d = estado.crearDivision(
        contextoDeSan(contabilidad, de: Gente.ana)!,
        nombre: 'Nena Rosario',
        celular: '809-555-0166',
        mitadesPasa: 2,
      );
      estado.respondeLaOtra(d.id, acepta: true);
      expect(estado.respondeQuienOrganiza(d.id, acepta: true), isTrue);
      expect(estado.divisionPorId(d.id)!.abierta, isTrue);
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.esperaPago);
      expect(sanDeDivision('contabilidad')!.numerosDe(Gente.ana), contabilidad.numerosDe(Gente.ana));
    });
  });

  group('2 · cada quien llega a su pantalla', () {
    testWidgets('quien organiza ve «Aceptar una división» con los nombres de las dos personas',
        (WidgetTester tester) async {
      final DivisionDeNumero d = deLaCooperativa();
      await abrir(tester, '/inicio');
      await irA(tester, '/division', d.id);
      expect(find.text('Aceptar una división'), findsWidgets);
      expect(find.text(d.lineaDeQuienDivide), findsOneWidget);
      expect(find.text(d.lineaDeLaOtra), findsOneWidget);
      expect(find.textContaining('Tú:'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('Perfil › Demostración deja una división esperando a quien organiza',
        (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      expect(estado.divisionesPorOrganizar, isEmpty);
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.scrollUntilVisible(
          find.text('Ver una división que espera a quien organiza'), 80,
          scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('Ver una división que espera a quien organiza'));
      await tester.pumpAndSettle();
      expect(estado.divisionesPorOrganizar, hasLength(1));
      expect(find.text('Aceptar una división'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('la invitación llega por Avisos y se abre desde ahí', (WidgetTester tester) async {
      expect(estado.bandeja.any((Aviso a) => a.id.startsWith('division-')), isFalse);
      final DivisionDeNumero d = estado.sembrarInvitacionParaTi();
      const String linea = 'Rafael R. te invita a llevar la mitad de su número en «San de la cuadra».';
      expect(d.lineaInvitacion, linea);
      expect(estado.bandeja.where((Aviso a) => a.texto == linea), hasLength(1));
      await abrir(tester, '/avisos');
      await tester.tap(find.text(linea));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaDivisionInvitada), findsOneWidget);
      expect(find.text(linea), findsOneWidget);
      await tester.tap(find.text('Aceptar'));
      await tester.pump();
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.aceptoOtra);
      // Ya respondida, sale de Avisos.
      expect(estado.bandeja.where((Aviso a) => a.texto == linea), isEmpty);
      await cerrar(tester);
    });
  });

  group('3 · quién puede aceptar', () {
    ContextoDivision contexto(Miembro de) => ContextoDivision(
          clave: 'cooperativa',
          sanId: 'cooperativa',
          sanNombre: cooperativa.nombre,
          mitades: 2,
          cuotaNumero: 1000,
          cobroNumero: 10000,
          empezo: false,
          organiza: Gente.yokasta,
          enlace: 'misan.do/u/COOP2026',
          de: de,
        );

    test('quien divide no puede aceptar la suya, y solo acepta quien organiza ese san', () {
      final DivisionDeNumero suya = estado.crearDivision(contexto(Gente.yokasta),
          nombre: 'Nena R.', celular: '809-555-0188', mitadesPasa: 1);
      estado.respondeLaOtra(suya.id, acepta: true);
      expect(estado.respondeQuienOrganiza(suya.id, acepta: true), isFalse);
      expect(estado.divisionPorId(suya.id)!.orgAcepto, isFalse);
      // La demostración sí simula a la otra persona que organiza.
      expect(estado.simulaQuienOrganiza(suya.id, acepta: true), isTrue);
      expect(estado.divisionPorId(suya.id)!.fase, EstadoDivision.aceptada);

      rolesDePrueba = <String, Rol>{'cooperativa': Rol.participas};
      final DivisionDeNumero ajena = estado.crearDivision(contexto(Gente.franklin),
          nombre: 'Nena R.', celular: '809-555-0188', mitadesPasa: 1);
      estado.respondeLaOtra(ajena.id, acepta: true);
      expect(estado.respondeQuienOrganiza(ajena.id, acepta: true), isFalse);
      expect(estado.divisionesPorOrganizar, isEmpty);
    });

    test('«Dividir mi número» no sale en un san que organizas, sí en otro', () {
      expect(contextoDeSan(contabilidad), isNull);
      expect(contextoDeSan(barrio), isNull);
      // Lo de otra persona que divide sí tiene contexto.
      expect(contextoDeSan(contabilidad, de: Gente.ana), isNotNull);
      rolesDePrueba = <String, Rol>{'contabilidad': Rol.participas};
      expect(contextoDeSan(contabilidad), isNotNull);
    });

    testWidgets('no se invita a quien ya está en el san: «… ya está en este san.»',
        (WidgetTester tester) async {
      rolesDePrueba = <String, Rol>{'contabilidad': Rol.participas};
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ContextoDivision c = contextoDeSan(contabilidad)!;
      final Miembro ya = contabilidad.participaciones
          .map((Participacion p) => p.miembro)
          .firstWhere((Miembro m) => m != Gente.yokasta && m.telefono.isNotEmpty);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext ctx) =>
                TextButton(onPressed: () => dividirMiNumero(ctx, c), child: const Text('abrir')),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Rosa M.');
      await tester.enterText(find.widgetWithText(TextField, 'Celular'), ya.telefono);
      await tester.pump();
      expect(find.text('${ya.corto} ya está en este san.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed,
          isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Celular'), '809-555-0199');
      await tester.pump();
      expect(find.textContaining('ya está en este san'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed,
          isNotNull);
      await cerrar(tester);
    });
  });

  group('4 · cantidades de medio o enteros', () {
    SanNuevo nuevo({int tope = 2, int apartados = 0}) => SanNuevo(
          nombre: 'San de la cuadra',
          cuota: 1000,
          participantes: 10,
          calendario: const Calendario(Frecuencia.mensual, <int>[15]),
          primerPago: DateTime(2027, 1, 15),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          medios: true,
          topeNumeros: tope,
          apartados: apartados,
          numerosPorFecha: 10,
        );

    test('el modelo rechaza 1½ en el tope y en lo apartado', () {
      expect(() => nuevo(tope: 3), throwsArgumentError);
      expect(() => nuevo(apartados: 3), throwsArgumentError);
      expect(nuevo(tope: 4, apartados: 1).topeNumeros, 4);
    });

    test('la cantidad de un borrador con 1½ baja al entero de abajo para corregirla', () {
      final Map<String, Object?> j = sanNuevoAJson(nuevo(tope: 4, apartados: 2));
      j['topeNumeros'] = 3;
      expect(() => sanNuevoDeJson(j), throwsArgumentError);
      expect(sanNuevoDeJson(jsonSanNuevoCorregido(j)).topeNumeros, 2);
    });
  });

  group('4 · la foto no sigue con una cantidad de 1½', () {
    Future<void> hastaLaLista(WidgetTester tester) async {
      estado.activarPlus('nuevo');
      await abrir(tester, '/foto');
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.scrollUntilVisible(find.text('Usar una lista de ejemplo'), 80,
          scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('Usar una lista de ejemplo'));
      await tester.pump();
      nav.pop();
      await tester.pumpAndSettle();
    }

    testWidgets('«Seguir» está apagado mientras haya un renglón marcado; con todo bien, abre Armar',
        (WidgetTester tester) async {
      filasDeFotoDePrueba = <FilaImportada>[
        const FilaImportada(nombre: 'Luis Rosario', numeros: 1, fraccion: true),
        const FilaImportada(nombre: 'Marta Cruz', numeros: 2, fechaTexto: '17/12/2026'),
      ];
      await hastaLaLista(tester);
      expect(find.text(textoMediosOEnteros), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed,
          isNull);
      await cerrar(tester);

      filasDeFotoDePrueba = <FilaImportada>[
        const FilaImportada(nombre: 'Luis Rosario', numeros: 1, fechaTexto: '17/12/2026'),
        const FilaImportada(nombre: 'Marta Cruz', numeros: 2, fechaTexto: '17/12/2026'),
      ];
      await hastaLaLista(tester);
      expect(find.text(textoMediosOEnteros), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed,
          isNotNull);
      await cerrar(tester);
    });
  });

  group('5 · detalles', () {
    testWidgets('Cuenta de cobro: la cédula no se juzga mientras se escribe, solo al guardar',
        (WidgetTester tester) async {
      await abrir(tester, '/cuenta');
      await tester.enterText(find.widgetWithText(TextFormField, 'Número de cuenta'), '123456789');
      await tester.enterText(find.widgetWithText(TextFormField, 'Titular'), 'Ana Lucía Fermín');
      // 11 dígitos que no pasan la validación.
      await tester.enterText(find.widgetWithText(TextFormField, 'Cédula'), '00100000000');
      await tester.pump();
      expect(find.text('No pudimos validar esa cédula. Verifícala.'), findsNothing);
      await tester.enterText(find.widgetWithText(TextFormField, 'Titular'), 'Ana Lucía F.');
      await tester.pump();
      expect(find.text('No pudimos validar esa cédula. Verifícala.'), findsNothing);
      await tester.ensureVisible(find.text('Guardar cuenta'));
      await tester.tap(find.text('Guardar cuenta'));
      await tester.pump();
      expect(find.text('No pudimos validar esa cédula. Verifícala.'), findsOneWidget);
      // Al volver a escribir, el aviso se quita; y escribir en otro campo no lo trae de vuelta.
      await tester.enterText(find.widgetWithText(TextFormField, 'Cédula'), '0010000000');
      await tester.pump();
      expect(find.text('No pudimos validar esa cédula. Verifícala.'), findsNothing);
      await tester.enterText(find.widgetWithText(TextFormField, 'Titular'), 'Ana Lucía Fe.');
      await tester.pump();
      expect(find.text('No pudimos validar esa cédula. Verifícala.'), findsNothing);
      await cerrar(tester);
    });

    test('lo que le llega a cada quien en una división descuenta la ganancia como el desglose', () {
      const ContextoDivision c = ContextoDivision(
        clave: 'x',
        sanNombre: 'San de la cuadra',
        mitades: 2,
        cuotaNumero: 2000,
        cobroNumero: 20000,
        empezo: false,
        organiza: Gente.yokasta,
        enlace: 'misan.do/u/X',
        de: Gente.franklin,
        gananciaPct: 5,
      );
      final DivisionDeNumero d = estado.crearDivision(c,
          nombre: 'Nena R.', celular: '809-555-0188', mitadesPasa: 1);
      // Medio número: cobra 10,000, paga 1,000 y la ganancia de 5 % son 500.
      expect(d.netoDe(1), 8500);
      expect(d.netoDe(1) * 2, d.netoDe(2));
    });
  });
}
