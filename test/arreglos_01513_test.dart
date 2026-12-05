import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/estado_cuenta.dart';
import 'package:misan/pantallas/nuevo.dart';
import 'package:misan/pantallas/solo_organiza.dart';
import 'package:misan/tema.dart';

/// 0.15.13: lo que faltaba comprobar en pantalla.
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
    estado.limpiarDivisiones();
    estado.reiniciarCanalesRecordatorio();
  });

  void pantalla(WidgetTester tester, [Size tam = const Size(390, 3000)]) {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
    pantalla(tester);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Una división ya aceptada por las dos partes y por quien organiza Contabilidad.
  DivisionDeNumero dividirEnContabilidad(Miembro de, int mitadesPasa) {
    final DivisionDeNumero d = estado.crearDivision(
      ContextoDivision(
        clave: 'contabilidad',
        sanId: 'contabilidad',
        sanNombre: 'San de Contabilidad',
        mitades: contabilidad.numerosDe(de) * 2,
        cuotaNumero: 1000,
        cobroNumero: 10000,
        empezo: false,
        organiza: Gente.yokasta,
        enlace: 'misan.do/u/CONTA2026',
        de: de,
        medios: false,
      ),
      nombre: 'Nena Rosario',
      celular: '809-555-0166',
      mitadesPasa: mitadesPasa,
    );
    estado.respondeLaOtra(d.id, acepta: true);
    expect(estado.respondeQuienOrganiza(d.id, acepta: true), isTrue);
    return d;
  }

  San turnos({int pct = 5, int proximo = 3}) => San(
        id: 'prueba',
        nombre: 'San de prueba',
        rol: Rol.administras,
        cuota: 1000,
        frecuencia: 'mensual',
        numeros: 4,
        ganancia: 0,
        gananciaPct: pct,
        entrega: 4000,
        fechaCuota: '15 dic',
        fechasFijas: <DateTime>[
          DateTime(2026, 12, 15),
          DateTime(2027, 1, 15),
          DateTime(2027, 2, 15),
          DateTime(2027, 3, 15),
        ],
        proximo: proximo,
        tuNumero: 3,
        administradora: 'Yokasta R.',
        gracia: 2,
        orden: OrdenSan.papelitos,
        ordenFecha: '1 dic',
        ordenPor: 'Yokasta R.',
        turnos: const <Turno>[
          Turno(1, Gente.ana, '15 dic'),
          Turno(2, Gente.ramon, '15 ene'),
          Turno(3, Gente.yokasta, '15 feb'),
          Turno(4, Gente.pedro, '15 mar'),
        ],
        cuotas: const <CuotaMiembro>[
          CuotaMiembro(Gente.ana, EstadoCuota.confirmado, 'x'),
          CuotaMiembro(Gente.ramon, EstadoCuota.confirmado, 'x'),
          CuotaMiembro(Gente.yokasta, EstadoCuota.propia, 'x'),
          CuotaMiembro(Gente.pedro, EstadoCuota.pendiente, 'x'),
        ],
      );

  final RegExp filaCobro = RegExp(r'^San de Contabilidad · RD\$([\d,]+) de (\d+) personas$');

  String textoCobro(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((Text x) => x.data ?? '')
      .firstWhere(filaCobro.hasMatch);

  group('E · una división aceptada llega a las pantallas', () {
    testWidgets('Pagos: sigue el cobro, con la misma suma y una persona más', (WidgetTester tester) async {
      // Franklin T. paga 5 números (RD$5,000) y pasa 2 a otra persona.
      await abrir(tester, '/pagos');
      final String antes = textoCobro(tester);
      final Match a = filaCobro.firstMatch(antes)!;
      await cerrar(tester);
      dividirEnContabilidad(Gente.franklin, 4);
      await abrir(tester, '/pagos');
      final String despues = textoCobro(tester);
      final Match d = filaCobro.firstMatch(despues)!;
      // Quien divide y quien entra son dos pagos, no uno: no se pierde ninguno.
      expect(int.parse(d.group(2)!), int.parse(a.group(2)!) + 1);
      final int suma = estado
          .transferenciasQueRecibe(contabilidad)
          .fold(0, (int s, Transferencia x) => s + x.monto);
      expect(d.group(1), miles(suma));
      await cerrar(tester);
    });

    testWidgets('Inicio: en la próxima fecha cobran también quien entró por la división',
        (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      expect(find.textContaining('cobran Ana Lucía F. y Junior M.'), findsOneWidget);
      expect(find.textContaining('Nena R.'), findsNothing);
      await cerrar(tester);
      // Junior M. lleva 6 números y pasa 2.
      final DivisionDeNumero d = dividirEnContabilidad(Gente.junior, 4);
      final Miembro nueva = estado.miembroDeDivision(d);
      await abrir(tester, '/inicio');
      expect(find.textContaining('cobran Ana Lucía F. y Junior M. y ${nueva.corto}'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('3 · Nuevo y estado de cuenta', () {
    testWidgets('Nuevo con gente dentro: «Ya hay gente dentro: no se puede cambiar.»',
        (WidgetTester tester) async {
      pantalla(tester);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: const PantallaNuevoSan(dentro: 3),
      ));
      await tester.pump();
      Future<void> hastaGanancia() async {
        final Finder nombre = find.widgetWithText(TextField, 'Nombre del san');
        await tester.enterText(nombre, 'San de prueba');
        await tester.enterText(find.widgetWithText(TextField, 'Cuota en RD\$'), '1000');
        await tester.pump();
        await tester.tap(find.text('Seguir'));
        await tester.pumpAndSettle();
      }

      await hastaGanancia();
      await tester.scrollUntilVisible(find.text('Quien organiza gana por organizar'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Ya hay gente dentro: no se puede cambiar.'), findsOneWidget);
      expect(find.text('Sin ganancia'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('Nuevo sin gente dentro deja cambiar la ganancia', (WidgetTester tester) async {
      pantalla(tester);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: const PantallaNuevoSan(),
      ));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'San de prueba');
      await tester.enterText(find.widgetWithText(TextField, 'Cuota en RD\$'), '1000');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Quien organiza gana por organizar'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Ya hay gente dentro: no se puede cambiar.'), findsNothing);
      expect(find.text('Sin ganancia'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('el estado de cuenta de quien cobra trae «Ganancia de quien organiza» con su monto',
        (WidgetTester tester) async {
      pantalla(tester, const Size(900, 1400));
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaEstadoCuenta(san: turnos(), miembro: Gente.ana),
      ));
      expect(find.text('Ganancia de quien organiza'), findsOneWidget);
      expect(find.text('RD\$200'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaEstadoCuenta(san: turnos(pct: 0), miembro: Gente.ana),
      ));
      expect(find.text('Ganancia de quien organiza'), findsNothing);
    });
  });

  group('7 · un id que no existe', () {
    test('sanPorId no cae a la oficina', () {
      expect(sanPorId('ya-no-existe'), isNull);
      expect(sanPorId('oficina')!.id, 'oficina');
      expect(sanPorId('cooperativa')!.id, 'cooperativa');
    });

    testWidgets('el estado de cuenta de un san que no existe dice «Ese san ya no existe.»',
        (WidgetTester tester) async {
      pantalla(tester);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: const PantallaEstadoCuenta(sanId: 'ya-no-existe'),
      ));
      expect(find.text('Ese san ya no existe.'), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
      expect(find.byType(PantallaSanNoExiste), findsOneWidget);
    });
  });

  group('5 · textos con ganancia', () {
    test('la invitación y «Confirmar pagos» no escriben a mano lo que depende de la ganancia', () {
      final String invitacion = File('lib/pantallas/invitacion.dart').readAsStringSync();
      expect(invitacion.contains('Ese día no pagas tu cuota: te llegan'), isFalse);
      final String validar = File('lib/pantallas/validar.dart').readAsStringSync();
      expect(validar.contains("menos tu cuota'),"), isFalse);
    });

    test('la línea del neto dice la ganancia cuando la hay', () {
      final SanNuevo conGanancia = SanNuevo(
        nombre: 'San de prueba',
        cuota: 2000,
        participantes: 10,
        calendario: const Calendario(Frecuencia.mensual, <int>[27]),
        primerPago: DateTime(2027, 1, 27),
        organiza: Gente.yokasta,
        gananciaPct: 5,
      );
      expect(conGanancia.lineaNeto(1),
          'Ese día no pagas tu cuota y se descuenta la ganancia: te llegan RD\$17,000.');
    });
  });
}

