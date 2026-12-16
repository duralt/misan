import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show montoPegado;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal;
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.20.1: lecturas nuevas del servidor (`mis_pagos_de_fecha`, `ver_salidas`, `cuenta_para_devolver`,
/// `lo_que_te_llega` y la invitación `por_salida`), con caída al comportamiento de antes.
void main() {
  const String codigo = 'aB3-dE5_gH7jK9mN';

  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> ir(WidgetTester tester, String ruta, Object? argumentos) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed(ruta, arguments: argumentos);
    await tester.pumpAndSettle();
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  Map<String, Object?> cuotaDeAna() => <String, Object?>{
        'san_id': 's-1', 'fecha_id': 'f-1', 'n': 1, 'fecha': '2030-01-15', 'miembro_id': 'm-2',
        'nombre': 'Ana Pérez', 'debe': 1000, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0,
        'cuota_propia': 1000, 'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0, //
      };

  ServidorFalso conCuota() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuotaDeAna()];
    return f;
  }

  Map<String, Object?> pagoDe(String para, String nombre, int monto, String estado, {String? cubiertaPor}) =>
      <String, Object?>{
        'para_miembro_id': para,
        'para_nombre': nombre,
        'monto': monto,
        'estado': estado,
        'via': 'directo',
        'cubierta_por': cubiertaPor,
      };

  testWidgets('pagar: una tarjeta por cada fila de mis_pagos_de_fecha, con SU monto', (WidgetTester tester) async {
    final ServidorFalso f = conCuota();
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      pagoDe('m-1', 'Berta Luna', 700, 'pendiente'),
      pagoDe('m-4', 'Dora Sosa', 300, 'enviado'),
    ];
    prepararReal(f);
    await abrir(tester);
    await ir(tester, '/pagar', const ArgumentosPagarReal('s-1', 'f-1'));
    expect(datosDe(f, 'mis_pagos_de_fecha'), <String, Object?>{'p_fecha': 'f-1'});
    expect(find.text('Para Berta Luna'), findsOneWidget);
    expect(find.text('Le mandas RD\$700'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('RD\$300 · Enviado · falta que Dora Sosa confirme'), findsOneWidget);
    expect(find.text('Ya pagué'), findsOneWidget);
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar así'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'enviar_pago'),
        <String, Object?>{'p_fecha': 'f-1', 'p_para_miembro': 'm-1', 'p_monto': 700, 'p_captura_path': null});
    expect(veces(f, 'enviar_pago'), 1);
    expect(veces(f, 'mis_pagos_de_fecha'), 2);
    await cerrar(tester);
  });

  testWidgets('pagar: una parte cubierta dice a quién pagarle y no ofrece pagar', (WidgetTester tester) async {
    final ServidorFalso f = conCuota();
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      pagoDe('m-1', 'Berta Luna', 1000, 'pendiente', cubiertaPor: 'Berta Luna'),
    ];
    prepararReal(f);
    await abrir(tester);
    await ir(tester, '/pagar', const ArgumentosPagarReal('s-1', 'f-1'));
    expect(find.text('Berta Luna cubrió esta cuota: págale a Berta Luna.'), findsOneWidget);
    expect(find.text('Ya pagué'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('pagar: si mis_pagos_de_fecha falla, mensaje y «Reintentar», sin tarjetas ni botón de pagar',
      (WidgetTester tester) async {
    final ServidorFalso f = conCuota();
    f.alLlamar = (String funcion, Map<String, Object?> _) {
      if (funcion == 'mis_pagos_de_fecha') throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
    };
    prepararReal(f);
    await abrir(tester);
    await ir(tester, '/pagar', const ArgumentosPagarReal('s-1', 'f-1'));
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.textContaining('Para '), findsNothing);
    expect(find.text('Ya pagué'), findsNothing);
    // Al reintentar el servidor no da filas y Ana debe: no se calcula nada en la app y no hay nada que reintentar.
    f.alLlamar = null;
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[];
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'mis_pagos_de_fecha'), 2);
    expect(find.text('Esta cuota todavía no se puede pagar desde aquí. Estamos en eso.'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(find.text('Ya pagué'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('pagar: sin filas y con la fecha al día, «No tienes nada que pagar en esta fecha.»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{...cuotaDeAna(), 'confirmado': 1000, 'al_dia': true},
    ];
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[];
    prepararReal(f);
    await abrir(tester);
    await ir(tester, '/pagar', const ArgumentosPagarReal('s-1', 'f-1'));
    expect(find.text('No tienes nada que pagar en esta fecha.'), findsOneWidget);
    expect(find.text('Ya pagué'), findsNothing);
    await cerrar(tester);
  });

  Map<String, Object?> vista() => <String, Object?>{
        'salida_id': 'x-1',
        'estado': 'por_devolver',
        'sale_miembro_id': 'm-4',
        'sale_nombre': 'Dora Sosa',
        'toma_miembro_id': 'm-2',
        'toma_nombre': 'Ana Pérez',
        'toma_es_organiza': false,
        'monto': 500,
        'devuelto': 0,
        'falta': 500,
        'pedida_por_organiza': false,
        'creada': '2030-01-02T10:00:00Z',
      };

  testWidgets('salidas: ver_salidas trae nombres y la cuenta; sin cuenta guardada, «Pregúntale…»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['ver_salidas'] = <Object?>[vista()];
    f.respuestasRpc['cuenta_para_devolver'] = <Object?>[];
    prepararReal(f);
    await abrir(tester);
    expect(datosDe(f, 'ver_salidas'), <String, Object?>{'p_san': 's-1'});
    expect(f.llamadas, isNot(contains('leer:salidas')));
    expect(find.text('Pedido de salida'), findsOneWidget);
    await ir(tester, '/salida', 'x-1');
    expect(find.text('Lo que puso: RD\$500 · devuelto RD\$0 · falta RD\$500'), findsOneWidget);
    expect(find.text('Le mandas RD\$500'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(veces(f, 'cuenta_de_salida'), 0);
    await tester.tap(find.text('Ver su cuenta'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'cuenta_para_devolver'), <String, Object?>{'p_salida': 'x-1'});
    expect(find.text('Pregúntale a Dora Sosa cómo quiere que le pagues.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('cuota cubierta: «Ver su cuenta» enseña la cuenta de quien cubrió', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['cubiertas'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'u-1', 'san_id': 's-1', 'fecha_id': 'f-1', 'deudor_miembro_id': 'm-2',
        'cubre_miembro_id': 'm-1', 'cobra_miembro_id': 'm-1', 'monto': 1000, 'estado': 'abierta', //
      },
    ];
    f.respuestasRpc['cuenta_para_devolver'] = <Object?>[
      <String, Object?>{'banco': 'Banco Uno', 'tipo': 'ahorro', 'numero': '7700011122', 'titular': 'Berta Luna'},
    ];
    prepararReal(f);
    await abrir(tester, '/pagos');
    await tester.tap(find.text('Ver su cuenta'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'cuenta_para_devolver'), <String, Object?>{'p_cubierta': 'u-1'});
    expect(find.textContaining('Cuenta 7700011122'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Cobros: lo recibido y por confirmar salen de lo_que_te_llega', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 1000, 'cuota_propia': 1000, 'ganancia': 0, 'neto': 0, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 500, 'por_confirmar': 250, //
      },
    ];
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    expect(datosDe(f, 'lo_que_te_llega'), <String, Object?>{'p_fecha': 'f-2', 'p_miembro': 'm-2'});
    expect(find.text(montoPegado('Te han llegado RD\$500 de RD\$0')), findsOneWidget);
    expect(find.text('Ver el detalle ›'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('la invitación por_salida dice de quién es el número', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San del colmado', 'modalidad': 'por_numeros', 'frecuencia': 'mensual', 'cuota': 1000,
        'cupo': 4, 'organizadora': 'Berta L.', 'lugares_libres': 0, 'medios': false, 'ganancia_pct': 0,
        'ganancia_por_numero': 0, 'orden': 'sorteo_app', 'dias': <int>[15], 'primera_fecha': '2030-01-15',
        'numeros_por_fecha': 2, 'tope_por_persona': 2, 'entran_solos': false, 'para_nombre': 'Elsa Mora',
        'numeros': 1, 'personal': true, 'por_salida': true, 'sale_nombre': 'Dora Sosa', //
      },
    ];
    prepararReal(f);
    await abrir(tester, '/u/$codigo');
    expect(find.text('Te proponen tomar el número de Dora Sosa en'), findsOneWidget);
    expect(find.text('Aceptar'), findsOneWidget);
    await cerrar(tester);
  });

  Map<String, Object?> invitacionPorSalida() => <String, Object?>{
        'nombre': 'San del colmado', 'modalidad': 'por_numeros', 'frecuencia': 'mensual', 'cuota': 1000,
        'cupo': 4, 'organizadora': 'Berta L.', 'lugares_libres': 0, 'medios': false, 'ganancia_pct': 0,
        'ganancia_por_numero': 0, 'orden': 'sorteo_app', 'dias': <int>[15], 'primera_fecha': '2030-01-15',
        'numeros_por_fecha': 2, 'tope_por_persona': 2, 'entran_solos': false, 'para_nombre': 'Elsa Mora',
        'numeros': 1, 'personal': true, 'por_salida': true, 'sale_nombre': 'Dora Sosa', //
      };


  testWidgets('invitación por_salida: «Aceptar» llama aceptar_invitacion con el código', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: 'Elsa', apellido: 'Mora');
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionPorSalida()];
    prepararReal(f);
    await abrir(tester, '/u/$codigo');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_invitacion'), 1);
    expect(datosDe(f, 'aceptar_invitacion'), <String, Object?>{'p_codigo': codigo});
    await cerrar(tester);
  });

  testWidgets('invitación por_salida: «No voy» llama rechazar_invitacion con el código', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionPorSalida()];
    prepararReal(f);
    await abrir(tester, '/u/$codigo');
    await tester.tap(find.text('No voy'));
    await tester.pumpAndSettle();
    // 0.35.4: «No voy» pide confirmar antes de llamar al servidor.
    await tester.tap(find.text('Sí, no voy'));
    await tester.pumpAndSettle();
    expect(veces(f, 'rechazar_invitacion'), 1);
    expect(datosDe(f, 'rechazar_invitacion'), <String, Object?>{'p_codigo': codigo});
    await cerrar(tester);
  });
}
