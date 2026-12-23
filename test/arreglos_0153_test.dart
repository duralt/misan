import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/reglas.dart';
import 'package:misan/pantallas/validar.dart';
import 'package:misan/sin_terminar.dart';
import 'package:misan/tema.dart';

/// 0.15.3: arreglos de la revisión de la 0.15.0 (confirmar pagos y cuentas claras).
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
    estado.limpiarRevisiones();
    sinTerminar.usarAlmacen(AlmacenEnMemoria());
  });

  List<PagoRevisable> ajenos(EstadoApp e, San san) =>
      e.pagosParaRevisar(san).where((PagoRevisable p) => !p.propia).toList();

  /// Dos personas distintas de la lista (alguien puede aparecer en más de un pago).
  (Miembro, Miembro) dosDistintas(List<PagoRevisable> pagos) {
    final Miembro a = pagos.first.de;
    return (a, pagos.firstWhere((PagoRevisable p) => p.de != a).de);
  }

  int sumaDe(List<PagoRevisable> pagos, Miembro m) => pagos
      .where((PagoRevisable p) => p.de == m)
      .fold(0, (int a, PagoRevisable p) => a + p.monto);

  Set<EstadoRevision> estadosDe(List<PagoRevisable> pagos, Miembro m) =>
      <EstadoRevision>{for (final PagoRevisable p in pagos) if (p.de == m) p.estado};

  void pantalla(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  group('1 · lo confirmado se guarda', () {
    test('por números: confirmar, recargar desde el almacén y siguen confirmados', () {
      final AlmacenEnMemoria almacen = AlmacenEnMemoria();
      final EstadoApp a = EstadoApp()..usarAlmacen(almacen);
      final List<PagoRevisable> pagos = ajenos(a, contabilidad);
      final (Miembro llego, Miembro noLlego) = dosDistintas(pagos);
      a.confirmarRevision(contabilidad,
          llegaron: <Miembro>[llego], noLlegaron: <Miembro>[noLlego]);
      // 0.16.4: se guarda en el libro.
      expect(almacen.leer(EstadoApp.claveLibro), isNotNull);

      final EstadoApp b = EstadoApp()..usarAlmacen(almacen);
      final List<PagoRevisable> despues = ajenos(b, contabilidad);
      expect(estadosDe(despues, llego), <EstadoRevision>{EstadoRevision.confirmado});
      expect(estadosDe(despues, noLlego), <EstadoRevision>{EstadoRevision.noLlego});
      expect(
          despues
              .where((PagoRevisable p) => p.de != llego && p.de != noLlego)
              .every((PagoRevisable p) => p.estado == EstadoRevision.porRevisar),
          isTrue);
      // Sin almacén (otra instancia que no lo lee) no hay nada confirmado.
      expect(ajenos(EstadoApp(), contabilidad).first.estado, EstadoRevision.porRevisar);
    });

    test('que se rifa: lo confirmado de la entrega sobrevive a recargar', () {
      final AlmacenEnMemoria almacen = AlmacenEnMemoria();
      final EstadoApp a = EstadoApp()..usarAlmacen(almacen);
      expect(a.rifarAhora(barrio, sufijo: 'Q7KM'), isNotNull);
      final List<PagoRevisable> pagos = ajenos(a, barrio);
      a.confirmarRevision(barrio,
          llegaron: <Miembro>[pagos[0].de, pagos[1].de], noLlegaron: <Miembro>[pagos[2].de]);

      final EstadoApp b = EstadoApp()..usarAlmacen(almacen);
      final List<PagoRevisable> despues = ajenos(b, barrio);
      expect(despues[0].estado, EstadoRevision.confirmado);
      expect(despues[1].estado, EstadoRevision.confirmado);
      expect(despues[2].estado, EstadoRevision.noLlego);
      expect(despues[3].estado, EstadoRevision.porRevisar);
      expect(b.faltanPorPagar(barrio), a.faltanPorPagar(barrio));
    });

    test('igual: lo confirmado y lo que no llegó en la oficina también se guardan', () {
      final AlmacenEnMemoria almacen = AlmacenEnMemoria();
      final EstadoApp a = EstadoApp()..usarAlmacen(almacen);
      a.confirmarRevision(oficina,
          llegaron: <Miembro>[Gente.junior], noLlegaron: <Miembro>[Gente.wanda]);
      final EstadoApp b = EstadoApp()..usarAlmacen(almacen);
      EstadoCuota de(Miembro m) =>
          b.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro == m).estado;
      expect(de(Gente.junior), EstadoCuota.confirmado);
      expect(de(Gente.wanda), EstadoCuota.noLlego);
    });

    test('un guardado dañado o de otra versión se ignora sin romper', () {
      final AlmacenEnMemoria roto = AlmacenEnMemoria()..guardar(claveRevisiones, 'no es json');
      expect(() => EstadoApp().usarAlmacen(roto), returnsNormally);
      final AlmacenEnMemoria otra = AlmacenEnMemoria()
        ..guardar(claveRevisiones, '{"v":99,"conf":{"contabilidad":["Ana"]}}');
      final EstadoApp e = EstadoApp()..usarAlmacen(otra);
      expect(ajenos(e, contabilidad).first.estado, EstadoRevision.porRevisar);
    });
  });

  group('2 · le avisamos a cada persona', () {
    test('por números: el que no llegó aparece como no llegado y el historial de los confirmados lo dice',
        () {
      final EstadoApp e = EstadoApp();
      final List<PagoRevisable> pagos = ajenos(e, contabilidad);
      final (Miembro llego, Miembro noLlego) = dosDistintas(pagos);
      e.confirmarRevision(contabilidad,
          llegaron: <Miembro>[llego], noLlegaron: <Miembro>[noLlego]);

      expect(e.revisionDe(contabilidad, noLlego), EstadoRevision.noLlego);
      final CuotaHistorial fila = e.historialDe(contabilidad, noLlego).first;
      expect(fila.estado, EstadoCuota.noLlego);

      final CuotaHistorial ok = e.historialDe(contabilidad, llego).first;
      expect(ok.estado, EstadoCuota.confirmado);
      expect(ok.deRevision, isTrue);
      expect(ok.confirmo, 'tú');
      expect(ok.confirmadoEn, fechaSinDia(sinTerminar.hoy));
    });

    test('cada persona recibe su aviso en Avisos, con su monto', () {
      final EstadoApp e = EstadoApp();
      final List<PagoRevisable> pagos = ajenos(e, contabilidad);
      final (Miembro llego, Miembro noLlego) = dosDistintas(pagos);
      e.confirmarRevision(contabilidad,
          llegaron: <Miembro>[llego], noLlegaron: <Miembro>[noLlego]);
      final List<String> textos = <String>[for (final Aviso a in e.bandeja) a.texto];
      expect(
          textos,
          contains('Le avisamos a ${llego.corto}: su pago de ${pesos(sumaDe(pagos, llego))} '
              'en «${contabilidad.nombre}» fue confirmado.'));
      expect(
          textos,
          contains('Le avisamos a ${noLlego.corto}: su pago de ${pesos(sumaDe(pagos, noLlego))} '
              'en «${contabilidad.nombre}» no llegó. Puede volver a mandar el comprobante.'));
    });

    test('igual: «No me llegó» pasa por marcarNoLlego y «Pedir otro comprobante» por pedirOtraCaptura',
        () {
      final EstadoApp e = EstadoApp();
      e.confirmarRevision(oficina, llegaron: <Miembro>[], noLlegaron: <Miembro>[Gente.wanda]);
      expect(e.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro == Gente.wanda).estado,
          EstadoCuota.noLlego);
      e.pedirOtroComprobante(oficina, Gente.junior);
      expect(e.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro == Gente.junior).estado,
          EstadoCuota.pendiente);
      final List<String> textos = <String>[for (final Aviso a in e.bandeja) a.texto];
      expect(textos.where((String t) => t.startsWith('Le avisamos a ${Gente.wanda.corto}: ')),
          hasLength(1));
      expect(textos.where((String t) => t.startsWith('Le avisamos a ${Gente.junior.corto}: ')),
          hasLength(1));
    });

    test('un «no llegó» de un san por números no toca la cuota de quien se llame igual en la oficina',
        () {
      final EstadoApp e = EstadoApp();
      final Map<Miembro, EstadoCuota> antes = <Miembro, EstadoCuota>{
        for (final CuotaMiembro c in e.cuotasOficina) c.miembro: c.estado,
      };
      e.confirmarRevision(contabilidad,
          llegaron: <Miembro>[],
          noLlegaron: <Miembro>[for (final PagoRevisable p in ajenos(e, contabilidad)) p.de]);
      final Map<Miembro, EstadoCuota> despues = <Miembro, EstadoCuota>{
        for (final CuotaMiembro c in e.cuotasOficina) c.miembro: c.estado,
      };
      expect(despues, antes);
    });
  });

  group('3 · una sola cifra para lo mismo', () {
    test('los pagos que te llegan salen de las personas, no de «números menos uno»', () {
      expect(contabilidad.numeros, 100);
      expect(pagadoresDe(contabilidad), contabilidad.participaciones.length - 1);
      expect(pagadoresDe(contabilidad), isNot(contabilidad.numeros - 1));
      expect(pagadoresDe(oficina), 9);
    });

    test('el avance cuenta lo marcado «No me llegó» como faltante', () {
      final EstadoApp e = EstadoApp();
      final List<PagoRevisable> pagos = ajenos(e, contabilidad);
      final int total = pagos.fold(0, (int a, PagoRevisable p) => a + p.monto);
      expect(e.avanceDe(contabilidad)!.confirmado, 0);
      expect(e.avanceDe(contabilidad)!.total, total);
      final (Miembro llego, Miembro noLlego) = dosDistintas(pagos);
      e.confirmarRevision(contabilidad,
          llegaron: <Miembro>[llego], noLlegaron: <Miembro>[noLlego]);
      final AvanceDeCobro a = e.avanceDe(contabilidad)!;
      final int ok = sumaDe(pagos, llego);
      expect(a.confirmado, ok);
      expect(a.faltan, total - ok);
      expect(a.texto, 'Confirmados ${pesos(ok)} · Faltan ${pesos(total - ok)}');
    });

    testWidgets('Confirmar pagos muestra «Confirmados … · Faltan …» y se mueve al confirmar',
        (WidgetTester tester) async {
      pantalla(tester);
      Future<void> abrir() async {
        await tester.pumpWidget(MaterialApp(
            theme: construirTema(paletaMarca, Brightness.light),
            home: PantallaValidar(san: oficina)));
        await tester.pump();
      }

      await abrir();
      // 4 de 9 cuotas ya confirmadas: RD$8,000 de RD$18,000.
      expect(find.text('Confirmados RD\$8,000 · Faltan RD\$10,000'), findsOneWidget);
      await tester.tap(find.text('Marcar todos como llegados'));
      await tester.pump();
      await tester.tap(find.text('Confirmar (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, confirmar'));
      await tester.pumpAndSettle();
      expect(find.text('Confirmados RD\$12,000 · Faltan RD\$6,000'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('el san por números muestra el avance real junto al total', (WidgetTester tester) async {
      pantalla(tester);
      await tester.pumpWidget(MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          home: PantallaValidar(san: contabilidad)));
      await tester.pump();
      final List<PagoRevisable> pagos = ajenos(estado, contabilidad);
      final int total = pagos.fold(0, (int a, PagoRevisable p) => a + p.monto);
      expect(find.text('Te deben llegar ${pesos(total)} en ${pagos.length} pagos.'), findsOneWidget);
      expect(find.text('Confirmados RD\$0 · Faltan ${pesos(total)}'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('las reglas dicen «tu turno» y «te llegan», no «cobras» el bruto',
        (WidgetTester tester) async {
      pantalla(tester);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => mostrarReglas(context, contabilidad, general: true),
            child: const Text('abrir'),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tu turno es de RD\$40,000 y te llegan RD\$36,000'),
          findsOneWidget);
      expect(find.textContaining('y cobras RD\$40,000'), findsNothing);
      await cerrar(tester);
    });
  });

  group('4 · lo confirmado llega a todas partes', () {
    testWidgets('«Cobrada · falta confirmar» hasta que todo esté confirmado',
        (WidgetTester tester) async {
      pantalla(tester);
      final DateTime fecha = contabilidad.fechasCobro[contabilidad.proximaFecha];
      sinTerminar.pasarDias(fecha.difference(DateTime(2026, 12, 3)).inDays);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/san/contabilidad'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Cobrada · falta confirmar'), findsOneWidget);
      expect(find.text('Próxima'), findsNothing);

      estado.confirmarRevision(contabilidad,
          llegaron: <Miembro>[for (final PagoRevisable p in ajenos(estado, contabilidad)) p.de],
          noLlegaron: <Miembro>[]);
      await tester.pump();
      expect(find.text('Cobrada · falta confirmar'), findsNothing);
      expect(find.text('Cobrada y confirmada'), findsNWidgets(2));
      await cerrar(tester);
    });

    testWidgets('antes de la fecha la fila sigue «Próxima» y muestra el avance',
        (WidgetTester tester) async {
      pantalla(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/san/contabilidad'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Próxima'), findsOneWidget);
      // Lo que pasa por ti (no lo que se paga directo): «Por ti pasan … · confirmados …».
      expect(find.textContaining('Por ti pasan RD\$'), findsOneWidget);
      expect(find.textContaining('Confirmados RD\$0'), findsOneWidget);
      final List<PagoRevisable> pagos = ajenos(estado, contabilidad);
      estado.confirmarRevision(contabilidad,
          llegaron: <Miembro>[pagos.first.de], noLlegaron: <Miembro>[]);
      await tester.pump();
      expect(find.textContaining('Confirmados RD\$0'), findsNothing);
      expect(find.textContaining('Por ti pasan RD\$'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Inicio y Pagos tienen una fila corta del san por números; la cifra va en Confirmar pagos',
        (WidgetTester tester) async {
      pantalla(tester);
      final List<PagoRevisable> pagos = ajenos(estado, contabilidad);
      estado.confirmarRevision(contabilidad,
          llegaron: <Miembro>[pagos.first.de], noLlegaron: <Miembro>[]);
      final String avance = estado.avanceDe(contabilidad)!.texto;

      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('San de Contabilidad · domingo 27 dic'), findsOneWidget);
      expect(find.textContaining(avance), findsNothing);
      await cerrar(tester);

      await tester.pumpWidget(const MisanApp(rutaInicial: '/pagos'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('San de Contabilidad · RD\$'), findsWidgets);
      expect(find.textContaining(avance), findsNothing);
      await cerrar(tester);

      // La cifra completa vive en la pantalla de destino.
      await tester.pumpWidget(MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          home: PantallaValidar(san: contabilidad)));
      await tester.pump();
      expect(find.text(avance), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('5 · fechas de los datos, no escritas a mano', () {
    test('el comprobante repetido dice la cuota de la que viene, sacada de los turnos', () {
      final PagoRevisable junior = estado
          .pagosParaRevisar(oficina)
          .firstWhere((PagoRevisable p) => p.de == Gente.junior);
      expect(junior.repetido, isTrue);
      final Turno anterior = oficina.turnos.firstWhere((Turno t) => t.numero == oficina.proximo - 1);
      expect(junior.usadaEn, anterior.fecha);
    });

    test('ni validar.dart ni la bandeja llevan la fecha de la cuota escrita a mano', () {
      final String validar = File('lib/pantallas/validar.dart').readAsStringSync();
      expect(validar.contains('cuota del 30 nov'), isFalse);
      final String datos = File('lib/datos.dart').readAsStringSync();
      expect(datos.contains('la cuota del 15 dic'), isFalse);
      final List<String> textos = <String>[for (final Aviso a in estado.bandeja) a.texto];
      expect(textos.any((String t) => t.contains('la cuota del ${oficina.fechaCuota}')), isTrue);
    });
  });
}
