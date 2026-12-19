import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos.dart' show ArchivoElegido, elegirComprobante;
import 'package:misan/main.dart';
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
          {int enviado = 0, int confirmado = 0, int ganancia = 0, int bruto = 0}) =>
      <String, Object?>{
        'san_id': 's-1',
        'fecha_id': fechaId,
        'n': n,
        'fecha': fecha,
        'miembro_id': miembro,
        'nombre': nombre,
        'debe': debe,
        'enviado': enviado,
        'confirmado': confirmado,
        'al_dia': confirmado >= debe,
        'bruto': bruto,
        'cuota_propia': 0,
        'ganancia': ganancia,
        'neto': 0,
        'cubierto': 0,
        'debe_a_quien_cubrio': 0,
      };

  /// El san de ejemplo andando. Enero lo cobra Berta: Ana debe RD$1,000 y Dora ya envió RD$500.
  /// En febrero cobra Ana: Dora le envió RD$500 con comprobante.
  ServidorFalso conPagos() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000),
      cuota('2030-01-15', 'f-1', 1, 'm-4', 'Dora Sosa', 500, enviado: 500),
      cuota('2030-02-15', 'f-2', 2, 'm-4', 'Dora Sosa', 0),
    ];
    // Lo que el servidor liquida para Ana en enero: un solo pago a Berta.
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
    f.tablas['pagos'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'g-1',
        'fecha_id': 'f-2',
        'de_miembro_id': 'm-4',
        'para_miembro_id': 'm-2',
        'tipo': 'cuota',
        'monto': 500,
        'estado': 'enviado',
        'captura_path': 'p-4/comprobante.jpg',
        'enviado': '2030-02-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      },
    ];
    return f;
  }

  tearDown(() => elegirComprobanteReal = elegirComprobante);

  test('el libro sale del servidor: lo que debo, lo que me toca confirmar y a quién se paga', () async {
    final ServidorFalso f = conPagos();
    prepararReal(f);
    await sanesReales.cargar();
    final LibroReal l = sanesReales.libro;
    expect(l.misPorPagar((String _) => true).map((CuotaReal c) => '${c.fechaId}:${c.debe}:${c.porMandar}').toList(),
        <String>['f-1:1000:1000']);
    expect(l.porConfirmar().map((PagoReal p) => '${p.id}:${p.monto}').toList(), <String>['g-1:500']);
    expect(l.aQuienPagar('f-1', 'm-2'), <String>['m-1']);
    // En febrero Carlos cobra por quien organiza: a Ana le toca pagarle a Berta (quien organiza)
    // y a Dora; a ella misma no.
    expect(l.aQuienPagar('f-2', 'm-2'), <String>['m-1', 'm-4']);
    expect(l.cuota('f-1', 'm-4')!.porMandar, 0);
  });

  testWidgets('Inicio y Pagos dicen lo que hay: una cuota por pagar y un pago por confirmar', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    // Una cuota ya vencida: es lo único que cuenta como «por pagar» (lo futuro sale en «Más adelante»).
    f.tablas['estado_cuotas']!.first['fecha'] = '2020-01-15';
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    // La ficha «Te toca» con el monto y su cuota; los pagos por confirmar, con su cifra en el cuadrito.
    expect(find.text('RD\$1,000'), findsOneWidget);
    expect(find.text('Cuota del miércoles 15 ene · San de ejemplo'), findsOneWidget);
    expect(find.text('1 atrasada'), findsOneWidget); // F50: el san ya está arriba
    expect(find.text('Pago por confirmar'), findsOneWidget);
    expect(find.text('Revisa si te llegó el dinero.'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    // Arriba, los dos números; en «Para ahora», la cuota atrasada; en «Te enviaron», quién, cuánto y «Revisar».
    expect(find.bySemanticsLabel('Por pagar ahora: RD\$1,000, 1 cuota'), findsOneWidget);
    expect(find.bySemanticsLabel('Por confirmar: 1, pago que te enviaron'), findsOneWidget);
    expect(find.text(' · RD\$1,000'), findsOneWidget);
    expect(find.bySemanticsLabel('Te enviaron'), findsOneWidget);
    expect(find.text('Dora Sosa · RD\$500'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Revisar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('pagar: la cuenta de quien cobra, el comprobante al almacén y una sola llamada a enviar_pago',
      (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    f.respuestasRpc['cuenta_para_pagar'] = <Object?>[
      <String, Object?>{'banco': 'Banco Uno', 'tipo': 'ahorro', 'numero': '7700011122', 'titular': 'Berta Luna', 'documento': '•••-•••••••-8'},
    ];
    f.respuestasRpc['enviar_pago'] = 'g-9';
    elegirComprobanteReal = () async => ArchivoElegido('c.jpg', Uint8List.fromList(<int>[1, 2, 3]));
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/pagos');
    await tester.tap(find.text('San de ejemplo'));
    await tester.pumpAndSettle();
    expect(find.text('Te toca pagar RD\$1,000'), findsOneWidget);
    expect(find.text('Para Berta Luna'), findsOneWidget);
    await tester.tap(find.text('Ver su cuenta'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'cuenta_para_pagar'), <String, Object?>{'p_fecha': 'f-1', 'p_para_miembro': 'm-1'});
    expect(find.textContaining('7700011122'), findsOneWidget);
    // El monto es el del servidor y no se escribe.
    expect(find.text('Le mandas RD\$1,000'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante listo'), findsOneWidget);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Ya pagué'));
    await tester.pump();
    // El botón ya muestra su indicador: un segundo toque no tiene a dónde ir.
    expect(find.text('Ya pagué'), findsNothing);
    await tester.pumpAndSettle();
    expect(veces(f, 'enviar_pago'), 1);
    expect(f.llamadas.where((String l) => l == 'subirCaptura'), hasLength(1));
    expect(datosDe(f, 'enviar_pago'), <String, Object?>{
      'p_fecha': 'f-1',
      'p_para_miembro': 'm-1',
      'p_monto': 1000,
      'p_captura_path': 'p-1/captura-1.jpg',
    });
    await cerrar(tester);
  });

  testWidgets('pagar: si el servidor se niega se ve su mensaje; sin red, «Sin conexión»', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/pagos');
    await tester.tap(find.text('San de ejemplo'));
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor('El monto pasa lo que te falta por pagar (RD\$1000)'));
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    // Sin comprobante pregunta antes.
    expect(find.text('¿Enviar sin comprobante?'), findsOneWidget);
    await tester.tap(find.text('Enviar así'));
    await tester.pumpAndSettle();
    expect(find.text('El monto pasa lo que te falta por pagar (RD\$1000)'), findsOneWidget);
    f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar así'));
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('pagar con la sesión vencida vuelve a Entrar', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/pagos');
    await tester.tap(find.text('San de ejemplo'));
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true));
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar así'));
    await tester.pumpAndSettle();
    expect(find.text('Entra con tu correo'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('confirmar: ver el comprobante y «Me llegó» llaman a lo suyo una vez', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/validar');
    expect(find.text('Dora Sosa · RD\$500'), findsOneWidget);
    await tester.tap(find.text('Ver comprobante'));
    await tester.pumpAndSettle();
    // El comprobante se ve dentro de la app, en una hoja con su título.
    expect(f.llamadas, contains('enlaceCaptura:p-4/comprobante.jpg'));
    expect(find.text('Comprobante de Dora Sosa'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byTooltip('Volver')));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante de Dora Sosa'), findsNothing);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Me llegó'));
    await tester.pump();
    expect(find.text('Me llegó'), findsNothing);
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    expect(datosDe(f, 'revisar_pago'), <String, Object?>{'p_pago': 'g-1', 'p_estado': 'confirmado', 'p_visto': '2030-02-14T10:00:00Z'});
    await cerrar(tester);
  });

  testWidgets('«No llegó» manda no_llego', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/validar');
    await tester.tap(find.text('No me llegó'));
    await tester.pumpAndSettle();
    // Antes pregunta.
    expect(find.text('¿No te llegó el pago de Dora Sosa?'), findsOneWidget);
    expect(veces(f, 'revisar_pago'), 0);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('No llegó')));
    await tester.pumpAndSettle();
    expect(find.text('Listo: le avisamos a Dora Sosa.'), findsOneWidget);
    expect(datosDe(f, 'revisar_pago'), <String, Object?>{'p_pago': 'g-1', 'p_estado': 'no_llego', 'p_visto': '2030-02-14T10:00:00Z'});
    await cerrar(tester);
  });

  testWidgets('quien no cobra no tiene nada que confirmar', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    f.tablas['pagos'] = <Map<String, Object?>>[];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.text('Pago por confirmar'), findsNothing);
    expect(find.bySemanticsLabel('Te enviaron'), findsNothing);
    await cerrar(tester);
    await abrir(tester, '/validar');
    expect(find.text('No tienes pagos por confirmar'), findsOneWidget);
    expect(find.text('Me llegó'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('mi cuenta de cobro: se lee del servidor y se guarda allá', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['cuentas_cobro'] = <Map<String, Object?>>[
      <String, Object?>{
        'persona_id': 'p-1',
        'banco': 'BHD',
        'tipo': 'corriente',
        'numero': '1234567',
        'titular': 'Ana Pérez',
        'documento': '40212345678',
      },
    ];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await abrir(tester, '/cuenta');
    expect(find.widgetWithText(TextFormField, '1234567'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, '1234567'), '7654321');
    await tester.tap(find.text('Guardar cuenta'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'guardarCuentaCobro'), <String, Object?>{
      'banco': 'BHD',
      'tipo': 'corriente',
      'numero': '7654321',
      'titular': 'Ana Pérez',
      'documento': '40212345678',
    });
    await cerrar(tester);
  });

  testWidgets('ganancia: quien cobra directo la pasa con enviar_ganancia', (WidgetTester tester) async {
    final ServidorFalso f = conPagos();
    // Ana cobró en una fecha que ya pasó y le toca pasar RD$200 a quien organiza.
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2020-02-15', 'f-2', 2, 'm-2', 'Ana Pérez', 0, ganancia: 200, bruto: 2000),
    ];
    f.tablas['pagos'] = <Map<String, Object?>>[];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/pagos');
    expect(find.textContaining('Le debes'), findsOneWidget);
    await tester.tap(find.textContaining('Ya le mandé los'));
    await tester.pumpAndSettle();
    expect(veces(f, 'enviar_ganancia'), 1);
    expect(datosDe(f, 'enviar_ganancia'), <String, Object?>{'p_fecha': 'f-2', 'p_captura_path': null});
    await cerrar(tester);
  });
}
