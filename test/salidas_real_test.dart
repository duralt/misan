import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos.dart' show ArchivoElegido, elegirComprobante;
import 'package:misan/main.dart';
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/grupo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.19.2: salir a mitad (`pedir_salida`, `tomar_numero`, `responder_salida`, `cuenta_de_salida`,
/// `pagar_devolucion`, `revisar_pago` y `cancelar_salida`).
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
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

  Map<String, Object?> salida(String miembro, String estado, {String? toma, String pedidaPor = 'p-1'}) =>
      <String, Object?>{
        'id': 'x-1',
        'san_id': 's-1',
        'miembro_id': miembro,
        'pedida_por': pedidaPor,
        'toma_miembro_id': toma,
        'estado': estado,
      };

  /// El san de ejemplo andando. Si [anaOrganiza], organiza Ana (la sesión): cobra el 15 feb.
  ServidorFalso conSan({bool anaOrganiza = false}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    if (anaOrganiza) {
      f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1');
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2),
        filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 0.5, estado: 'invitado'),
        filaMiembro('m-4', 's-1', 'p-4', 'Dora Sosa', 0.5),
      ];
    }
    f.respuestasRpc['cuenta_de_salida'] = <Object?>[
      <String, Object?>{'monto': 2000, 'devuelto': 0, 'falta': 2000},
    ];
    return f;
  }

  tearDown(() => elegirComprobanteReal = elegirComprobante);

  testWidgets('pedir salir desde el menú del san llama pedir_salida una vez', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.respuestasRpc['pedir_salida'] = 'x-1';
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Cuadre del san'), findsNothing);
    expect(find.text('Mi cuadre'), findsOneWidget);
    await tester.tap(find.text('Pedir salir del san'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Pedir salir'));
    await tester.pumpAndSettle();
    expect(veces(f, 'pedir_salida'), 1);
    expect(datosDe(f, 'pedir_salida'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Pediste salir. Falta quien organiza.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('si el servidor no deja salir, se ve su mensaje', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir salir del san'));
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor('Ya cobraste: no puedes salir. Sigues pagando tus cuotas.'));
    await tester.tap(find.widgetWithText(FilledButton, 'Pedir salir'));
    await tester.pumpAndSettle();
    expect(find.text('Ya cobraste: no puedes salir. Sigues pagando tus cuotas.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('quien organiza saca a alguien desde Miembros y llega al pedido de salida', (WidgetTester tester) async {
    final ServidorFalso f = conSan(anaOrganiza: true);
    f.respuestasRpc['pedir_salida'] = 'x-1';
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'pedir_salida') f.tablas['salidas'] = <Map<String, Object?>>[salida('m-4', 'buscando')];
    };
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    final Finder dora = find.ancestor(of: find.text('Dora Sosa'), matching: find.byType(Fila));
    final Finder menu = find.descendant(of: dora, matching: find.byTooltip('Más opciones de Dora S.'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sacar del san').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sacar del san'));
    await tester.pumpAndSettle();
    expect(veces(f, 'pedir_salida'), 1);
    expect(datosDe(f, 'pedir_salida'), <String, Object?>{'p_san': 's-1', 'p_miembro': 'm-4'});
    expect(find.text('Pedido de salida'), findsOneWidget);
    expect(find.text('Lo tomo yo'), findsOneWidget);
    expect(datosDe(f, 'cuenta_de_salida'), <String, Object?>{'p_salida': 'x-1'});
    await cerrar(tester);
  });

  testWidgets('«Lo tomo yo» avisa si cobra en dos fechas y llama tomar_numero solo con la salida',
      (WidgetTester tester) async {
    final ServidorFalso f = conSan(anaOrganiza: true);
    // Sale Berta (cobra el 15 ene); Ana organiza y cobra el 15 feb.
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-1', 'buscando')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    expect(find.text('Lo que puso: RD\$2,000 · devuelto RD\$0 · falta RD\$2,000'), findsOneWidget);
    await tester.tap(find.text('Lo tomo yo'));
    await tester.pumpAndSettle();
    expect(
        find.text('Vas a cobrar en dos fechas: la tuya (15 feb) y la de Berta Luna (15 ene). '
            'También te toca pagar las dos cuotas en cada fecha.'),
        findsOneWidget);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Sí, lo tomo yo'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(veces(f, 'tomar_numero'), 1);
    expect(datosDe(f, 'tomar_numero'), <String, Object?>{'p_salida': 'x-1'});
    await cerrar(tester);
  });

  testWidgets('otra persona toma el número: nombre y celular E.164; el «no» del servidor se ve',
      (WidgetTester tester) async {
    final ServidorFalso f = conSan(anaOrganiza: true);
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-4', 'buscando')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    await tester.tap(find.text('Lo toma otra persona'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mota');
    await tester.enterText(find.widgetWithText(TextField, 'Celular'), '8095550123');
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor('Ya cobra en otra fecha de este san: busca a otra persona.'));
    await tester.tap(find.text('Mandar invitación'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'tomar_numero'),
        <String, Object?>{'p_salida': 'x-1', 'p_nombre': 'Elsa Mota', 'p_telefono': '+18095550123'});
    expect(find.text('Ya cobra en otra fecha de este san: busca a otra persona.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Mandar invitación» tocado dos veces seguidas: la salida sigue abierta y se manda una sola vez',
      (WidgetTester tester) async {
    final ServidorFalso f = conSan(anaOrganiza: true);
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-4', 'buscando')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    await tester.tap(find.text('Lo toma otra persona'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mota');
    await tester.enterText(find.widgetWithText(TextField, 'Celular'), '8095550123');
    await tester.pumpAndSettle();
    final VoidCallback alTocar =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Mandar invitación')).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(rutaVisible.value, '/salida');
    expect(veces(f, 'tomar_numero'), 1);
    await cerrar(tester);
  });

  testWidgets('quien no organiza no decide quién toma el número', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-2', 'buscando')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    expect(find.text('Lo tomo yo'), findsNothing);
    expect(find.text('Falta que quien organiza busque quién toma el número.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('a quien le proponen el número: «Acepto» llama responder_salida una vez', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-4', 'esperando_persona', toma: 'm-2', pedidaPor: 'p-4')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.text('Pedido de salida'), findsOneWidget);
    await ir(tester, '/salida', 'x-1');
    expect(find.text('Te proponen tomar el número de Dora Sosa.'), findsOneWidget);
    expect(find.text('Cancelar la salida'), findsNothing);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Acepto'));
    await tester.pump();
    await tester.tap(find.text('Acepto'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'responder_salida'), 1);
    expect(datosDe(f, 'responder_salida'), <String, Object?>{'p_salida': 'x-1', 'p_acepta': true});
    await cerrar(tester);
  });

  testWidgets('quien toma el número devuelve con comprobante: pagar_devolucion con lo que falta',
      (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-4', 'por_devolver', toma: 'm-2', pedidaPor: 'p-4')];
    f.respuestasRpc['cuenta_de_salida'] = <Object?>[
      <String, Object?>{'monto': 500, 'devuelto': 0, 'falta': 500},
    ];
    elegirComprobanteReal = () async => ArchivoElegido('c.jpg', Uint8List.fromList(<int>[7, 8, 9]));
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    expect(find.text('Le mandas RD\$500'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Ya pagué'));
    await tester.pump();
    await tester.tap(find.text('Ya pagué'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'pagar_devolucion'), 1);
    expect(datosDe(f, 'pagar_devolucion'),
        <String, Object?>{'p_salida': 'x-1', 'p_monto': 500, 'p_captura_path': 'p-1/captura-1.jpg'});
    await cerrar(tester);
  });

  testWidgets('quien sale confirma la devolución (revisar_pago) y puede cancelar (cancelar_salida)',
      (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-2', 'por_devolver', toma: 'm-1')];
    f.tablas['pagos'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'g-7',
        'fecha_id': 'f-2',
        'de_miembro_id': 'm-1',
        'para_miembro_id': 'm-2',
        'tipo': 'devolucion',
        'monto': 500,
        'estado': 'enviado',
        'captura_path': null,
        'enviado': '2030-01-20T10:00:00Z',
        'cubierta_id': null,
        'salida_id': 'x-1',
      },
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    expect(find.text('Berta Luna dice que pagó RD\$500.'), findsOneWidget);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    expect(datosDe(f, 'revisar_pago'), <String, Object?>{'p_pago': 'g-7', 'p_estado': 'confirmado', 'p_visto': '2030-01-20T10:00:00Z'});
    await tester.ensureVisible(find.text('Cancelar la salida'));
    await tester.tap(find.text('Cancelar la salida'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'cancelar_salida'), <String, Object?>{'p_salida': 'x-1'});
    await cerrar(tester);
  });

  testWidgets('salida sin red y con la sesión vencida', (WidgetTester tester) async {
    final ServidorFalso f = conSan(anaOrganiza: true);
    f.tablas['salidas'] = <Map<String, Object?>>[salida('m-4', 'buscando')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/salida', 'x-1');
    f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    await tester.tap(find.text('Lo tomo yo'));
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    f.fallarCon(ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true));
    await tester.tap(find.text('Lo tomo yo'));
    await tester.pumpAndSettle();
    expect(find.text('Entra con tu correo'), findsOneWidget);
    await cerrar(tester);
  });
}
