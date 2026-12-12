import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/validar.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/desglose.dart';

/// 0.15.0: las cuentas claras al cobrar: lo que cobras, menos tu cuota, es lo que te llega.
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

  /// Un san «por números» de 10 números (20 medios con escala 2) y 10 fechas, con los cobros
  /// puestos a mano.
  San porNumeros(
    List<Participacion> gente,
    List<List<Cobro>> cobros, {
    int escala = 1,
    int ganancia = 0,
  }) =>
      San(
        id: 'prueba',
        nombre: 'San de prueba',
        rol: Rol.administras,
        cuota: 1000,
        frecuencia: 'mensual',
        numeros: gente.fold(0, (int a, Participacion p) => a + p.numeros),
        ganancia: ganancia,
        entrega: 0,
        fechaCuota: '27 dic',
        proximo: 0,
        tuNumero: 0,
        administradora: 'Yokasta R.',
        turnos: const <Turno>[],
        cuotas: const <CuotaMiembro>[],
        gracia: 2,
        orden: OrdenSan.sorteo,
        ordenFecha: '2 nov',
        ordenPor: 'Yokasta R.',
        clave: 'PRUEBA-1',
        modalidad: ModalidadSan.porNumeros,
        valorNumero: 1000,
        topeNumeros: 20,
        numerosPorFecha: escala == 2 ? 2 : 1,
        participaciones: gente,
        escala: escala,
        fechasFijas: <DateTime>[for (int i = 0; i < 10; i++) DateTime(2026, 12, 1 + i)],
        cobrosFijos: cobros,
      );

  List<List<Cobro>> diez(Map<int, List<Cobro>> poner) => <List<Cobro>>[
        for (int i = 0; i < 10; i++) poner[i] ?? <Cobro>[],
      ];

  group('desgloseDeCobro', () {
    test('san igual: lo que cobras menos tu cuota', () {
      final DesgloseCobro d = desgloseDeCobro(oficina, Gente.yokasta, 5)!;
      expect(d.turno, 20000);
      expect(d.cuotaPropia, 2000);
      expect(d.ganancia, 0);
      expect(d.neto, 18000);
      expect(d.etiquetaTurno, 'Tu cobro');
      expect(d.notaVia, isNull);
      expect(desgloseDeCobro(oficina, Gente.yokasta, 4), isNull);
      expect(desgloseTuyo(oficina)!.neto, 18000);
      expect(desgloseTuyo(familiar)!.neto, 3500);
      expect(desgloseTuyo(contabilidad), isNull);
    });

    test('por números: 5 números, 50,000 menos 5,000 son 45,000', () {
      final List<Participacion> gente = <Participacion>[
        const Participacion(Gente.massiel, 5),
        const Participacion(Gente.ana, 1),
        const Participacion(Gente.ramon, 1),
        const Participacion(Gente.pedro, 1),
        const Participacion(Gente.wanda, 1),
        const Participacion(Gente.junior, 1),
      ];
      final San san = porNumeros(gente, diez(<int, List<Cobro>>{
        0: <Cobro>[const Cobro(Gente.massiel, 5)],
        1: <Cobro>[const Cobro(Gente.ana, 1)],
      }));
      final DesgloseCobro d = desgloseDeCobro(san, Gente.massiel, 0)!;
      expect(d.turno, 50000);
      expect(d.cuotaPropia, 5000);
      expect(d.neto, 45000);
      expect(d.etiquetaTurno, 'Tu cobro');
      expect(desgloseDeCobro(san, Gente.massiel, 1), isNull);
      expect(desgloseDeCobro(san, Gente.ana, 1)!.neto, 10000 - 1000);
    });

    test('cobro parcial: 3 de tus 5 números y la cuota de los 5', () {
      final List<Participacion> gente = <Participacion>[
        const Participacion(Gente.massiel, 5),
        const Participacion(Gente.ana, 5),
      ];
      final San san = porNumeros(gente, diez(<int, List<Cobro>>{
        0: <Cobro>[const Cobro(Gente.massiel, 3)],
        1: <Cobro>[const Cobro(Gente.massiel, 2)],
      }));
      final DesgloseCobro d = desgloseDeCobro(san, Gente.massiel, 0)!;
      expect(d.etiquetaTurno, 'Tu cobro (3 de tus 5 números)');
      expect(d.turno, 30000);
      expect(d.cuotaPropia, 5000);
      expect(d.neto, 25000);
      final DesgloseCobro d2 = desgloseDeCobro(san, Gente.massiel, 1)!;
      expect(d2.etiquetaTurno, 'Tu cobro (2 de tus 5 números)');
      expect(d2.neto, 20000 - 5000);
    });

    test('medio número: 5,000 menos 500 son 4,500, exacto', () {
      final List<Participacion> gente = <Participacion>[
        const Participacion(Gente.ana, 1),
        const Participacion(Gente.ramon, 19),
      ];
      final San san = porNumeros(
        gente,
        diez(<int, List<Cobro>>{
          0: <Cobro>[const Cobro(Gente.ana, 1)],
        }),
        escala: 2,
      );
      final DesgloseCobro d = desgloseDeCobro(san, Gente.ana, 0)!;
      expect(d.turno, 5000);
      expect(d.cuotaPropia, 500);
      expect(d.neto, 4500);
      expect(d.etiquetaTurno, 'Tu cobro');
    });

    test('medio número con cobro parcial: 1½ de tus 2½', () {
      final List<Participacion> gente = <Participacion>[
        const Participacion(Gente.ana, 5),
        const Participacion(Gente.ramon, 15),
      ];
      final San san = porNumeros(
        gente,
        diez(<int, List<Cobro>>{
          0: <Cobro>[const Cobro(Gente.ana, 3)],
          1: <Cobro>[const Cobro(Gente.ana, 2)],
        }),
        escala: 2,
      );
      final DesgloseCobro d = desgloseDeCobro(san, Gente.ana, 0)!;
      expect(d.etiquetaTurno, 'Tu cobro (1½ de tus 2½ números)');
      expect(d.turno, 15000);
      expect(d.cuotaPropia, 2500);
      expect(d.neto, 12500);
      expect(desgloseDeCobro(san, Gente.ana, 1)!.neto, 10000 - 2500);
    });

    test('con ganancia: se resta a quien cobra, no a quien organiza', () {
      final San san = San(
        id: 'g',
        nombre: 'San con ganancia',
        rol: Rol.administras,
        cuota: 2000,
        frecuencia: 'quincenal',
        numeros: 2,
        ganancia: 0,
        gananciaPct: 25,
        entrega: 4000,
        fechaCuota: '15 dic',
        proximo: 1,
        tuNumero: 2,
        administradora: 'Yokasta R.',
        gracia: 0,
        orden: OrdenSan.sorteo,
        ordenFecha: '2 sep',
        ordenPor: 'Yokasta R.',
        turnos: const <Turno>[
          Turno(1, Gente.ana, '30 nov'),
          Turno(2, Gente.yokasta, '15 dic'),
        ],
        cuotas: const <CuotaMiembro>[],
      );
      final DesgloseCobro ana = desgloseDeCobro(san, Gente.ana, 0)!;
      expect(ana.ganancia, 1000);
      expect(ana.neto, 4000 - 2000 - 1000);
      final DesgloseCobro yo = desgloseDeCobro(san, Gente.yokasta, 1)!;
      expect(yo.ganancia, 0);
      expect(yo.neto, 2000);
    });

    test('cobrando por quien organiza: «Te lo pasa …»', () {
      final List<Participacion> gente = <Participacion>[
        const Participacion(Gente.ana, 5, recibeVia: PagoVia.organizadora),
        const Participacion(Gente.yokasta, 5),
      ];
      final San san = porNumeros(gente, diez(<int, List<Cobro>>{
        0: <Cobro>[const Cobro(Gente.ana, 5)],
        1: <Cobro>[const Cobro(Gente.yokasta, 5)],
      }));
      expect(desgloseDeCobro(san, Gente.ana, 0)!.notaVia, 'Te lo pasa Yokasta R.');
      expect(desgloseDeCobro(san, Gente.yokasta, 1)!.notaVia, isNull);
    });

    test('la frase del lector de pantalla', () {
      expect(desgloseDeCobro(oficina, Gente.yokasta, 5)!.paraLector,
          'Te llegan 18,000 pesos. Los demás te pagan 18,000. Tu propia cuota no te la pagas a ti.');
    });

    test('la invitación dice lo que te llega con el mismo cálculo', () {
      expect(contabilidad.cobros.expand((List<Cobro> l) => l).isNotEmpty, isTrue);
      // El plan de pagos ya usa el neto: lo que cobra cada quien menos su cuota.
      for (int f = 0; f < contabilidad.cobros.length; f++) {
        for (final Cobro c in contabilidad.cobros[f]) {
          final DesgloseCobro d = desgloseDeCobro(contabilidad, c.miembro, f)!;
          expect(d.turno - d.cuotaPropia - d.ganancia, d.neto);
          expect(d.turno, contabilidad.cobroDeUnidades(c.numeros));
          expect(d.cuotaPropia, contabilidad.cuotaDe(c.miembro));
        }
      }
    });
  });

  void pantalla(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  testWidgets('la tarjeta: tres filas, la resta y «Te llegan»', (WidgetTester tester) async {
    pantalla(tester);
    await tester.pumpWidget(MaterialApp(
      theme: construirTema(paletaMarca, Brightness.light),
      home: Scaffold(
          body: DesgloseCobroTarjeta(desgloseDeCobro(oficina, Gente.yokasta, 5)!)),
    ));
    expect(find.text('Tu cobro'), findsOneWidget);
    expect(find.text('RD\$20,000'), findsNothing);
    expect(find.text('Te llegan'), findsOneWidget);
    expect(find.text('RD\$18,000'), findsOneWidget);
    expect(find.text(montoPegado('Los demás te pagan RD\$18,000')), findsOneWidget);
    expect(find.text('Tu propia cuota no te la pagas a ti.'), findsOneWidget);
    expect(find.textContaining('− tu cuota'), findsNothing);
    expect(find.textContaining('Menos tu cuota'), findsNothing);
    expect(find.textContaining('ganancia'), findsNothing);
    expect(find.bySemanticsLabel(
            'Te llegan 18,000 pesos. Los demás te pagan 18,000. Tu propia cuota no te la pagas a ti.'),
        findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Inicio: «Te llegan RD\$18,000» en una fila corta; la cuenta está en el san', (WidgetTester tester) async {
    pantalla(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Te llegan RD\$18,000'), findsOneWidget);
    expect(find.textContaining('San de la oficina · martes 15 dic'), findsOneWidget);
    expect(find.textContaining('menos tu cuota'), findsNothing);
    expect(find.textContaining('Recibes RD\$20,000'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('el san: «Cada turno recibe» sigue y debajo está la cuenta de quien cobra',
      (WidgetTester tester) async {
    pantalla(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Cada turno recibe'), findsOneWidget);
    expect(find.text('De ahí, quien cobra no paga su propia cuota: le llegan RD\$18,000.'),
        findsOneWidget);
    expect(find.text('Tu propia cuota no te la pagas a ti.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Confirmar pagos: el total es lo que te llega y toca para ver las cuentas',
      (WidgetTester tester) async {
    pantalla(tester);
    await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: const PantallaValidar(san: oficina)));
    await tester.pump();
    expect(find.text('Te deben llegar RD\$18,000 en 9 pagos.'), findsOneWidget);
    await tester.tap(find.textContaining('Ver las cuentas'));
    await tester.pumpAndSettle();
    expect(find.text('Las cuentas de tu turno'), findsOneWidget);
    expect(find.text('Tu propia cuota no te la pagas a ti.'), findsOneWidget);
    expect(find.text('RD\$18,000'), findsOneWidget);
    await cerrar(tester);
  });

  test('la invitación: «Ese día no pagas tu cuota»', () {
    final SanNuevo san = SanNuevo(
      nombre: 'San de prueba',
      cuota: 2000,
      participantes: 10,
      calendario: const Calendario(Frecuencia.quincenal, <int>[15, 30]),
      primerPago: DateTime(2026, 12, 15),
      organiza: Gente.yokasta,
      orden: OrdenSan.sorteo,
    );
    expect(san.netoDeU(1), 18000);
    expect(san.lineaNeto(1), 'Ese día no pagas tu cuota: te llegan RD\$18,000.');
  });
}
