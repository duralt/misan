import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show fechaDePago;
import 'package:misan/archivos/archivos.dart' show ArchivoElegido, NoSePudoLeerArchivo, elegirComprobante;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/comprobante_real.dart';
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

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

  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
          {int bruto = 0, int propia = 0, int neto = 0}) =>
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
        'bruto': bruto,
        'cuota_propia': propia,
        'ganancia': 0,
        'neto': neto,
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
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byTooltip('Volver')));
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

  testWidgets('«Enviar así» tocado dos veces con el servidor lento: se envía una vez y la pantalla sigue', (tester) async {
    final ServidorFalso f = paraPagar();
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 300);
    final VoidCallback alTocar = tester
        .widget<FilledButton>(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Enviar así')))
        .onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(veces(f, 'enviar_pago'), 1);
    expect(rutaVisible.value, '/pagar');
    await cerrar(tester);
  });

  testWidgets('«No llegó» confirmado dos veces con el servidor lento: una llamada y Confirmar pagos sigue', (tester) async {
    final ServidorFalso f = conDosPagos();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/inicio');
    claveNavegador.currentState!.pushNamed('/validar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('No me llegó').first);
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 300);
    final VoidCallback alTocar = tester
        .widget<FilledButton>(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'No llegó')))
        .onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    expect(rutaVisible.value, '/validar');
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
    await tester.tap(find.text('No me llegó').first);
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

  // ---------- 4. cuota que lleva quien organiza / lista vacía / error ----------

  Map<String, Object?> filaPagar(String para, String nombre, int monto,
          {String estado = 'pendiente', bool propio = false}) =>
      <String, Object?>{
        'para_miembro_id': para,
        'para_nombre': nombre,
        'monto': monto,
        'estado': estado,
        'via': 'directo',
        'cubierta_por': null,
        if (propio) 'propio': true,
      };

  testWidgets('una fila «propio» dice que no hay que enviar nada y «Anotar entregada» llama una vez',
      (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[filaPagar('m-3', 'Carlos Ruiz', 1000, propio: true)];
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    expect(
        find.text('Esta cuota es para Carlos Ruiz, que llevas tú. No hay que enviar nada: anótala cuando se la entregues.'),
        findsOneWidget);
    expect(find.text('Adjuntar comprobante'), findsNothing);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Anotar entregada'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('¿Enviar sin comprobante?'), findsNothing);
    expect(veces(f, 'enviar_pago'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'enviar_pago').$2,
        <String, Object?>{'p_fecha': 'f-1', 'p_para_miembro': 'm-3', 'p_monto': 1000, 'p_captura_path': null});
    expect(find.text('Anotado.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('lista vacía con cuota pendiente: texto nuevo y sin «Reintentar»', (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[];
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    expect(find.text('Esta cuota todavía no se puede pagar desde aquí. Estamos en eso.'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(find.text('No pudimos calcular a quién pagarle.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('un error de verdad conserva el mensaje y «Reintentar»', (WidgetTester tester) async {
    final ServidorFalso f = paraPagar();
    int n = 0;
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion == 'mis_pagos_de_fecha' && ++n == 1) {
        throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
      }
    };
    prepararReal(f);
    telefonoReal(tester);
    await aPagar(tester);
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Para Berta Luna'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    await cerrar(tester);
  });

  // ---------- 5. para ahora / más adelante ----------

  CuotaReal cuotaDe(String san, String fecha) => CuotaReal.deFila(<String, Object?>{
        ...cuota(fecha, 'f-$san-$fecha', 1, 'm-2', 'Ana Pérez', 1000),
        'san_id': san,
      });

  test('«para ahora»: solo lo vencido y de hoy; lo demás, más adelante ordenado por fecha', () {
    final DateTime hoy = DateTime(2026, 12, 6);
    final List<CuotaReal> todas = <CuotaReal>[
      cuotaDe('a', '2026-11-15'),
      cuotaDe('a', '2026-12-06'),
      cuotaDe('a', '2027-01-15'),
      cuotaDe('a', '2027-02-15'),
      cuotaDe('b', '2027-03-01'),
      cuotaDe('b', '2027-04-01'),
    ];
    String f(CuotaReal c) => '${c.sanId}:${c.fecha.year}-${c.fecha.month}-${c.fecha.day}';
    final r = separarParaAhora(todas, hoy);
    expect(r.ahora.map(f).toList(), <String>['a:2026-11-15', 'a:2026-12-6']);
    expect(r.masAdelante.map(f).toList(), <String>['a:2027-1-15', 'a:2027-2-15', 'b:2027-3-1', 'b:2027-4-1']);
    expect(separarParaAhora(const <CuotaReal>[], hoy).ahora, isEmpty);
  });

  testWidgets('Inicio cuenta solo lo «para ahora»; Pagos separa «Para ahora» y «Más adelante»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2020-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000),
      cuota('2030-02-15', 'f-2', 2, 'm-2', 'Ana Pérez', 1000),
      cuota('2030-03-15', 'f-3', 3, 'm-2', 'Ana Pérez', 1000),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.text('RD\$1,000'), findsOneWidget);
    expect(find.text('Cuota del miércoles 15 ene · San de ejemplo'), findsOneWidget);
    expect(find.text('Pagar mi cuota'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Para ahora'), findsOneWidget);
    expect(find.bySemanticsLabel('Más adelante'), findsOneWidget);
    // F23: la cuota de ahora en su tarjeta; las de más adelante, en filas con la fecha de título (sin «Cuota del»).
    expect(find.textContaining('Cuota del'), findsOneWidget);
    expect(find.text(fechaDePago(DateTime(2030, 2, 15))), findsOneWidget);
    expect(find.text(fechaDePago(DateTime(2030, 3, 15))), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('H2: Pagos dice cuántas cuotas faltan y enseña las fechas en que cobro, sin botón de pagar',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 2000),
      cuota('2030-02-15', 'f-2', 2, 'm-2', 'Ana Pérez', 0, bruto: 7000, propia: 2000, neto: 5000),
      cuota('2030-03-15', 'f-3', 3, 'm-2', 'Ana Pérez', 2000),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    expect(find.text('2 cuotas de RD\$2,000 · en tu fecha de cobro no pagas.'), findsOneWidget);
    // F23: la fecha de cobro en la misma forma de fila, con «Cobras RD\$5,000» a la derecha.
    expect(find.text('Cobras RD\$5,000'), findsOneWidget);
    expect(find.text('San de ejemplo · en tu fecha de cobro no pagas'), findsOneWidget);
    expect(find.text(fechaDePago(DateTime(2030, 1, 15))), findsOneWidget);
    expect(find.text(fechaDePago(DateTime(2030, 3, 15))), findsOneWidget);
    await cerrar(tester);
  });
}
