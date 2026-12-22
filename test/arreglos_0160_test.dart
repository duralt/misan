import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';
import 'package:misan/salidas.dart';
import 'package:misan/main.dart';
import 'package:misan/tema.dart';
import 'package:misan/xlsx/leer_xlsx.dart';
import 'package:misan/xlsx/zip.dart';

/// 0.16.0: el libro de movimientos y el cuadre. Todas las cifras de abajo están hechas a mano.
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
    estado.reiniciarCanalesRecordatorio();
  });

  /// Cuatro personas, RD$1,000 por entrega, cobra una por mes: 15 dic, 15 ene, 15 feb, 15 mar.
  San _chicoBase({int pct = 0, String id = 'chico'}) => San(
        id: id,
        nombre: 'San chico',
        rol: Rol.administras,
        cuota: 1000,
        frecuencia: 'mensual',
        numeros: 4,
        ganancia: 0,
        gananciaPct: pct,
        entrega: 4000,
        fechaCuota: '15 dic',
        proximo: 3,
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

  /// El mismo san con todo lo vencido pagado y sellado en el libro (una cuota sin pago no cuenta
  /// como pagada, así que cada pago se sella a mano).
  San chico({int pct = 0}) {
    final San san = _chicoBase(pct: pct);
    for (final EntregaDelSan e in entregasDe(san)) {
      for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, const <Traspaso>[])) {
        estado.sellarParaPrueba(san.id, e.indice, t.$1, EstadoMovimiento.confirmado, e.fecha);
      }
    }
    return san;
  }

  // Primero de febrero de 2027: vencieron la entrega de dic y la de ene.
  final DateTime febrero = DateTime(2027, 2, 1);

  FilaCuadre de(Cuadre c, Miembro m) => c.filas.firstWhere((FilaCuadre f) => f.miembro == m);

  group('el saldo, con cifras a mano', () {
    test('san de 4: Ana cobró 4,000 en dic, Ramón en ene; todos pusieron 2,000: todo al día', () {
      final Cuadre c = cuadreDe(chico(), hoy: febrero);
      expect(c.hastaEntrega, 1);
      expect(de(c, Gente.ana).pagado, 2000);
      expect(de(c, Gente.ana).cobrado, 4000);
      expect(de(c, Gente.ramon).pagado, 2000);
      expect(de(c, Gente.ramon).cobrado, 4000);
      expect(de(c, Gente.pedro).pagado, 2000);
      expect(de(c, Gente.pedro).cobrado, 0);
      expect(de(c, Gente.yokasta).pagado, 2000);
      expect(de(c, Gente.yokasta).cobrado, 0);
      for (final FilaCuadre f in c.filas) {
        expect(f.saldo, 0);
        expect(f.textoSaldo, 'Al día');
      }
      expect(c.porCuadrar, 0);
      expect(c.linea, 'Todo cuadra.');
    });

    test('antes de la primera fecha nadie debe nada', () {
      final Cuadre c = cuadreDe(chico(), hoy: DateTime(2026, 12, 1));
      expect(c.hastaEntrega, -1);
      for (final FilaCuadre f in c.filas) {
        expect(f.saldo, 0);
        expect(f.pagado, 0);
      }
    });

    test('con 5% de ganancia: Ramón le pasa 200 a Yokasta y su saldo sigue en cero', () {
      // Ramón cobra 4,000 en ene; el 5% son 200 que son de Yokasta (quien organiza).
      final Cuadre c = cuadreDe(chico(pct: 5), hoy: febrero);
      expect(de(c, Gente.ramon).pagado, 2200);
      expect(de(c, Gente.ramon).cobrado, 4000);
      expect(de(c, Gente.yokasta).pagado, 2000);
      expect(de(c, Gente.yokasta).cobrado, 200 + 200);
      // Ana también pasa 200 de lo que cobró en dic.
      expect(de(c, Gente.ana).pagado, 2200);
      for (final FilaCuadre f in c.filas) {
        expect(f.saldo, 0);
      }
    });

    test('la suma de los saldos da cero con cualquier ganancia', () {
      for (final int pct in <int>[0, 3, 5, 10]) {
        final Cuadre c = cuadreDe(chico(pct: pct), hoy: DateTime(2027, 3, 20));
        expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0, reason: 'pct $pct');
      }
    });

    test('Oficina: Darío no pagó el 30 nov: debe 2,000 y Wanda, que cobró, no recibió 2,000', () {
      final Cuadre c = cuadreDe(oficina);
      // Vencieron 5 entregas (30 sep, 15 oct, 30 oct, 15 nov, 30 nov); la del 15 dic no.
      expect(c.hastaEntrega, 4);
      final FilaCuadre dario = de(c, Gente.dario);
      expect(dario.pagado, 8000); // 4 entregas de 2,000
      expect(dario.cobrado, 0);
      expect(dario.saldo, 2000);
      expect(dario.textoSaldo, 'Debe RD\$2,000');
      final FilaCuadre wanda = de(c, Gente.wanda);
      expect(wanda.pagado, 10000); // 5 cuotas, la suya incluida
      expect(wanda.cobrado, 18000); // 20,000 menos los 2,000 de Darío
      expect(wanda.saldo, -2000);
      expect(wanda.textoSaldo, 'Se le debe RD\$2,000');
      expect(de(c, Gente.ana).saldo, 0);
      expect(c.porCuadrar, 2000);
      expect(c.linea, 'Faltan RD\$2,000 por cuadrar.');
    });

    test('la suma de los saldos da cero en cada san de muestra', () {
      for (final San san in sanesTodos) {
        final Cuadre c = cuadreDe(san);
        expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0, reason: san.id);
      }
    });
  });

  group('una cuota vencida sin pago no está pagada (0.16.3)', () {
    test('Pedro no pagó dos fechas de RD\$1,000: debe RD\$2,000 y faltan RD\$2,000 por cuadrar', () {
      final San san = _chicoBase(id: 'chico-sin-pedro');
      for (final EntregaDelSan e in entregasDe(san)) {
        for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, const <Traspaso>[])) {
          if (t.$1 == Gente.pedro) continue;
          estado.sellarParaPrueba(san.id, e.indice, t.$1, EstadoMovimiento.confirmado, e.fecha);
        }
      }
      final Cuadre c = cuadreDe(san, hoy: febrero);
      expect(de(c, Gente.pedro).textoSaldo, 'Debe RD\$2,000');
      expect(de(c, Gente.pedro).pagado, 0);
      expect(de(c, Gente.pedro).deudas.length, 2);
      expect(de(c, Gente.ana).textoSaldo, 'Se le debe RD\$1,000');
      expect(de(c, Gente.ramon).textoSaldo, 'Se le debe RD\$1,000');
      expect(c.porCuadrar, 2000);
      expect(c.linea, 'Faltan RD\$2,000 por cuadrar.');
    });

    test('sin ningún sello nadie ha pagado: cada quien debe su parte', () {
      final Cuadre c = cuadreDe(_chicoBase(id: 'chico-vacio'), hoy: febrero);
      // Ana cobra 4,000 en dic y Ramón 4,000 en ene; cada quien debía 2,000 en total.
      expect(de(c, Gente.pedro).saldo, 2000);
      expect(de(c, Gente.yokasta).saldo, 2000);
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
    });

    test('dos personas con el mismo nombre no se pisan el sello', () {
      final Miembro a = Miembro('Nena Rosario', 'Nena R.', 'NR', telefono: '+18095550166', cuenta: Gente.ana.cuenta);
      final Miembro b = Miembro('Nena Rosario', 'Nena R.', 'NR', telefono: '+18295550177', cuenta: Gente.ana.cuenta);
      estado.sellarParaPrueba('x-sellos', 0, a, EstadoMovimiento.confirmado, DateTime(2026, 12, 1));
      // 0.16.4: el libro guarda por identificador de persona (aquí, sin identificador, el celular).
      expect(estado.libroEscrito.any((RegistroPago r) => r.sanId == 'x-sellos' && r.de == a.clave), isTrue);
      expect(estado.libroEscrito.any((RegistroPago r) => r.sanId == 'x-sellos' && r.de == b.clave), isFalse);
    });
  });

  group('el libro', () {
    test('cada cuota queda como un movimiento de quien paga a quien cobra', () {
      final List<Movimiento> m =
          movimientosDe(chico()).where((Movimiento x) => x.fecha == 0).toList();
      final List<Movimiento> aAna = m
          .where((Movimiento x) =>
              x.tipo == TipoMovimiento.cuota && x.para == Gente.ana && x.de != Gente.ana)
          .toList();
      expect(aAna.length, 3);
      expect(aAna.every((Movimiento x) => x.monto == 1000), isTrue);
      expect(aAna.every((Movimiento x) => x.comprobante), isTrue);
      final Set<Miembro> quienes = <Miembro>{for (final Movimiento x in aAna) x.de!};
      expect(quienes, <Miembro>{Gente.ramon, Gente.yokasta, Gente.pedro});
      final Movimiento cobro = m.firstWhere((Movimiento x) => x.tipo == TipoMovimiento.cobro);
      expect(cobro.monto, 4000);
      expect(cobro.para, Gente.ana);
    });

    test('lo confirmado se sella y sobrevive a recargar', () {
      final AlmacenEnMemoria almacen = AlmacenEnMemoria();
      estado.usarAlmacen(almacen);
      estado.limpiarEnMemoria();
      estado.confirmarPago(Gente.wanda);
      // 0.16.4: se comprueba desde fuera, con lo que dice Cuotas.
      EstadoCuota deWanda() =>
          estado.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro == Gente.wanda).estado;
      expect(deWanda(), EstadoCuota.confirmado);
      estado.limpiarEnMemoria();
      expect(estado.libroEscrito, isEmpty);
      expect(deWanda(), EstadoCuota.porConfirmar);
      estado.usarAlmacen(almacen);
      expect(deWanda(), EstadoCuota.confirmado);
      estado.limpiarEnMemoria();
      estado.usarAlmacen(AlmacenEnMemoria());
    });

    test('un guardado viejo, sin libro, abre y el libro se genera', () {
      final AlmacenEnMemoria vacio = AlmacenEnMemoria();
      estado.limpiarEnMemoria();
      estado.usarAlmacen(vacio);
      expect(estado.libroEscrito, isEmpty);
      expect(movimientosDe(oficina), isNotEmpty);
    });
  });

  group('el .xlsx del cuadre', () {
    test('trae las hojas «Cuadre» y «Movimientos»', () {
      final Cuadre c = cuadreDe(chico(), hoy: febrero);
      final Uint8List bytes = cuadreXlsx(c);
      final Map<String, Uint8List> z = leerZip(bytes);
      expect(z.keys, contains('xl/worksheets/sheet1.xml'));
      expect(z.keys, contains('xl/worksheets/sheet2.xml'));
      final String libro = String.fromCharCodes(z['xl/workbook.xml']!);
      expect(libro, contains('name="Cuadre"'));
      expect(libro, contains('name="Movimientos"'));
      final List<List<String>> hoja = leerXlsx(bytes);
      expect(hoja.first, <String>['Persona', 'Números', 'Pagado', 'Cobrado', 'Debe', 'Se le debe']);
      final List<String> filaAna = hoja.firstWhere((List<String> f) => f.first == Gente.ana.nombre);
      expect(filaAna[2], '2000');
      expect(filaAna[3], '4000');
      expect(filaAna[4], '0');
      expect(filaAna[5], '0');
      expect(hoja.last, <String>['Total', '', '8000', '8000', '0', '0']);
    });

    test('la hoja de movimientos dice fecha, quién, qué, monto y comprobante', () {
      final List<List<String>> f = filasDeMovimientos(cuadreDe(chico(), hoy: febrero));
      expect(f.first, <String>['Fecha', 'Entrega', '¿Quién?', '¿Qué?', 'Monto', 'Estado', 'Comprobante']);
      expect(f.length, greaterThan(1));
      expect(f.skip(1).every((List<String> x) => x.length == 7), isTrue);
      expect(f.any((List<String> x) => x[6] == 'sí' && x[4].substring(1) == '1000'), isTrue);
    });
  });

  group('el archivo del cuadre (0.16.3)', () {
    test('los montos van como números y lo confirmado suma lo mismo que la pantalla', () {
      final Cuadre c = cuadreDe(oficina);
      final Uint8List bytes = cuadreXlsx(c);
      final String hojaCuadre = String.fromCharCodes(leerZip(bytes)['xl/worksheets/sheet1.xml']!);
      // Celdas numéricas: sin t="inlineStr" y con <v>.
      expect(hojaCuadre, contains('<v>'));
      final List<List<String>> cu = leerXlsx(bytes);
      final List<String> total = cu.firstWhere((List<String> f) => f.first == 'Total');
      expect(int.parse(total[2]), c.filas.fold(0, (int a, FilaCuadre f) => a + f.pagado));
      // Debe y Se le debe suman lo mismo (la suma de los saldos es cero).
      expect(total[4], total[5]);
      final List<List<String>> mov = filasDeMovimientos(c);
      int suma = 0;
      for (final List<String> x in mov.skip(1)) {
        final String monto = x[4].substring(1);
        final int entrega = int.parse(x[1].substring(1));
        const Set<String> dinero = <String>{'Cuota', 'Pago entre personas', 'Cuota cubierta', 'Ganancia'};
        if (x[5] == 'confirmado' && dinero.contains(x[3]) && entrega <= c.hastaEntrega + 1) {
          suma += int.parse(monto);
        }
      }
      expect(suma, int.parse(total[2]));
      // Darío no pagó el 30 nov: sale como atrasado.
      expect(mov.any((List<String> x) => x[5] == 'atrasado' && x[2].startsWith(Gente.dario.nombre)), isTrue);
    });
  });

  group('pantalla', () {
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

    testWidgets('quien organiza ve a todos, la línea de arriba y «Descargar el cuadre»',
        (WidgetTester tester) async {
      await abrir(tester, '/cuadre');
      expect(find.text('Cuadre del san'), findsOneWidget);
      expect(find.text('Faltan RD\$2,000 por cuadrar.'), findsOneWidget);
      expect(find.text('Debe RD\$2,000'), findsOneWidget);
      expect(find.text('Se le debe RD\$2,000'), findsOneWidget);
      expect(find.text(Gente.dario.nombre), findsOneWidget);
      expect(find.text('Descargar este cuadre (Excel)'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('quien solo participa ve «Mi cuadre» con su fila y sin descargar',
        (WidgetTester tester) async {
      rolesDePrueba = <String, Rol>{'oficina': Rol.participas};
      await abrir(tester, '/cuadre');
      expect(find.text('Mi cuadre'), findsOneWidget);
      expect(find.text(Gente.yokasta.nombre), findsOneWidget);
      expect(find.text(Gente.dario.nombre), findsNothing);
      expect(find.text('Descargar este cuadre (Excel)'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('al tocar una persona salen lo pagado, lo cobrado y los movimientos',
        (WidgetTester tester) async {
      await abrir(tester, '/cuadre');
      await tester.tap(find.text(Gente.dario.nombre));
      await tester.pumpAndSettle();
      expect(find.text('Ha pagado RD\$8,000 (confirmado)'), findsOneWidget);
      expect(find.text('Ha cobrado RD\$0 (confirmado)'), findsOneWidget);
      expect(find.text('Movimientos'), findsOneWidget);
      await cerrar(tester);
    });
  });
}
