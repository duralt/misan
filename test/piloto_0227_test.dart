import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/moneda.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/detalle_cobro.dart';
import 'package:misan/real/pagos_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.7: la comisión de quien organiza se ve y se controla.
void main() {
  group('textos del bloque «La comisión»', () {
    List<String> t(EstadoComision e, {bool propio = true, DateTime? env, DateTime? conf}) =>
        textosDeComision(
            estado: e,
            propio: propio,
            organiza: 'Ana R.',
            cobrador: 'Caro R.',
            monto: 'RD\$150',
            fecha: DateTime(2030, 1, 6),
            enviada: env,
            confirmada: conf);

    test('mi cobro, los cinco estados', () {
      expect(t(EstadoComision.noLlega), <String>['Comisión de Ana R.: RD\$150', 'Se la envías cuando llegue tu cobro, desde el 6 ene.']);
      expect(t(EstadoComision.pendiente), <String>['Te falta mandarle RD\$150 de comisión a Ana R.']);
      expect(t(EstadoComision.enviada, env: DateTime(2030, 1, 6)),
          <String>['Comisión enviada el 6 ene', 'Falta que Ana R. confirme que le llegó.']);
      expect(t(EstadoComision.confirmada, conf: DateTime(2030, 1, 7)),
          <String>['Comisión entregada', 'Ana R. confirmó el 7 ene que le llegó RD\$150.']);
      expect(t(EstadoComision.noLlego), <String>['Ana R. dice que no le llegó la comisión.']);
    });

    test('tercera persona (quien organiza mira el cobro de otra persona)', () {
      expect(t(EstadoComision.pendiente, propio: false), <String>['A Caro R. le falta enviarte RD\$150 de comisión.']);
      expect(t(EstadoComision.enviada, propio: false, env: DateTime(2030, 1, 6)),
          <String>['Comisión enviada el 6 ene', 'Caro R. te la envió el 6 ene: confírmala en Confirmar pagos.']);
      expect(t(EstadoComision.confirmada, propio: false, conf: DateTime(2030, 1, 7)),
          <String>['Comisión entregada', 'Confirmaste el 7 ene que te llegó RD\$150.']);
    });
  });

  test('estado de la comisión según la fecha y el pago', () {
    final DateTime hoy = DateTime(2030, 2, 1);
    PagoReal p(String e) => PagoReal(id: 'g', fechaId: 'f', de: 'a', para: 'b', tipo: 'ganancia', monto: 1, estado: e);
    expect(estadoDeComision(fecha: DateTime(2030, 3, 1), hoy: hoy), EstadoComision.noLlega);
    expect(estadoDeComision(fecha: DateTime(2030, 1, 1), hoy: hoy), EstadoComision.pendiente);
    expect(estadoDeComision(fecha: DateTime(2030, 1, 1), hoy: hoy, pago: p('enviado')), EstadoComision.enviada);
    expect(estadoDeComision(fecha: DateTime(2030, 1, 1), hoy: hoy, pago: p('confirmado')), EstadoComision.confirmada);
    expect(estadoDeComision(fecha: DateTime(2030, 1, 1), hoy: hoy, pago: p('no_llego')), EstadoComision.noLlego);
  });

  test('«Tu comisión» con 0, parte y todo entregado', () {
    expect(
        textoTuComision(
            total: 3000, entregado: 0, vencido: 1500, porCobro: 750, fechasVencidas: <String>['26 nov', '3 dic'], moneda: Moneda.dop),
        'Tu comisión: RD\$3,000 en el san (RD\$750 por cobro). Todavía no te han mandado nada. '
        'Ya vencieron RD\$1,500 (cobros del 26 nov y 3 dic). Faltan RD\$1,500 por venir.');
    expect(textoTuComision(total: 900, entregado: 300, vencido: 300, porCobro: 300, fechasVencidas: <String>['6 dic'], moneda: Moneda.dop),
        'Tu comisión: RD\$900 en el san (RD\$300 por cobro). Te han mandado RD\$300. '
        'Ya vencieron RD\$300 (cobro del 6 dic). Faltan RD\$600 por venir.');
    expect(textoTuComision(total: 900, entregado: 0, vencido: 0, moneda: Moneda.dop),
        'Tu comisión: RD\$900 en el san. Todavía no te han mandado nada. Todavía no vence ningún cobro. Faltan RD\$900 por venir.');
    // F7 (0.41.0): si ya pasó alguna fecha sin comisión, no dice «Todavía no vence ningún cobro»; nunca «RD\$0».
    expect(textoTuComision(total: 900, entregado: 0, vencido: 0, pasoAlguna: true, moneda: Moneda.dop), isNot(contains('RD\$0')));
    expect(textoComisionAlEntregar(pct: 5, porEntrega: 300, moneda: Moneda.dop), 'Tu comisión: 5 % de cada entrega (RD\$300). La descuentas al entregar.');
    expect(textoTuComision(total: 900, entregado: 900, vencido: 900, fechasVencidas: <String>['1 ene', '2 feb', '3 mar'], moneda: Moneda.dop),
        'Tu comisión: RD\$900 en el san. Te han mandado RD\$900. Ya vencieron RD\$900 (cobros del 1 ene, 2 feb y 3 mar).');
  });

  test('ningún texto visible de las pantallas dice «ganancia»', () {
    final RegExp literal = RegExp(r"'([^'\\]|\\.)*'");
    final List<String> malos = <String>[];
    for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final List<String> lineas = e.readAsLinesSync();
      for (int i = 0; i < lineas.length; i++) {
        final String l = lineas[i].trimLeft();
        if (l.startsWith('//')) continue;
        // Lo que va dentro de ${...} es código, no texto.
        final String limpia = lineas[i].replaceAll(RegExp(r'\$\{[^}]*\}'), '');
        for (final RegExpMatch m in literal.allMatches(limpia)) {
          final String s = m.group(0)!;
          // Lo interno (tipo, columnas, llaves de mapas) no se ve.
          final String sinInterpolar = s.replaceAll(RegExp(r'\$\{[^}]*\}'), '').replaceAll(RegExp(r'\$\w+'), '');
          if (RegExp(r'ganancia', caseSensitive: false).hasMatch(sinInterpolar) &&
              sinInterpolar.contains(' ')) {
            malos.add('${e.path}:${i + 1}: $s');
          }
        }
      }
    }
    expect(malos, isEmpty);
  });

  // ---------- en pantalla ----------

  Map<String, Object?> cuotaCon(String fecha, String fechaId, int n, String miembro, String nombre, int gan) =>
      <String, Object?>{
        'san_id': 's-1', 'fecha_id': fechaId, 'n': n, 'fecha': fecha, 'miembro_id': miembro, 'nombre': nombre,
        'debe': 0, 'enviado': 0, 'confirmado': 0, 'al_dia': true, 'bruto': 3000, 'cuota_propia': 1000,
        'ganancia': gan, 'neto': 3000 - 1000 - gan, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
      };

  Future<ServidorFalso> abrirHoja(WidgetTester tester, {required String fecha, List<Map<String, Object?>> pagos = const <Map<String, Object?>>[]}) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuotaCon(fecha, 'f-2', 2, 'm-2', 'Ana Pérez', 150)];
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-2', 's-1', 2, fecha),
      filaFecha('f-1', 's-1', 1, '2019-01-15'),
    ];
    f.tablas['pagos'] = pagos;
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 150, 'neto': 1850, 'n': 2, 'fecha': fecha,
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    f.respuestasRpc['detalle_de_cobro'] = <Object?>[];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  testWidgets('fecha que no llega: la hoja dice cuándo se envía y no trae botón', (tester) async {
    await abrirHoja(tester, fecha: '2030-02-15');
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    expect(find.text('La comisión'), findsOneWidget);
    expect(find.textContaining('Se la envías cuando llegue tu cobro, desde el'), findsOneWidget);
    expect(find.text('Ya se la envié'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('fecha que llegó sin enviar: «pendiente de enviar» con botón que llama una vez', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, fecha: '2020-02-15');
    expect(find.textContaining('Le debes'), findsOneWidget);
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Te falta mandarle'), findsOneWidget);
    await tester.tap(find.textContaining('Ya le mandé los'));
    await tester.pumpAndSettle();
    expect(f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'enviar_ganancia').length, 1);
    await cerrar(tester);
  });

  testWidgets('sin comisión no sale el bloque', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, fecha: '2020-02-15');
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuotaCon('2020-02-15', 'f-2', 2, 'm-2', 'Ana Pérez', 0)];
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-2', 's-1', 2, '2020-02-15'),
      filaFecha('f-1', 's-1', 1, '2019-01-15'),
    ];
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 0, 'neto': 2000, 'n': 2, 'fecha': '2020-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    expect(find.text('La comisión'), findsNothing);
    await cerrar(tester);
  });
}
