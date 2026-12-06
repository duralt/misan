import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader, TextInputAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/pantallas/reglas.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/desglose.dart';
import 'package:misan/widgets/grupo.dart';

/// 0.15.9: la ganancia de quien organiza (porcentaje de cada entrega) y las cuentas de una fecha.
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
    estado.limpiarArmados();
    estado.reiniciarCanalesRecordatorio();
  });

  Future<void> abrir(WidgetTester tester, String ruta, {double alto = 3000}) async {
    tester.view.physicalSize = Size(390, alto);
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

  /// Un san de turnos de 4 personas (entrega RD$4,000, cuota RD$1,000) que organiza Yokasta R.
  San turnos({int pct = 5, int proximo = 1}) => San(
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

  SanNuevo nuevo({int pct = 5, int cuota = 2000, int dentro = 1}) => SanNuevo(
        nombre: 'San de prueba',
        cuota: cuota,
        participantes: 10,
        calendario: calendarioDeFrecuencia('mensual'),
        primerPago: DateTime(2027, 1, 12),
        organiza: Gente.yokasta,
        gananciaPct: pct,
        dentro: dentro,
      );

  group('el modelo de la ganancia', () {
    test('0, 1, 5 y 10 %: se redondea hacia abajo en pesos enteros', () {
      expect(nuevo(pct: 0).gananciaDe(20000), 0);
      expect(nuevo(pct: 1).gananciaDe(20000), 200);
      expect(nuevo(pct: 5).gananciaDe(20000), 1000);
      expect(nuevo(pct: 10).gananciaDe(20000), 2000);
      expect(nuevo(pct: 5).gananciaDe(2331), 116); // 116.55 → 116
      expect(turnos(pct: 5).gananciaDe(3333), 166);
      expect(turnos(pct: 0).gananciaDe(3333), 0);
    });

    test('solo de 0 a 10 %', () {
      expect(() => nuevo(pct: 11), throwsArgumentError);
      expect(() => nuevo(pct: -1), throwsArgumentError);
    });

    test('solo se cambia mientras no haya nadie dentro', () {
      expect(nuevo(dentro: 1).puedeCambiarGanancia, isTrue);
      expect(nuevo(dentro: 3).puedeCambiarGanancia, isFalse);
    });

    test('las líneas de la invitación, con y sin ganancia', () {
      final SanNuevo con = nuevo();
      expect(con.lineaCuentaGanancia,
          'De cada entrega de RD\$20,000 se descuentan RD\$1,000. En todo el san, tu comisión es RD\$9,000.');
      expect(con.lineaGananciaDe(1),
          'Quien organiza cobra una comisión de 5 % de cada entrega: RD\$1,000 de la tuya.');
      expect(con.lineaNeto(1),
          'Ese día no pagas tu cuota y se descuenta la comisión: te llegan RD\$17,000.');
      final SanNuevo sin = nuevo(pct: 0);
      expect(sin.lineaGananciaDe(1), isNull);
      expect(sin.lineaNeto(1), 'Ese día no pagas tu cuota: te llegan RD\$18,000.');
    });

    test('la cabecera dice «ganancia 5 %» y la demostración solo tiene ganancia en el almacén', () {
      expect(turnos().resumen, contains('comisión 5 %'));
      expect(turnos(pct: 0).resumen, contains('sin comisión'));
      expect(sanAlmacen.gananciaPct, 5);
      for (final San s in <San>[oficina, familiar, contabilidad, barrio]) {
        expect(s.gananciaPct, 0, reason: s.id);
      }
    });

    test('a quien organiza no se le descuenta en su propio turno', () {
      final San s = turnos();
      expect(desgloseDeCobro(s, Gente.ana, 0)!.ganancia, 200);
      expect(desgloseDeCobro(s, Gente.ana, 0)!.neto, 2800);
      expect(desgloseDeCobro(s, Gente.yokasta, 2)!.ganancia, 0);
      expect(desgloseDeCobro(s, Gente.yokasta, 2)!.neto, 3000);
      expect(s.netoDeCobro(4000, Gente.ana), 2800);
      expect(s.netoDeCobro(4000, Gente.yokasta), 3000);
    });

    test('la sale: lo que pagan todos = lo que le llega a quien cobra + su cuota + la ganancia', () {
      final San s = turnos();
      final DesgloseCobro d = desgloseDeCobro(s, Gente.ana, 0)!;
      // Independiente de cómo se calcula el neto: lo que le llega más la ganancia es lo que
      // pagan las otras tres personas (3 cuotas de RD\$1,000).
      expect(d.neto + d.ganancia, 3 * 1000);
      expect(d.neto, 2800);
      expect(d.ganancia, 200);
    });

    test('la ganancia pasa al armado y a la división', () {
      final Armado a = Armado(
        fechas: <DateTime>[DateTime(2027, 1, 12), DateTime(2027, 2, 12)],
        personas: const <PersonaArmada>[
          PersonaArmada('p1', Gente.yokasta),
          PersonaArmada('p2', Gente.ana),
        ],
        puestos: const <Puesto>[Puesto('p1', 2, 0), Puesto('p2', 2, 1)],
        cupo: 4,
        porFecha: 2,
        tope: 2,
        cuota: 1000,
        gananciaPct: 5,
        organizaId: 'p1',
      );
      expect(a.lineaLleganDe('p1'), 'Le llegan RD\$2,000 (menos su cuota de esa fecha).');
      expect(a.lineaLleganDe('p2'), 'Le llegan RD\$1,800 (menos su cuota y la ganancia de esa fecha).');
      const ContextoDivision c = ContextoDivision(
        clave: 'x',
        sanNombre: 'San',
        mitades: 2,
        cuotaNumero: 2000,
        cobroNumero: 20000,
        empezo: false,
        organiza: Gente.altagracia,
        enlace: 'misan.do/u/X',
        gananciaPct: 5,
      );
      final DivisionDeNumero d = const DivisionDeNumero(
          id: 'd', contexto: c, nombre: 'Nena', celular: '809-555-0100', mitadesPasa: 1);
      // Medio número: cobra 10,000, paga 1,000 y se descuenta 500.
      expect(d.netoDe(1), 8500);
    });
  });

  group('una sola fuente para las cuentas de una fecha', () {
    test('cobra otra persona: se resta su fila (no la tuya) y la ganancia', () {
      final San s = turnos(proximo: 1); // cobra Ana
      final CuentaDeFecha c = cuentaDeFecha(s, s.cuotas);
      expect(c.pagos, 3);
      expect(c.total, 3000);
      expect(c.confirmado, 2000); // Ramón y tu cuota propia
      expect(c.faltan, 1000);
      expect(c.ganancia, 200);
      expect(c.neto, 2800);
      expect(c.confirmadoNeto, 1800);
      expect(c.neto, desgloseDeCobro(s, Gente.ana, 0)!.neto);
    });

    test('cobras tú: no se descuenta la ganancia y tu fila no cuenta', () {
      final San s = turnos(proximo: 3);
      final CuentaDeFecha c = cuentaDeFecha(s, s.cuotas);
      expect(c.pagos, 3);
      expect(c.total, 3000);
      expect(c.confirmado, 2000);
      expect(c.ganancia, 0);
      expect(c.neto, 3000);
      expect(c.neto, desgloseTuyo(s)!.neto);
    });

    test('en la oficina (sin ganancia) lo que llegó es lo de antes', () {
      final CuentaDeFecha c = cuentaDeFecha(oficina, estado.cuotasOficina);
      expect(estado.llegadoOficina, c.confirmado);
      expect(c.confirmado, (estado.confirmadosOficina - 1) * oficina.cuota);
      expect(c.neto, desgloseTuyo(oficina)!.neto);
      expect(c.confirmadoNeto, c.confirmado);
    });
  });

  group('dónde se ve', () {
    testWidgets('el desglose con ganancia trae cuatro renglones y cómo llega', (WidgetTester tester) async {
      final DesgloseCobro d = desgloseDeCobro(turnos(), Gente.ana, 0)!;
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(body: DesgloseCobroTarjeta(d)),
      ));
      expect(find.text('Tu cobro'), findsOneWidget);
      expect(find.text('Tu propia cuota no te la pagas a ti.'), findsOneWidget);
      expect(find.textContaining('son la comisión de quien organiza'), findsOneWidget);
      expect(find.text('Te llegan'), findsOneWidget);
      expect(find.text(rd(2800)), findsOneWidget);
      expect(find.text('Quien cobra le pasa la comisión a quien organiza.'), findsOneWidget);
      final DesgloseCobro sin = desgloseDeCobro(turnos(pct: 0), Gente.ana, 0)!;
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(body: DesgloseCobroTarjeta(sin)),
      ));
      expect(find.textContaining('son la comisión de quien organiza'), findsNothing);
      expect(find.text('Quien cobra le pasa la comisión a quien organiza.'), findsNothing);
    });

    testWidgets('el reglamento dice el porcentaje y cómo llega; sin ganancia, lo de siempre',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final int pct in <int>[5, 0]) {
        await tester.pumpWidget(MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => mostrarReglas(context, turnos(pct: pct)),
              child: const Text('Abrir'),
            ),
          ),
        ));
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Comisión de quien organiza: 5 % de cada entrega.'),
            pct == 0 ? findsNothing : findsOneWidget);
        expect(find.text('Quien cobra le pasa la comisión a quien organiza.'),
            pct == 0 ? findsNothing : findsOneWidget);
        expect(find.text('Sin comisión: nadie cobra comisión.'),
            pct == 0 ? findsOneWidget : findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Nuevo san: el interruptor muestra el porcentaje y la cuenta viva',
        (WidgetTester tester) async {
      await abrir(tester, '/nuevo');
      await tester.tap(find.text('Por números'));
      await tester.pump();
      await tester.tap(find.text('Cada quien al entrar'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      final Finder fila = find.widgetWithText(Fila, 'Quien organiza cobra una comisión');
      await tester.ensureVisible(fila);
      await tester.pump();
      expect(find.text('Sin comisión: nadie cobra por organizar.'), findsOneWidget);
      expect(find.text('Porcentaje de cada entrega'), findsNothing);
      await tester.tap(find.descendant(of: fila, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(find.text('Sin comisión: nadie cobra por organizar.'), findsNothing);
      expect(find.text('Porcentaje de cada entrega'), findsOneWidget);
      expect(find.textContaining('se descuentan'), findsOneWidget);
      expect(find.text('Todo el mundo lo ve antes de entrar.'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('arreglos menores', () {
    testWidgets('Enter no manda dos veces el correo', (WidgetTester tester) async {
      await abrir(tester, '/registro/correo');
      await tester.enterText(find.byType(TextField).first, 'prueba@ejemplo.com');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // Una sola pantalla nueva: con «atrás» se vuelve a la del correo, no a otra igual del código.
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      expect(nav.canPop(), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('Tu correo'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Fila a escala 1.3 y 1.5 en 320 px no se desborda', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final double escala in <double>[1.3, 1.5]) {
        await tester.pumpWidget(MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          builder: (BuildContext context, Widget? hijo) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
            child: hijo!,
          ),
          home: Scaffold(
            body: ListView(
              children: const <Widget>[
                Fila(
                  inicio: Icon(Icons.person_outline_rounded),
                  titulo: 'Altagracia Rodríguez con un nombre bien largo',
                  subtitulo: 'Un número y medio · cobra RD\$1,500,000 por fecha',
                  fin: Text('RD\$100,000'),
                  flecha: true,
                  marca: 'Tú',
                  pie: Text('Turno cambiado · avísale'),
                ),
              ],
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'escala $escala');
      }
    });

    testWidgets('Demostración solo lista la acción de la pantalla que quedó al frente',
        (WidgetTester tester) async {
      await abrir(tester, '/armar');
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      // Demostración justo encima de /armar: sale su acción.
      nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Alguien no cabe completo'), findsOneWidget);
      nav.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      // Otra pantalla encima de /armar y Demostración sobre ella: la de /armar ya no es la del frente.
      nav.pushNamed('/avisos');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Alguien no cabe completo'), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });
  });
}
