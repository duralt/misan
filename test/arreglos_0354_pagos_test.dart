import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/pagos_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.35.4: con pagos parciales, Pagos dice lo que falta (como Inicio), y la hora de envío de un pago se lee en la
/// hora local. Datos inventados.
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// «2026-12-15» para el día de ayer.
  String ayer() {
    final DateTime a = DateTime.now().subtract(const Duration(days: 1));
    return '${a.year}-${a.month.toString().padLeft(2, '0')}-${a.day.toString().padLeft(2, '0')}';
  }

  /// Ana (m-2) lleva 2 números en una fecha de ayer: debe RD$2,000, y RD$1,000 ya se los confirmaron.
  ServidorFalso conPagoParcial() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-2', 's-1', 2, '2030-02-15'),
      filaFecha('f-1', 's-1', 1, ayer()),
    ];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-1',
        'fecha_id': 'f-1',
        'n': 1,
        'fecha': ayer(),
        'miembro_id': 'm-2',
        'nombre': 'Ana Pérez',
        'debe': 2000,
        'enviado': 0,
        'confirmado': 1000,
        'al_dia': false,
        'bruto': 0,
        'cuota_propia': 0,
        'ganancia': 0,
        'neto': 0,
        'cubierto': 0,
        'debe_a_quien_cubrio': 0,
      },
    ];
    // Lo que falta: un pago de RD$1,000 a Berta.
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      <String, Object?>{
        'para_miembro_id': 'm-1',
        'para_nombre': 'Berta Luna',
        'monto': 1000,
        'estado': 'pendiente',
        'via': 'directo',
        'cubierta_por': null,
      },
    ];
    return f;
  }

  testWidgets('A6: con RD\$1,000 de RD\$2,000 confirmados, «Atrasada» y «Te toca pagar» dicen RD\$1,000',
      (WidgetTester tester) async {
    final ServidorFalso f = conPagoParcial();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/pagos');
    expect(find.text('Atrasada'), findsOneWidget);
    expect(find.text(' · RD\$1,000'), findsOneWidget);
    expect(find.text(' · RD\$2,000'), findsNothing);
    // La cuota atrasada va primero («Para ahora»).
    await tester.tap(find.text('San de ejemplo').first);
    await tester.pumpAndSettle();
    expect(find.text('Te toca pagar RD\$1,000'), findsOneWidget);
    expect(find.text('Te toca pagar RD\$2,000'), findsNothing);
    await cerrar(tester);
  });

  test('A7: la hora de envío de un pago se pasa a la hora local (el mismo instante)', () {
    final PagoReal p = PagoReal.deFila(<String, Object?>{
      'id': 'g-1',
      'fecha_id': 'f-1',
      'de_miembro_id': 'm-4',
      'para_miembro_id': 'm-2',
      'tipo': 'ganancia',
      'monto': 750,
      'estado': 'enviado',
      'captura_path': null,
      'enviado': '2026-12-17T01:10:00+00:00',
      'cubierta_id': null,
      'salida_id': null,
    });
    expect(p.enviado, isNotNull);
    expect(p.enviado!.isUtc, isFalse);
    expect(p.enviado!.isAtSameMomentAs(DateTime.utc(2026, 12, 17, 1, 10)), isTrue);
    // El texto crudo (el que se manda de vuelta al servidor) no cambia.
    expect(p.enviadoTexto, '2026-12-17T01:10:00+00:00');
  });
}
