import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/pantallas/miembro.dart';
import 'package:misan/pantallas/validar.dart';
import 'package:misan/sin_terminar.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/banda.dart';
import 'package:misan/widgets/grupo.dart';
import 'package:misan/widgets/iconos.dart';
import 'package:misan/widgets/monto.dart';

/// 0.15.5: una sola cifra, filas cortas, la demostración en un solo sitio, el orden de los botones
/// y los arreglos de código R1 a R6.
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
    rolesDePrueba = null;
    sanesDePrueba = null;
    estado.limpiarRevisiones();
    sinTerminar.usarAlmacen(AlmacenEnMemoria());
  });

  void pantalla(WidgetTester tester, {double alto = 4000}) {
    tester.view.physicalSize = Size(390, alto);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta, {double alto = 4000}) async {
    pantalla(tester, alto: alto);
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

  List<PagoRevisable> ajenos(San san) =>
      estado.pagosParaRevisar(san).where((PagoRevisable p) => !p.propia).toList();

  /// Cuántas líneas ocupa un texto ya dibujado: se vuelve a medir con el ancho que tuvo.
  int lineas(RenderParagraph rp) {
    final TextPainter tp = TextPainter(
      text: rp.text,
      textDirection: rp.textDirection,
      textScaler: rp.textScaler,
    )..layout(maxWidth: rp.size.width);
    return tp.computeLineMetrics().length;
  }

  Finder monto(int valor) =>
      find.byWidgetPredicate((Widget w) => w is MontoRD && w.valor == valor);

  group('A · una sola cifra', () {
    testWidgets('Cuotas, Confirmar pagos e Inicio dicen lo mismo para la misma fecha',
        (WidgetTester tester) async {
      final AvanceDeCobro a = estado.avanceDe(oficina)!;
      expect(a.total, 18000);
      expect(a.confirmado, 8000);

      // Cuotas: sin la cuota propia, 9 cuotas de 2,000.
      await abrir(tester, '/cuotas');
      expect(monto(a.confirmado), findsWidgets);
      expect(find.text(' confirmados de ${pesos(a.total)}'), findsOneWidget);
      expect(find.text('4 de 9 confirmados · 2 por confirmar · faltan 3 (1 atrasada)'),
          findsOneWidget);
      expect(find.text('Todos 9'), findsOneWidget);
      expect(find.text('Confirmados 4'), findsOneWidget);
      await cerrar(tester);

      // Confirmar pagos: la misma pareja de cifras.
      await tester.pumpWidget(MaterialApp(
          theme: construirTema(paletaMarca, Brightness.light),
          home: PantallaValidar(san: oficina)));
      await tester.pump();
      expect(find.text('Confirmados RD\$8,000 · Faltan RD\$10,000'), findsOneWidget);
      await cerrar(tester);

      // Inicio y Pagos: el total que te llega y lo que ya está confirmado.
      await abrir(tester, '/inicio');
      expect(find.text('Te llegan ${pesos(a.total)}'), findsOneWidget);
      await cerrar(tester);
      await abrir(tester, '/pagos');
      expect(find.textContaining('San de la oficina · ${pesos(a.confirmado)} de ${pesos(a.total)}'),
          findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('en Cuotas la fila de quien cobra no sale ni en «Todos» ni en «Confirmados»',
        (WidgetTester tester) async {
      await abrir(tester, '/cuotas');
      final CuotaMiembro propia = estado.cuotasOficina
          .firstWhere((CuotaMiembro q) => q.estado == EstadoCuota.propia);
      await tester.ensureVisible(find.text('Todos 9'));
      await tester.tap(find.text('Todos 9'));
      await tester.pump();
      expect(find.textContaining(propia.miembro.corto), findsNothing);
      await tester.ensureVisible(find.text('Confirmados 4'));
      await tester.tap(find.text('Confirmados 4'));
      await tester.pump();
      expect(find.textContaining(propia.miembro.corto), findsNothing);
      await cerrar(tester);
    });

    testWidgets('en Cuotas los cuatro filtros van en una sola fila que se desliza de lado',
        (WidgetTester tester) async {
      await abrir(tester, '/cuotas');
      final Finder fila = find.ancestor(
        of: find.widgetWithText(FilterChip, 'Todos 9'),
        matching: find.byWidgetPredicate(
            (Widget w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal),
      );
      expect(fila, findsOneWidget);
      final double y = tester.getTopLeft(find.widgetWithText(FilterChip, 'Deben 3')).dy;
      for (final String t in <String>['Por confirmar 2', 'Confirmados 4', 'Todos 9']) {
        expect(tester.getTopLeft(find.widgetWithText(FilterChip, t)).dy, y, reason: t);
      }
      await cerrar(tester);
    });

    testWidgets('san por números, tarjeta de la fecha: «Por ti pasan … · confirmados …»',
        (WidgetTester tester) async {
      await abrir(tester, '/san/contabilidad');
      expect(find.textContaining('Por ti pasan RD\$'), findsOneWidget);
      expect(find.textContaining('Faltan RD\$'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('con la fecha ya pasada y sin confirmar, ninguna fecha dice «Cobrada y confirmada»',
        (WidgetTester tester) async {
      final DateTime ultima = contabilidad.fechasCobro.last;
      sinTerminar.pasarDias(ultima.difference(DateTime(2026, 12, 3)).inDays + 1);
      await abrir(tester, '/san/contabilidad');
      // Solo las fechas anteriores a la próxima tienen su cierre guardado en los datos.
      expect(find.text('Cobrada y confirmada'), findsNWidgets(contabilidad.proximaFecha));
      expect(find.text('Cobrada · falta confirmar'), findsWidgets);
      await cerrar(tester);
    });

    test('el historial no marca «confirmado» una fecha pasada que no se confirmó', () {
      final DateTime ultima = contabilidad.fechasCobro.last;
      sinTerminar.pasarDias(ultima.difference(DateTime(2026, 12, 3)).inDays + 1);
      final int prox = contabilidad.proximaFecha;
      for (final Participacion p in contabilidad.participaciones) {
        final List<CuotaHistorial> filas = estado.historialDe(contabilidad, p.miembro);
        // La lista va de la más nueva a la más vieja: las primeras son las de la próxima fecha en adelante.
        final Iterable<CuotaHistorial> nuevas = filas.take(filas.length - prox);
        expect(nuevas.where((CuotaHistorial q) => q.estado == EstadoCuota.confirmado), isEmpty,
            reason: p.miembro.nombre);
      }
    });
  });

  group('B · filas cortas en Inicio y Pagos', () {
    testWidgets('Inicio: cada fila con el título y la línea que dice el plan',
        (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      final Finder verMas = find.textContaining(RegExp(r'^Ver \d+ más$'));
      if (verMas.evaluate().isNotEmpty) {
        await tester.ensureVisible(verMas);
        await tester.tap(verMas);
        await tester.pumpAndSettle();
      }
      for (final (String, String) f in <(String, String)>[
        ('Terminar de armar', 'San de la cooperativa · faltan 5 números'),
        ('Pagar RD\$500', 'San familiar · a Carolina M. · vence sábado 5 dic'),
        ('Te llegan RD\$18,000', 'San de la oficina · martes 15 dic · 2 por confirmar'),
        ('Pagar RD\$4,000', 'San de Contabilidad · a Ana Lucía F. · vence domingo 27 dic'),
        ('Te llegan RD\$54,000', 'San de Contabilidad · domingo 27 dic'),
        ('Rifar la entrega', 'San del barrio · sábado 5 dic · 8 de 8 confirmados'),
        ('Cobrar 3 cuotas', 'San de la oficina · 15 dic · Darío S. está atrasado'),
        ('Aprobar un cambio de turno', 'San de la oficina · Franklin T. y Yudelka B.'),
      ]) {
        expect(find.text(f.$1), findsOneWidget, reason: f.$1);
        expect(find.text(f.$2), findsOneWidget, reason: f.$2);
      }
      await cerrar(tester);
    });

    testWidgets('Pagos: «Te van a pagar» con una línea corta por fila', (WidgetTester tester) async {
      await abrir(tester, '/pagos');
      for (final (String, String) f in <(String, String)>[
        ('Entrega del sábado 5 dic', 'San del barrio · RD\$8,000 de 8 · falta rifarla'),
        ('Cuota del 15 dic', 'San de la oficina · RD\$8,000 de RD\$18,000 · 2 por confirmar'),
        ('Cobro del domingo 27 dic', 'San de Contabilidad · RD\$54,000 de 11 personas'),
      ]) {
        expect(find.text(f.$1), findsOneWidget, reason: f.$1);
        expect(find.text(f.$2), findsOneWidget, reason: f.$2);
      }
      await cerrar(tester);
    });

    testWidgets('Pagos: «Tus pagos» y «Ya pagaste» llevan el san de título y la cuota debajo',
        (WidgetTester tester) async {
      await abrir(tester, '/pagos');
      expect(find.text('Cuota del 5 dic · a Carolina M.'), findsOneWidget);
      expect(find.text('Tu propia cuota · cuenta como pagada'), findsWidgets);
      expect(find.textContaining('· pagaste el'), findsWidgets);
      // Flecha solo donde se abre algo.
      for (final Fila f in tester.widgetList<Fila>(find.byType(Fila))) {
        expect(f.flecha, f.alTocar != null, reason: f.titulo);
      }
      await cerrar(tester);
    });

    testWidgets('el título de cada fila cabe en una línea y el detalle en dos, sin «;»',
        (WidgetTester tester) async {
      for (final String ruta in <String>['/inicio', '/pagos']) {
        await abrir(tester, ruta);
        final Finder verMas = find.textContaining(RegExp(r'^Ver \d+ más$'));
        if (verMas.evaluate().isNotEmpty) {
          await tester.ensureVisible(verMas);
          await tester.tap(verMas);
          await tester.pumpAndSettle();
        }
        int vistas = 0;
        final Set<String> grupos = <String>{'Te toca', 'Para organizar', 'Te van a pagar', 'Tus pagos'};
        final List<Fila> filas = <Fila>[
          for (final Grupo g in tester.widgetList<Grupo>(find.byType(Grupo)))
            if (grupos.any((String t) => g.titulo != null && g.titulo!.startsWith(t)))
              ...tester.widgetList<Fila>(
                  find.descendant(of: find.byWidget(g), matching: find.byType(Fila))),
        ];
        for (final Fila f in filas) {
          final Finder titulo = find.descendant(of: find.byWidget(f), matching: find.text(f.titulo));
          if (titulo.evaluate().isEmpty) continue;
          vistas++;
          expect(lineas(tester.renderObject<RenderParagraph>(titulo.first)), 1,
              reason: '$ruta · ${f.titulo}');
          final String? sub = f.subtitulo;
          if (sub == null) continue;
          expect(sub.contains(';'), isFalse, reason: sub);
          final Finder detalle = find.descendant(of: find.byWidget(f), matching: find.text(sub));
          if (detalle.evaluate().isEmpty) continue;
          expect(lineas(tester.renderObject<RenderParagraph>(detalle.first)), lessThanOrEqualTo(2),
              reason: '$ruta · $sub');
        }
        expect(vistas, greaterThan(3), reason: ruta);
        await cerrar(tester);
      }
    });

    test('el san sin terminar da una línea corta; la larga sigue en Sanes', () {
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(AlmacenEnMemoria());
      final SinTerminar s = g.lista.single;
      expect(s.faltaCorto, 'faltan 5 números');
      expect(s.lineaFalta,
          'Faltan 5 números por repartir · hay 3 personas sin fecha · falta 1 teléfono');
    });
  });

  group('C · la demostración en un solo sitio', () {
    test('ninguna pantalla de lib/ dibuja «Demo: …»', () {
      final StringBuffer fuente = StringBuffer();
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is File && f.path.endsWith('.dart')) fuente.write(f.readAsStringSync());
      }
      expect(fuente.toString().contains("'Demo: "), isFalse);
    });

    testWidgets('Perfil › Demostración: aviso arriba y una línea que explica cada acción',
        (WidgetTester tester) async {
      await abrir(tester, '/perfil');
      await tester.tap(find.text('Demostración'));
      await tester.pumpAndSettle();
      expect(find.text('Esto solo existe en la maqueta.'), findsOneWidget);
      expect(find.byType(PantallaDemostracion), findsOneWidget);
      int acciones = 0;
      for (final Fila f in tester.widgetList<Fila>(find.byType(Fila))) {
        if (f.alTocar == null) continue;
        acciones++;
        if (f.titulo == 'Demostración') continue;
        expect(f.subtitulo, isNotNull, reason: f.titulo);
        expect(f.subtitulo!.trim(), isNotEmpty, reason: f.titulo);
      }
      expect(acciones, greaterThanOrEqualTo(3));
      await cerrar(tester);
    });

    testWidgets('«Quitar Plus» y «Pasar 23 días» funcionan desde Demostración',
        (WidgetTester tester) async {
      estado.activarPlus('oficina');
      await abrir(tester, '/demostracion');
      await tester.tap(find.text('Quitar Plus'));
      await tester.pump();
      expect(estado.plus, isFalse);
      await tester.tap(find.text('Pasar 23 días'));
      await tester.pump();
      expect(sinTerminar.avisos.length, 1);
      await cerrar(tester);
    });
  });

  group('D · orden de los botones y detalles', () {
    testWidgets('Armar: el botón lleno es el paso que sigue y los otros dos van iguales, lado a lado',
        (WidgetTester tester) async {
      await abrir(tester, '/armar');
      final Finder lleno = find.byType(FilledButton);
      final Finder acomodar = find.widgetWithText(FilledButton, 'Acomodar a los que faltan (3)');
      expect(acomodar, findsOneWidget);
      expect(tester.getSize(acomodar).width, greaterThan(300), reason: 'ancho completo');
      expect(tester.getSize(acomodar).width,
          greaterThan(tester.getSize(find.widgetWithText(OutlinedButton, 'Agregar persona')).width));
      expect(lleno, findsWidgets);
      final Finder agregar = find.widgetWithText(OutlinedButton, 'Agregar persona');
      final Finder elegir = find.widgetWithText(OutlinedButton, 'Que la gente elija');
      expect(agregar, findsOneWidget);
      expect(elegir, findsOneWidget);
      expect(tester.getTopLeft(agregar).dy, tester.getTopLeft(elegir).dy);
      expect(tester.getSize(agregar).width, tester.getSize(elegir).width);
      expect(tester.getTopLeft(agregar).dy, greaterThan(tester.getTopLeft(acomodar).dy));
      await cerrar(tester);
    });

    testWidgets('Sanes: «Nuevo san» y «Unirme con un código» iguales y lado a lado',
        (WidgetTester tester) async {
      await abrir(tester, '/sanes');
      final Finder nuevo = find.widgetWithText(OutlinedButton, 'Nuevo san');
      final Finder unirme = find.widgetWithText(OutlinedButton, 'Unirme con un código');
      expect(tester.getTopLeft(nuevo).dy, tester.getTopLeft(unirme).dy);
      expect(tester.getSize(nuevo).width, tester.getSize(unirme).width);
      await cerrar(tester);
    });

    testWidgets('Sanes con letra grande: uno encima del otro, del mismo ancho',
        (WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await abrir(tester, '/sanes', alto: 6000);
      final Finder nuevo = find.widgetWithText(OutlinedButton, 'Nuevo san');
      final Finder unirme = find.widgetWithText(OutlinedButton, 'Unirme con un código');
      expect(tester.getTopLeft(unirme).dy, greaterThan(tester.getTopLeft(nuevo).dy));
      expect(tester.getSize(nuevo).width, tester.getSize(unirme).width);
      await cerrar(tester);
    });

    test('la fecha larga sale del reloj de la app', () {
      expect(fechaLarga(DateTime(2026, 12, 3)), 'Jueves 3 de diciembre');
      expect(fechaLarga(DateTime(2026, 12, 5)), 'Sábado 5 de diciembre');
    });

    testWidgets('Inicio: la banda dice «Inicio» y la fecha de abajo sigue al reloj de la app',
        (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      expect(find.descendant(of: find.byType(BandaPestana), matching: find.text('Inicio')),
          findsOneWidget);
      expect(find.text('Jueves 3 de diciembre'), findsOneWidget);
      sinTerminar.pasarDias(2);
      await tester.pump();
      expect(find.text(fechaLarga(sinTerminar.hoy)), findsOneWidget);
      expect(find.text('Sábado 5 de diciembre'), findsOneWidget);
      await cerrar(tester);
    });

    test('las reglas no escriben fechas a mano: salen de los días de gracia', () {
      final String fuente = File('lib/pantallas/reglas.dart').readAsStringSync();
      expect(fuente.contains('para el 17'), isFalse);
      expect(fuente.contains('para el 2.'), isFalse);
      expect(fuente.contains('15 + g'), isTrue);
    });

    testWidgets('san que se rifa › «Ya cobraron»: sin tachar y con el icono de hecho',
        (WidgetTester tester) async {
      await abrir(tester, '/san/barrio');
      expect(find.text('Ya cobraron'), findsOneWidget);
      expect(
          find.byWidgetPredicate((Widget w) =>
              w is Text && w.style?.decoration == TextDecoration.lineThrough),
          findsNothing);
      expect(
          find.byWidgetPredicate(
              (Widget w) => w is IconoMS && w.icono == IconoMiSan.verificado),
          findsWidgets);
      await cerrar(tester);
    });
  });

  group('E · código', () {
    testWidgets('R1: /miembro abre con una persona de cada tipo de san, organices o no',
        (WidgetTester tester) async {
      for (final bool solo in <bool>[false, true]) {
        for (final San san in sanesTodos) {
          if (solo) {
            rolesDePrueba = <String, Rol>{for (final San s in sanesTodos) s.id: Rol.participas};
          } else {
            rolesDePrueba = null;
          }
          final Miembro persona = san.turnos.isNotEmpty
              ? san.turnos.first.miembro
              : san.participaciones.first.miembro;
          await abrir(tester, '/inicio');
          await irA(tester, '/miembro', ArgumentosMiembro(sanId: san.id, miembro: persona));
          expect(tester.takeException(), isNull, reason: '${san.id} solo=$solo');
          expect(find.text('Historial'), findsOneWidget, reason: '${san.id} solo=$solo');
          expect(find.text(persona.nombre), findsWidgets, reason: '${san.id} solo=$solo');
          await cerrar(tester);
        }
      }
    });

    testWidgets('R1: sin turnos, quien no tiene nada ve «Todavía no hay movimientos.»',
        (WidgetTester tester) async {
      rolesDePrueba = <String, Rol>{for (final San s in sanesTodos) s.id: Rol.participas};
      const Miembro fuera = Miembro('Persona Aparte', 'Persona A.', 'PA',
          telefono: '809-555-0100',
          cuenta: CuentaCobro(
              banco: 'Banreservas',
              tipo: 'Ahorro',
              numero: '9600000001',
              titular: 'Persona Aparte',
              documento: '00100000001'));
      expect(movimientosSinTurno(contabilidad, fuera), isEmpty);
      await abrir(tester, '/inicio');
      await irA(tester, '/miembro', ArgumentosMiembro(sanId: 'contabilidad', miembro: fuera));
      expect(find.text('Todavía no hay movimientos.'), findsOneWidget);
      await cerrar(tester);
    });

    test('R1: sin turnos se ven los números y lo que cobra o cobró cada quien', () {
      final Miembro quien = contabilidad.participaciones.first.miembro;
      final List<String> lineas = movimientosSinTurno(contabilidad, quien);
      expect(lineas, isNotEmpty);
      expect(lineas.first.startsWith('Tiene '), isTrue);
    });

    test('R2: los ganchos de prueba solo se leen en depuración y están marcados', () {
      expect(kDebugMode, isTrue);
      final String fuente = File('lib/datos.dart').readAsStringSync();
      expect(fuente.contains('@visibleForTesting\nList<San>? sanesDePrueba;'), isTrue);
      expect(fuente.contains('@visibleForTesting\nMap<String, Rol>? rolesDePrueba;'), isTrue);
      expect(fuente.contains('kDebugMode ? sanesDePrueba : null'), isTrue);
      expect(fuente.contains('kDebugMode ? rolesDePrueba : null'), isTrue);
      // En depuración (donde corren las pruebas) sí tienen efecto.
      sanesDePrueba = <San>[familiar];
      expect(sanesTodos, <San>[familiar]);
      rolesDePrueba = <String, Rol>{oficina.id: Rol.participas};
      expect(puedeOrganizar(oficina), isFalse);
    });

    test('R5: «No me llegó» en el san por números y en el que se rifa lo ve la persona como no llegado',
        () {
      for (final San san in <San>[contabilidad, barrio]) {
        final EstadoApp e = EstadoApp();
        // En el san que se rifa los pagos por revisar llegan después de cada rifa.
        if (san.seRifa) expect(e.rifarAhora(san), isNotNull);
        final List<PagoRevisable> pagos =
            e.pagosParaRevisar(san).where((PagoRevisable p) => !p.propia).toList();
        final Miembro quien = pagos.first.de;
        e.confirmarRevision(san, llegaron: const <Miembro>[], noLlegaron: <Miembro>[quien]);
        expect(e.revisionDe(san, quien), EstadoRevision.noLlego, reason: san.id);
        final List<CuotaHistorial> filas = e.historialDe(san, quien);
        expect(filas.where((CuotaHistorial q) => q.estado == EstadoCuota.noLlego), isNotEmpty,
            reason: san.id);
        expect(
            e.bandeja.any((Aviso a) =>
                a.texto.contains('Le avisamos a ${quien.corto}') && a.texto.contains('no llegó')),
            isTrue,
            reason: san.id);
      }
    });

    testWidgets('R5: en la pantalla de la persona se lee «Marcaron que el pago no llegó»',
        (WidgetTester tester) async {
      final Miembro quien = ajenos(contabilidad).first.de;
      estado.confirmarRevision(contabilidad,
          llegaron: const <Miembro>[], noLlegaron: <Miembro>[quien]);
      await abrir(tester, '/inicio');
      await irA(tester, '/miembro', ArgumentosMiembro(sanId: 'contabilidad', miembro: quien));
      expect(find.text('Marcaron que el pago no llegó'), findsWidgets);
      await cerrar(tester);
    });

    test('R6: limpiar lo confirmado también limpia quién ya pagó la entrega del san que se rifa', () {
      final EstadoApp e = EstadoApp();
      expect(e.faltanPorPagar(barrio), 0);
      expect(e.rifarAhora(barrio), isNotNull);
      expect(e.faltanPorPagar(barrio), barrio.participaciones.length - 1);
      e.limpiarEnMemoria();
      expect(e.faltanPorPagar(barrio), 0);
    });
  });
}
