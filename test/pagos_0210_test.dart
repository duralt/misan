import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos.dart' show ArchivoElegido, NoSePudoLeerArchivo, elegirComprobante;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/comprobante_real.dart';
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.21.0: el comprobante se ve dentro de la app, adjuntar con miniatura, «No llegó» sin pantalla gris.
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

  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe) =>
      <String, Object?>{
        'san_id': 's-1',
        'fecha_id': fechaId,
        'n': n,
        'fecha': fecha,
        'miembro_id': miembro,
        'nombre': nombre,
        'debe': debe,
        'enviado': 0,
        'confirmado': 0,
        'al_dia': false,
        'bruto': 0,
        'cuota_propia': 0,
        'ganancia': 0,
        'neto': 0,
        'cubierto': 0,
        'debe_a_quien_cubrio': 0,
      };

  Map<String, Object?> pago(String id, String de, int monto, {String? captura}) => <String, Object?>{
        'id': id,
        'fecha_id': 'f-2',
        'de_miembro_id': de,
        'para_miembro_id': 'm-2',
        'tipo': 'cuota',
        'monto': monto,
        'estado': 'enviado',
        'captura_path': captura,
        'enviado': '2030-02-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      };

  /// El san de ejemplo: Ana (la persona de la sesión) cobra en febrero y dos personas le enviaron.
  ServidorFalso conDosPagos() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000)];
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
      pago('g-1', 'm-4', 500, captura: 'p-4/comprobante.jpg'),
      pago('g-2', 'm-1', 700),
    ];
    return f;
  }

  tearDown(() {
    elegirComprobanteReal = elegirComprobante;
    enlaceDeComprobanteVer = enlaceDeComprobante;
  });

  testWidgets('«Ver comprobante» abre el visor dentro de la app; si falla el enlace, mensaje y «Reintentar»',
      (WidgetTester tester) async {
    final ServidorFalso f = conDosPagos();
    prepararReal(f);
    telefonoReal(tester);
    int pedidos = 0;
    enlaceDeComprobanteVer = (String ruta) async {
      pedidos++;
      if (pedidos == 1) throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
      return 'https://ejemplo.invalid/$ruta';
    };
    await abrir(tester, '/validar');
    await tester.tap(find.text('Ver comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante de Dora Sosa'), findsOneWidget);
    expect(find.text('No pudimos abrir el comprobante.'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(pedidos, 2);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante de Dora Sosa'), findsNothing);
    await cerrar(tester);
  });

  Future<void> aPagar(WidgetTester tester) async {
    await abrir(tester, '/pagos');
    await tester.tap(find.text('San de ejemplo'));
    await tester.pumpAndSettle();
  }

  ServidorFalso paraPagar() {
    final ServidorFalso f = conDosPagos();
    f.tablas['pagos'] = <Map<String, Object?>>[];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000)];
    f.respuestasRpc['enviar_pago'] = 'g-9';
    return f;
  }

  testWidgets('adjuntar: miniatura, «Comprobante listo», «Quitar»; cancelar no dice nada', (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    // Una imagen de verdad (1x1) para la miniatura.
    final Uint8List png = Uint8List.fromList(<int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, //
      0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xFF, 0xFF, 0x3F, 0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7,
      0x35, 0x81, 0x84, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ]);
    ArchivoElegido? respuesta;
    elegirComprobanteReal = () async => respuesta;
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    // Cancelar: nada cambia y no hay mensaje.
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('Adjuntar comprobante'), findsOneWidget);
    expect(find.text('No pudimos leer esa foto. Prueba con otra.'), findsNothing);
    // Elegir.
    respuesta = ArchivoElegido('c.jpg', png);
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('Comprobante listo'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Cambiar'), findsOneWidget);
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(find.text('Adjuntar comprobante'), findsOneWidget);
    expect(find.text('Comprobante listo'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('una foto que no se puede leer dice «No pudimos leer esa foto. Prueba con otra.»',
      (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    elegirComprobanteReal = () async => throw const NoSePudoLeerArchivo();
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    // Un aviso y el texto bajo el botón.
    expect(find.text('No pudimos leer esa foto. Prueba con otra.'), findsNWidgets(2));
    expect(find.text('Comprobante listo'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«Ya pagué» sin comprobante pregunta; «Enviar así» envía y avisa', (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    expect(find.text('¿Enviar sin comprobante?'), findsOneWidget);
    expect(find.text('Berta Luna tendrá que confirmar sin verlo.'), findsOneWidget);
    // «Adjuntar comprobante» del diálogo no envía.
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Adjuntar comprobante')));
    await tester.pumpAndSettle();
    expect(veces(f, 'enviar_pago'), 0);
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar así'));
    await tester.pumpAndSettle();
    expect(veces(f, 'enviar_pago'), 1);
    expect(find.text('Listo: le avisamos a Berta Luna. Falta que confirme.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('con comprobante, «Ya pagué» envía directo', (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    elegirComprobanteReal = () async => ArchivoElegido('c.jpg', Uint8List.fromList(<int>[1, 2, 3]));
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    expect(find.text('¿Enviar sin comprobante?'), findsNothing);
    expect(veces(f, 'enviar_pago'), 1);
    await cerrar(tester);
  });

  testWidgets('«No llegó» pide confirmación y solo ocupa su tarjeta', (WidgetTester tester) async {
    final ServidorFalso f = conDosPagos();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/validar');
    expect(find.text('Me llegó'), findsNWidgets(2));
    await tester.tap(find.text('No llegó').first);
    await tester.pumpAndSettle();
    expect(find.text('¿No te llegó el pago de Dora Sosa?'), findsOneWidget);
    expect(find.text('Le avisamos para que lo revise.'), findsOneWidget);
    f.demora = const Duration(milliseconds: 200);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('No llegó')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // La tarjeta tocada tiene su indicador; la otra sigue con sus botones encendidos.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final Finder otraLlego = find.widgetWithText(FilledButton, 'Me llegó');
    expect(otraLlego, findsOneWidget);
    expect(tester.widget<FilledButton>(otraLlego).onPressed, isNotNull);
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    expect(find.text('Listo: le avisamos a Dora Sosa.'), findsOneWidget);
    await cerrar(tester);
  });
}
