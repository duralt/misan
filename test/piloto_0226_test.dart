import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/moneda.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/avisos_real.dart';
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/real/detalle_cobro.dart';
import 'package:misan/real/mensajes.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.6: la hoja «Detalle de tu cobro» sirve para actuar (recordar, confirmar, ver comprobantes).
void main() {
  Map<String, Object?> fila(String id, String nombre, int monto, String estado, [Map<String, Object?> mas = const <String, Object?>{}]) =>
      <String, Object?>{
        'de_miembro_id': id, 'de_nombre': nombre, 'monto': monto, 'estado': estado, 'cuando': null, 'sin_app': false,
        ...mas,
      };

  Future<ServidorFalso> abrirHoja(WidgetTester tester, List<Object?> filas) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 0, 'neto': 2000, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    f.respuestasRpc['detalle_de_cobro'] = filas;
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String fn) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == fn).length;

  test('la fila lee los datos nuevos del servidor y sin ellos queda como antes', () {
    final FilaDetalleCobro? n = FilaDetalleCobro.deFila(fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{
      'puede_recordar': true, 'porque_no': null, 'telefono': '8095550101', 'pago_id': 'g-1', 'puedo_revisar': true,
      'repetido': true, 'repetido_donde': 'cuota del 3 dic', 'captura_path': 'p/x.jpg',
    }));
    expect(n!.puedeRecordar, isTrue);
    expect(n.telefono, '8095550101');
    expect(n.puedoRevisar, isTrue);
    expect(n.repetidoDonde, 'cuota del 3 dic');
    final FilaDetalleCobro? v = FilaDetalleCobro.deFila(fila('m-4', 'Beto R.', 1000, 'falta'));
    expect(v!.puedeRecordar, isFalse);
    expect(v.puedoRevisar, isNull);
    expect(v.pagoId, isNull);
  });

  test('mensaje de WhatsApp y destino del aviso «recordatorio»', () {
    expect(mensajeDeRecordatorio(nombre: 'Doña Tita', monto: 1000, san: 'Robots', dia: '3 dic', moneda: Moneda.dop),
        'Hola, Doña Tita. Te recuerdo tu cuota de RD\$1,000 del san Robots (fecha 3 dic).');
    final AvisoReal a = AvisoReal(id: 'a', tipo: 'recordatorio', texto: 'x', sanId: 's-1', leida: false, creada: DateTime(2030), fechaId: 'f-2');
    expect(destinoDeAviso(a, sanEsMio: true)!.ruta, '/pagar');
    expect(destinoDeAviso(a, sanEsMio: true)!.argumentos, isNotNull);
  });

  testWidgets('falta con puede_recordar: «Recordarle» llama una vez y la fila dice «Le recordaste hoy»', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': true}),
    ]);
    f.respuestasRpc['recordar_pago'] = 'aviso';
    await tester.tap(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar recordatorio'));
    await tester.pumpAndSettle();
    expect(veces(f, 'recordar_pago'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'recordar_pago').$2,
        <String, Object?>{'p_fecha': 'f-2', 'p_de_miembro': 'm-4'});
    expect(find.text('Le recordaste hoy'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin la app: avisa y ofrece WhatsApp si hay teléfono', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Doña Tita', 1000, 'falta', <String, Object?>{'puede_recordar': true, 'telefono': '8095550101'}),
    ]);
    f.respuestasRpc['recordar_pago'] = 'sin_app';
    await tester.tap(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar recordatorio'));
    await tester.pumpAndSettle();
    expect(find.text('Doña Tita no tiene la app.'), findsOneWidget);
    expect(find.text('Escribirle por WhatsApp'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('si no se puede recordar: el porqué tal cual y no se ofrece «Recordarle»', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{
        'puede_recordar': false,
        'porque_no': 'Beto R. todavía tiene 1 día de gracia (hasta el 19 dic): aún no se le puede enviar recordatorio.',
        'ultimo_recordatorio': DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String(),
      }),
    ]);
    expect(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')), findsNothing);
    expect(find.text('Beto R. todavía tiene 1 día de gracia (hasta el 19 dic): aún no se le puede enviar recordatorio.'), findsOneWidget);
    expect(find.textContaining('Último recordatorio:'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('un error del servidor al recordar se ve tal cual', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': true}),
    ]);
    f.alLlamar = (String fn, Map<String, Object?> _) {
      if (fn == 'recordar_pago') throw ErrorDeServidor('Ya le recordaste hoy a Beto R.');
    };
    await tester.tap(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar recordatorio'));
    await tester.pumpAndSettle();
    expect(find.text('Ya le recordaste hoy a Beto R.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('por confirmar con puedo_revisar: «Me llegó» llama revisar_pago una vez y relee la hoja', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-3', 'Luz M.', 500, 'por_confirmar', <String, Object?>{'pago_id': 'g-9', 'puedo_revisar': true}),
    ]);
    final int antes = veces(f, 'detalle_de_cobro');
    expect(find.text('Sin comprobante'), findsOneWidget);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'revisar_pago').$2['p_pago'], 'g-9');
    expect(veces(f, 'detalle_de_cobro'), antes + 1);
    await cerrar(tester);
  });

  testWidgets('por confirmar sin permiso: «Falta que lo confirme …» y sin botones', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-3', 'Luz M.', 500, 'por_confirmar', <String, Object?>{'pago_id': 'g-9', 'puedo_revisar': false}),
    ]);
    expect(find.text('Falta que lo confirme Ana P.'), findsOneWidget);
    expect(find.text('Me llegó'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('confirmado con comprobante: «Ver comprobante»', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-1', 'Berta L.', 1000, 'confirmado', <String, Object?>{'captura_path': 'p/c.jpg', 'cuando': '2030-02-10T10:00:00Z'}),
    ]);
    expect(find.text('Ver comprobante'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('H3: con el san formándose la hoja del cobro no enseña RD\$0 ni «La cuenta»', (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']!.first['estado'] = 'formando';
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[];
    f.respuestasRpc['detalle_de_cobro'] = <Object?>[];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver el detalle ›').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cobras RD\$'), findsWidgets);
    expect(find.text('Quién te paga y cuánto sale cuando empiece el san.'), findsOneWidget);
    expect(find.text('La cuenta'), findsNothing);
    expect(find.textContaining('RD\$0'), findsNothing);
    await cerrar(tester);
  });
}
