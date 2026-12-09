import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal;
import 'package:misan/real/recibo.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.23.0: recibo de un pago confirmado, para mandarlo por WhatsApp. Siempre con Inicio debajo.
void main() {
  const String idCuota = 'ab12cd34-0000-4000-8000-000000000001';
  final String confirmadoEl = DateTime(2030, 1, 10, 15, 5).toUtc().toIso8601String();

  Map<String, Object?> pago(String id, String estado,
          {String de = 'm-2', String para = 'm-1', String fecha = 'f-1', int monto = 1000, String tipo = 'cuota',
          String? revisado, String? anotadoPor}) =>
      <String, Object?>{
        'id': id,
        'fecha_id': fecha,
        'de_miembro_id': de,
        'para_miembro_id': para,
        'tipo': tipo,
        'monto': monto,
        'estado': estado,
        'captura_path': null,
        'enviado': '2030-01-10T09:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
        'revisado': revisado,
        'anotado_por': anotadoPor,
      };

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<ServidorFalso> conPagos(List<Map<String, Object?>> pagos) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['pagos'] = pagos;
    prepararReal(f);
    await sanesReales.cargar();
    return f;
  }

  test('el texto del recibo de una cuota, línea por línea', () async {
    await conPagos(<Map<String, Object?>>[pago(idCuota, 'confirmado', revisado: confirmadoEl)]);
    final Recibo r = reciboDe(idCuota)!;
    expect(r.numero, 'AB12CD34');
    expect(r.texto, 'Recibo MiSan N.º AB12CD34\n'
        'San: San de ejemplo\n'
        'Ana Pérez le pagó RD\$1,000 a Berta Luna\n'
        'Cuota del martes 15 de enero de 2030\n'
        'Confirmado el 10 ene 2030 a las 3:05 p. m.');
    expect(r.lineaDeQuien, 'Confirmado el 10 ene 2030 a las 3:05 p. m. por Berta Luna');
  });

  test('el texto del recibo de una comisión', () async {
    await conPagos(<Map<String, Object?>>[
      pago('cd34ef56-0000', 'confirmado', de: 'm-2', para: 'm-1', fecha: 'f-2', monto: 250, tipo: 'ganancia', revisado: confirmadoEl),
    ]);
    expect(reciboDe('cd34ef56-0000')!.texto, 'Recibo MiSan N.º CD34EF56\n'
        'San: San de ejemplo\n'
        'Ana Pérez le pagó RD\$250 a Berta Luna\n'
        'Comisión del cobro del viernes 15 de febrero de 2030\n'
        'Confirmado el 10 ene 2030 a las 3:05 p. m.');
  });

  test('un pago viejo sin hora dice solo «Confirmado»', () async {
    await conPagos(<Map<String, Object?>>[pago(idCuota, 'confirmado')]);
    expect(reciboDe(idCuota)!.texto.split('\n').last, 'Confirmado');
  });

  test('enviado, no llegó o rechazado no tienen recibo', () async {
    await conPagos(<Map<String, Object?>>[
      pago('g-1', 'enviado'),
      pago('g-2', 'no_llego', fecha: 'f-2'),
      pago('g-3', 'rechazado', de: 'm-4', para: 'm-1'),
    ]);
    expect(reciboDe('g-1'), isNull);
    expect(reciboDe('g-2'), isNull);
    expect(reciboDe('g-3'), isNull);
  });

  test('quien no es parte del pago ni organiza no lo ve', () async {
    // Dora le paga a Carlos: Ana (la persona de la sesión) no es parte ni organiza.
    await conPagos(<Map<String, Object?>>[pago('g-4', 'confirmado', de: 'm-4', para: 'm-3', fecha: 'f-2', revisado: confirmadoEl)]);
    expect(reciboDe('g-4'), isNull);
  });

  testWidgets('en «Pagar», mi pago confirmado trae «Ver recibo»; enviar abre un solo enlace de WhatsApp',
      (tester) async {
    enlacesAbiertos.clear();
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      <String, Object?>{
        'para_miembro_id': 'm-1', 'para_nombre': 'Berta Luna', 'monto': 1000, 'estado': 'confirmado',
        'via': 'directo', 'cubierta_por': null,
      },
    ];
    f.tablas['pagos'] = <Map<String, Object?>>[pago(idCuota, 'confirmado', revisado: confirmadoEl)];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-1', 'fecha_id': 'f-1', 'n': 1, 'fecha': '2030-01-15', 'miembro_id': 'm-2', 'nombre': 'Ana Pérez',
        'debe': 1000, 'enviado': 0, 'confirmado': 1000, 'al_dia': true, 'bruto': 0, 'cuota_propia': 0,
        'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
      },
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/pagar', arguments: const ArgumentosPagarReal('s-1', 'f-1'));
    await tester.pumpAndSettle();
    expect(find.text('Ver recibo'), findsOneWidget);
    await tester.tap(find.text('Ver recibo'));
    await tester.pumpAndSettle();
    expect(find.text('Recibo N.º AB12CD34'), findsOneWidget);
    expect(find.text('Ana Pérez le pagó RD\$1,000 a Berta Luna'), findsOneWidget);
    expect(find.text('Cuota del martes 15 de enero de 2030'), findsOneWidget);
    expect(find.text('MiSan no mueve dinero. Este recibo deja constancia de que Berta Luna confirmó que le llegó.'),
        findsOneWidget);
    final Finder boton = find.ancestor(of: find.text('Enviar por WhatsApp'), matching: find.bySubtype<FilledButton>());
    final VoidCallback alTocar = tester.widget<FilledButton>(boton).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.length, 1);
    expect(enlacesAbiertos.single, startsWith('https://wa.me/?text='));
    expect(Uri.parse(enlacesAbiertos.single).queryParameters['text'], reciboDe(idCuota)!.texto);
    await cerrar(tester);
  });

  testWidgets('con el pago enviado no hay «Ver recibo»', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      <String, Object?>{
        'para_miembro_id': 'm-1', 'para_nombre': 'Berta Luna', 'monto': 1000, 'estado': 'enviado',
        'via': 'directo', 'cubierta_por': null,
      },
    ];
    f.tablas['pagos'] = <Map<String, Object?>>[pago(idCuota, 'enviado')];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/pagar', arguments: const ArgumentosPagarReal('s-1', 'f-1'));
    await tester.pumpAndSettle();
    expect(find.text('Ver recibo'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('al confirmar un pago sale el aviso «Enviar recibo» y abre el recibo', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    // Dora le envió RD$500 a Ana (cobra en febrero).
    f.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'enviado', de: 'm-4', para: 'm-2', fecha: 'f-2', monto: 500)];
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'revisar_pago') {
        f.tablas['pagos'] = <Map<String, Object?>>[
          pago('g-1', 'confirmado', de: 'm-4', para: 'm-2', fecha: 'f-2', monto: 500, revisado: confirmadoEl),
        ];
      }
    };
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/validar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmado'), findsOneWidget);
    await tester.tap(find.text('Enviar recibo'));
    await tester.pumpAndSettle();
    expect(find.text('Recibo N.º G-1'), findsOneWidget);
    expect(find.text('Dora Sosa le pagó RD\$500 a Ana Pérez'), findsOneWidget);
    await cerrar(tester);
  });
}
