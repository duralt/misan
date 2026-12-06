import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/pantallas/invitacion.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/seleccion.dart';

/// 0.13.0 B: la invitación a un san abierto para elegir (cuántos números y en qué fecha).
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

  tearDown(estado.limpiarPedidosPropios);

  Widget envolver(SanNuevo san) => MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Scaffold(body: ListView(children: <Widget>[TarjetaInvitacion(san: san)])),
      );

  /// Las acciones de demostración se tocan desde Perfil › Demostración, encima de la pantalla.
  Future<void> demo(WidgetTester tester, String titulo) async {
    final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
    // Sin «pumpAndSettle»: los avisos de la pantalla de abajo no deben vencer mientras se pasa.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.scrollUntilVisible(find.text(titulo), 80,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(titulo));
    await tester.pump();
    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> abrir(WidgetTester tester, SanNuevo san) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(envolver(san));
    await tester.pump();
  }

  SanNuevo conMedios({Map<int, int> caben = const <int, int>{0: 1, 2: 6}}) => SanNuevo(
        nombre: 'San de medios',
        cuota: 1000,
        participantes: 10,
        calendario: calendarioDeFrecuencia('mensual'),
        primerPago: DateTime(2027, 1, 12),
        organiza: Gente.yokasta,
        modalidad: ModalidadSan.porNumeros,
        topeNumeros: 10,
        numerosPorFecha: 20,
        numerosOcupados: 150,
        medios: true,
        eleccion: EleccionAbierta(hasta: DateTime(2026, 12, 11), caben: caben),
      );

  String larga(SanNuevo s, int i) => '${fechaCorta(s.fechas[i])} ${s.fechas[i].year}';

  bool habilitada(WidgetTester tester, String titulo) => tester
      .widget<OpcionSeleccion>(find.ancestor(
          of: find.text(titulo), matching: find.byType(OpcionSeleccion)))
      .habilitada;

  testWidgets('muestra los datos y el contador con su línea en vivo', (WidgetTester tester) async {
    final SanNuevo s = sanAlmacen;
    await abrir(tester, s);
    expect(find.text('RD\$1,000 por número en cada fecha · cada número cobra RD\$10,000'),
        findsOneWidget);
    expect(find.textContaining('10 fechas: del '), findsOneWidget);
    expect(find.text('Quedan ${sanAlmacen.quedan - sanAlmacen.eleccion!.apartadosPorPedidos} de 100 números'),
        findsOneWidget);
    expect(find.text('Puedes pedir hasta el ${fechaCorta(DateTime(2026, 12, 11))}'),
        findsOneWidget);
    expect(find.text('¿Cuántos números quieres?'), findsOneWidget);
    expect(find.text('Pagas RD\$2,000 en cada fecha y cobras RD\$20,000.'), findsOneWidget);
    await tester.tap(find.byTooltip('Más'));
    await tester.pump();
    expect(find.text('Pagas RD\$3,000 en cada fecha y cobras RD\$30,000.'), findsOneWidget);
    expect(find.text('Pedir mi puesto'), findsOneWidget);
    expect(find.text('Me da igual: que me lo rifen'), findsOneWidget);
    expect(find.textContaining('MiSan sortea las fechas que queden'), findsOneWidget);
  });

  testWidgets('la opción que no cabe sale apagada y se suelta al subir la cantidad',
      (WidgetTester tester) async {
    final SanNuevo s = sanAlmacen; // caben 3, 5 y 1
    await abrir(tester, s);
    final String unica = '${larga(s, 6)} · caben 1';
    expect(habilitada(tester, unica), isFalse);
    expect(find.text('solo cabe 1'), findsOneWidget);
    final String tres = '${larga(s, 1)} · caben 3';
    expect(habilitada(tester, tres), isTrue);
    await tester.tap(find.text(tres));
    await tester.pump();
    // Subir a 4 números: la fecha donde caben 3 ya no sirve y se vuelve al sorteo.
    await tester.tap(find.byTooltip('Más'));
    await tester.pump();
    await tester.tap(find.byTooltip('Más'));
    await tester.pump();
    expect(habilitada(tester, tres), isFalse);
    expect(find.text('solo cabe 3'), findsOneWidget);
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    expect(find.text('4 números · que te lo rifen'), findsOneWidget);
  });

  testWidgets('si sus números no caben juntos en ninguna fecha abierta lo dice y no parte nada',
      (WidgetTester tester) async {
    final SanNuevo s = SanNuevo(
      nombre: 'San chico',
      cuota: 1000,
      participantes: 10,
      calendario: calendarioDeFrecuencia('mensual'),
      primerPago: DateTime(2027, 1, 12),
      organiza: Gente.yokasta,
      modalidad: ModalidadSan.porNumeros,
      topeNumeros: 10,
      numerosPorFecha: 10,
      numerosOcupados: 80,
      eleccion: EleccionAbierta(hasta: DateTime(2026, 12, 11), caben: const <int, int>{0: 2, 1: 3}),
    );
    await abrir(tester, s);
    const String aviso =
        'no caben juntos en ninguna fecha abierta. Elige menos números o deja que te rifen.';
    // Con 2 números cabe en las dos fechas.
    expect(find.textContaining(aviso), findsNothing);
    await tester.tap(find.byTooltip('Más'));
    await tester.pump();
    expect(find.textContaining(aviso), findsNothing);
    await tester.tap(find.byTooltip('Más'));
    await tester.pump();
    expect(find.text('Tus 4 números $aviso'), findsOneWidget);
    // Las dos fechas quedan apagadas: elegir una no es posible, solo el sorteo.
    expect(habilitada(tester, '${larga(s, 1)} · caben 3'), isFalse);
  });

  testWidgets('con ganancia sale la fila de quien organiza y «te llegan» ya la resta; sin ganancia, no',
      (WidgetTester tester) async {
    expect(sanAlmacen.gananciaPct, 5);
    await abrir(tester, sanAlmacen);
    // 2 números por defecto: cobran RD$20,000, la ganancia es RD$1,000.
    expect(find.text('Quien organiza cobra una comisión de 5 % de cada entrega: RD\$1,000 de la tuya.'), findsOneWidget);
    expect(find.text('Ese día no pagas tu cuota y se descuenta la comisión: te llegan RD\$17,000.'),
        findsOneWidget);
    await abrir(tester, conMedios());
    expect(find.textContaining('Quien organiza cobra una comisión'), findsNothing);
    expect(find.textContaining('Ese día no pagas tu cuota: te llegan'), findsOneWidget);
  });

  testWidgets('sin fechas abiertas: solo el sorteo y su línea', (WidgetTester tester) async {
    await abrir(tester, conMedios(caben: const <int, int>{}));
    expect(find.text('Me da igual: que me lo rifen'), findsOneWidget);
    expect(find.text('En este san las fechas se reparten por sorteo.'), findsOneWidget);
    // La del sorteo y las dos de «¿Cómo quieres cobrar?».
    expect(find.byType(OpcionSeleccion), findsNWidgets(3));
  });

  testWidgets('pedir el puesto, cambiar, retirar con Deshacer', (WidgetTester tester) async {
    final SanNuevo s = sanAlmacen;
    await abrir(tester, s);
    await tester.tap(find.text('${larga(s, 1)} · caben 3'));
    await tester.pump();
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    expect(find.text('Pediste tu puesto'), findsOneWidget);
    expect(find.text('2 números · ${larga(s, 1)}'), findsOneWidget);
    expect(find.text('Falta que Altagracia R. te acepte. Tu puesto queda apartado mientras tanto.'),
        findsOneWidget);
    expect(estado.pedidosPendientes, <String>[s.codigo]);
    // Cambiar: vuelve al formulario con lo que había elegido.
    await tester.tap(find.text('Cambiar'));
    await tester.pump();
    expect(find.text('Pedir mi puesto'), findsOneWidget);
    await tester.tap(find.byTooltip('Más'));
    await tester.pump();
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    expect(find.text('3 números · ${larga(s, 1)}'), findsOneWidget);
    // Retirar y deshacer.
    await tester.tap(find.text('Retirar mi pedido'));
    await tester.pump();
    expect(estado.pedidoPropio(s.codigo), isNull);
    expect(find.text('Pedir mi puesto'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Deshacer'));
    await tester.pump();
    expect(find.text('Pediste tu puesto'), findsOneWidget);
    expect(estado.pedidosPendientes, <String>[s.codigo]);    // Que venza el aviso para que no quede un reloj pendiente.
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('«Me aceptaron» (demostración) y la fecha límite con sorteo', (WidgetTester tester) async {
    final SanNuevo s = sanAlmacen;
    await abrir(tester, s);
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    await demo(tester, 'Me aceptaron');
    await tester.pump();
    expect(find.text('Ya estás dentro de San del almacén.'), findsOneWidget);
    expect(find.text('Ir al inicio'), findsOneWidget);
    expect(estado.pedidosPendientes, isEmpty);
    await demo(tester, 'Llega la fecha límite');
    await tester.pump();
    expect(find.text('La elección cerró el ${fechaCorta(DateTime(2026, 12, 11))}.'),
        findsOneWidget);
    expect(find.text('Tu fecha salió por sorteo: ${larga(s, 0)}.'), findsOneWidget);
  });

  testWidgets('la fecha límite con fecha elegida no dice que salió por sorteo',
      (WidgetTester tester) async {
    final SanNuevo s = sanAlmacen;
    await abrir(tester, s);
    await tester.tap(find.text('${larga(s, 1)} · caben 3'));
    await tester.pump();
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    await demo(tester, 'Me aceptaron');
    await tester.pump();
    await demo(tester, 'Llega la fecha límite');
    await tester.pump();
    expect(find.textContaining('La elección cerró el'), findsOneWidget);
    expect(find.textContaining('salió por sorteo'), findsNothing);
    expect(find.text('2 números · ${larga(s, 1)}'), findsOneWidget);
  });

  testWidgets('con medio número: pasos de ½, fechas que no caben y textos', (WidgetTester tester) async {
    final SanNuevo s = conMedios();
    await abrir(tester, s);
    expect(find.text('Quedan 25 de 100 números'), findsOneWidget);
    // Arranca en 2 números (4 medios): pagas 2,000 y cobras 20,000.
    expect(find.text('Pagas RD\$2,000 en cada fecha y cobras RD\$20,000.'), findsOneWidget);
    final String media = '${larga(s, 0)} · caben ½';
    expect(habilitada(tester, media), isFalse);
    expect(find.text('solo cabe ½'), findsOneWidget);
    expect(habilitada(tester, '${larga(s, 2)} · caben 3'), isTrue);
    // Baja a medio número: la fecha de ½ ya cabe.
    for (int i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Quitar medio número'));
      await tester.pump();
    }
    expect(find.text('Pagas RD\$500 en cada fecha y cobras RD\$5,000.'), findsOneWidget);
    expect(habilitada(tester, media), isTrue);
    await tester.tap(find.text(media));
    await tester.pump();
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    expect(find.text('medio número · ${larga(s, 0)}'), findsOneWidget);
  });

  testWidgets('sigue el «¿Cómo quieres cobrar?» de la invitación del almacén', (WidgetTester tester) async {
    await abrir(tester, sanAlmacen);
    expect(find.text('¿Cómo quieres cobrar?'), findsOneWidget);
    expect(find.text('Directo a mi cuenta'), findsOneWidget);
    expect(find.text('A través de Altagracia R.'), findsOneWidget);
    await tester.tap(find.text('A través de Altagracia R.'));
    await tester.pump();
    expect(find.text('Pedir mi puesto'), findsOneWidget);
  });

  testWidgets('cerró la elección sin aceptarlo: «Tu pedido no llegó a aceptarse»',
      (WidgetTester tester) async {
    await abrir(tester, sanAlmacen);
    await tester.tap(find.text('Pedir mi puesto'));
    await tester.pump();
    expect(find.textContaining('Falta que Altagracia R. te acepte'), findsOneWidget);
    await demo(tester, 'Llega la fecha límite');
    await tester.pump();
    expect(find.text('La elección cerró el ${fechaCorta(DateTime(2026, 12, 11))}.'), findsOneWidget);
    expect(find.text('Tu pedido no llegó a aceptarse. Habla con Altagracia R.'), findsOneWidget);
    expect(find.textContaining('Falta que'), findsNothing);
    expect(find.text('Retirar mi pedido'), findsNothing);
    expect(estado.pedidosPendientes, isEmpty);
  });

  testWidgets('«Quedan N de M números» descuenta lo apartado', (WidgetTester tester) async {
    await abrir(
        tester,
        SanNuevo(
          nombre: 'San de medios',
          cuota: 1000,
          participantes: 10,
          calendario: calendarioDeFrecuencia('mensual'),
          primerPago: DateTime(2027, 1, 12),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          topeNumeros: 10,
          numerosPorFecha: 20,
          numerosOcupados: 150,
          medios: true,
          eleccion: EleccionAbierta(
              hasta: DateTime(2026, 12, 11),
              caben: const <int, int>{2: 6},
              porAceptar: <PedidoEleccion>[
                PedidoEleccion('p1', Gente.dario, 6, 2),
                PedidoEleccion('p2', Gente.kelvin, 4),
              ]),
        ));
    expect(find.text('Quedan 20 de 100 números'), findsOneWidget);
  });
}
