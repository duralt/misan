import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/comprobante_real.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal;
import 'package:misan/real/pagos_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.21.1: cuotas ya enviadas, título de «Pagar mi cuota», «Ver comprobante» al volver y borradores repetidos.
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Map<String, Object?> cuota({int enviado = 0, int confirmado = 0, bool alDia = false}) => <String, Object?>{
        'san_id': 's-1',
        'fecha_id': 'f-1',
        'n': 1,
        'fecha': '2030-01-15',
        'miembro_id': 'm-2',
        'nombre': 'Ana Pérez',
        'debe': 1000,
        'enviado': enviado,
        'confirmado': confirmado,
        'al_dia': alDia,
        'bruto': 0,
        'cuota_propia': 0,
        'ganancia': 0,
        'neto': 0,
        'cubierto': 0,
        'debe_a_quien_cubrio': 0,
      };

  Map<String, Object?> pagoEnviado({String? captura}) => <String, Object?>{
        'id': 'g-1',
        'fecha_id': 'f-1',
        'de_miembro_id': 'm-2',
        'para_miembro_id': 'm-1',
        'tipo': 'cuota',
        'monto': 1000,
        'estado': 'enviado',
        'captura_path': captura,
        'enviado': '2030-01-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      };

  ServidorFalso conEnviada({String? captura}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuota(enviado: 1000)];
    f.tablas['pagos'] = <Map<String, Object?>>[pagoEnviado(captura: captura)];
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      <String, Object?>{
        'para_miembro_id': 'm-1',
        'para_nombre': 'Berta Luna',
        'monto': 1000,
        'estado': 'enviado',
        'via': 'directo',
        'cubierta_por': null,
      },
    ];
    return f;
  }

  tearDown(() => enlaceDeComprobanteVer = enlaceDeComprobante);

  testWidgets('una cuota enviada no cuenta como por pagar en Inicio; en Pagos dice quién falta que confirme',
      (WidgetTester tester) async {
    final ServidorFalso f = conEnviada();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.textContaining('cuota por pagar'), findsNothing);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enviado · falta que confirme Berta Luna'), findsOneWidget);
    expect(find.textContaining('Atrasada'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('una cuota confirmada no sale como por pagar', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuota(confirmado: 1000, alDia: true)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.textContaining('por pagar'), findsNothing);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cuota del'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«Pagar mi cuota»: título con la cuota enviada, y «Ver comprobante» al volver a entrar',
      (WidgetTester tester) async {
    final ServidorFalso f = conEnviada(captura: 'p-1/comprobante.jpg');
    prepararReal(f);
    telefonoReal(tester);
    final List<String> pedidos = <String>[];
    enlaceDeComprobanteVer = (String ruta) async {
      pedidos.add(ruta);
      return 'https://ejemplo.invalid/$ruta';
    };
    await abrir(tester, '/pagos');
    await tester.tap(find.textContaining('San de ejemplo').first); // F23: la fila lleva la fecha de título y el san debajo
    await tester.pumpAndSettle();
    expect(find.text('Enviado RD\$1,000 · falta que confirmen'), findsOneWidget);
    expect(find.textContaining('Te toca pagar'), findsNothing);
    await tester.tap(find.text('Ver comprobante'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(pedidos, <String>['p-1/comprobante.jpg']);
    await cerrar(tester);
  });

  testWidgets('«Pagar mi cuota» con todo confirmado dice «Cuota pagada»', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuota(confirmado: 1000, alDia: true)];
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed('/pagar', arguments: const ArgumentosPagarReal('s-1', 'f-1'));
    await tester.pumpAndSettle();
    expect(find.text('Cuota pagada · RD\$1,000'), findsOneWidget);
    expect(find.textContaining('Te toca pagar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('un borrador de un san que ya está en la lista no sale aparte en Inicio', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_borradores'] = <Object?>[
      <String, Object?>{'id': 'b-1', 'nombre': 'San de ejemplo', 'tocado': '2030-01-01T10:00:00Z', 'san_id': 's-1'},
      <String, Object?>{'id': 'b-2', 'nombre': 'Otro san', 'tocado': '2030-01-01T10:00:00Z'},
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.text('Otro san'), findsOneWidget);
    // Solo sale el san de la lista, no también su borrador.
    expect(find.text('San de ejemplo'), findsOneWidget);
    await cerrar(tester);
  });
}
