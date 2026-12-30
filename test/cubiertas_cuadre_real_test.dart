import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos.dart' show ArchivoElegido, elegirComprobante;
import 'package:misan/main.dart';
import 'package:misan/moneda.dart';
import 'package:misan/pantallas/real/cuadre_real.dart';
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.19.1: «La cubro yo» (`cubrir_cuota`, `devolver_cubierta`) y el cuadre (`cuadre_san`, `mi_cuadre`).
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

  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
          {int enviado = 0, int confirmado = 0, int cubierto = 0, int aQuienCubrio = 0}) =>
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
        'bruto': 0,
        'cuota_propia': 0,
        'ganancia': 0,
        'neto': 0,
        'cubierto': cubierto,
        'debe_a_quien_cubrio': aQuienCubrio,
      };

  /// El san de ejemplo con fechas ya pasadas (2025). Si [anaOrganiza], organiza Ana (la sesión).
  /// En enero Dora debe RD$500 y no ha mandado nada.
  ServidorFalso conCuotas({bool anaOrganiza = false}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-2', 's-1', 2, '2025-02-15'),
      filaFecha('f-1', 's-1', 1, '2025-01-15'),
    ];
    if (anaOrganiza) {
      f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', primerPago: '2025-01-15');
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2),
        filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 0.5, estado: 'invitado'),
        filaMiembro('m-4', 's-1', 'p-4', 'Dora Sosa', 0.5),
      ];
    } else {
      f.tablas['sanes']![0] = filaSan(primerPago: '2025-01-15');
    }
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2025-01-15', 'f-1', 1, 'm-4', 'Dora Sosa', 500),
    ];
    return f;
  }

  tearDown(() => elegirComprobanteReal = elegirComprobante);

  testWidgets('quien organiza ve «La cubro yo» en Este mes y llama cubrir_cuota una vez', (WidgetTester tester) async {
    final ServidorFalso f = conCuotas(anaOrganiza: true);
    f.respuestasRpc['cubrir_cuota'] = 'u-1';
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Ahora'));
    await tester.pumpAndSettle();
    expect(find.text('Cubrir la cuota de Dora Sosa'), findsOneWidget);
    expect(find.text('La cubro yo'), findsNothing);
    // 0.46.0: la fila «¿Quién le paga a quién?» baja la lista: se desplaza hasta el botón antes de tocarlo.
    await tester.ensureVisible(find.text('Cubrir la cuota de Dora Sosa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cubrir la cuota de Dora Sosa'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cubres la cuota de Dora Sosa?'), findsOneWidget);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.widgetWithText(FilledButton, 'Sí, la cubro yo'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(veces(f, 'cubrir_cuota'), 1);
    expect(datosDe(f, 'cubrir_cuota'), <String, Object?>{'p_fecha': 'f-1', 'p_miembro': 'm-4'});
    await cerrar(tester);
  });

  testWidgets('si el servidor dice que no, se ve su mensaje', (WidgetTester tester) async {
    final ServidorFalso f = conCuotas(anaOrganiza: true);
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Ahora'));
    await tester.pumpAndSettle();
    // 0.46.0: la fila «¿Quién le paga a quién?» baja la lista: se desplaza hasta el botón antes de tocarlo.
    await tester.ensureVisible(find.text('Cubrir la cuota de Dora Sosa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cubrir la cuota de Dora Sosa'));
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor('Esa cuota ya tiene un pago enviado o confirmado'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sí, la cubro yo'));
    await tester.pumpAndSettle();
    expect(find.text('Esa cuota ya tiene un pago enviado o confirmado'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('quien no organiza no ve «La cubro yo»', (WidgetTester tester) async {
    prepararReal(conCuotas());
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Ahora'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cubrir la cuota de'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('a quien le cubrieron: «… cubrió tu cuota …» y devolver_cubierta con comprobante',
      (WidgetTester tester) async {
    final ServidorFalso f = conCuotas();
    // Berta (quien organiza) cubrió la cuota de Ana en enero.
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2025-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000, confirmado: 1000, cubierto: 1000, aQuienCubrio: 1000),
    ];
    f.tablas['cubiertas'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'u-1',
        'san_id': 's-1',
        'fecha_id': 'f-1',
        'deudor_miembro_id': 'm-2',
        'cubre_miembro_id': 'm-1',
        'cobra_miembro_id': 'm-1',
        'monto': 1000,
        'estado': 'abierta',
      },
    ];
    f.respuestasRpc['devolver_cubierta'] = 'g-5';
    elegirComprobanteReal = () async => ArchivoElegido('c.jpg', Uint8List.fromList(<int>[4, 5, 6]));
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/pagos');
    expect(find.text('Berta Luna cubrió tu cuota del 15 ene. Págale a Berta Luna.'), findsOneWidget);
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Ya le pagué'));
    await tester.pump();
    await tester.tap(find.text('Ya le pagué'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'devolver_cubierta'), 1);
    expect(datosDe(f, 'devolver_cubierta'),
        <String, Object?>{'p_cubierta': 'u-1', 'p_captura_path': 'p-1/captura-1.jpg'});
    await cerrar(tester);
  });

  final List<Map<String, Object?>> cuadre = <Map<String, Object?>>[
    <String, Object?>{
      'miembro_id': 'm-1', 'nombre': 'Berta Luna', 'pagado': 0, 'cobrado': 0,
      'debia_pagar': 0, 'debia_cobrar': 1500, 'saldo': -1500, //
    },
    <String, Object?>{
      'miembro_id': 'm-2', 'nombre': 'Ana Pérez', 'pagado': 1000, 'cobrado': 0,
      'debia_pagar': 1000, 'debia_cobrar': 0, 'saldo': 0, //
    },
    <String, Object?>{
      'miembro_id': 'm-4', 'nombre': 'Dora Sosa', 'pagado': 0, 'cobrado': 0,
      'debia_pagar': 500, 'debia_cobrar': 0, 'saldo': 500, //
    },
  ];

  testWidgets('«Cuadre del san»: quien organiza llama cuadre_san y ve las cifras del servidor',
      (WidgetTester tester) async {
    final ServidorFalso f = conCuotas(anaOrganiza: true);
    f.respuestasRpc['cuadre_san'] = cuadre;
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/cuadre', 's-1');
    expect(find.text('Cuadre del san'), findsOneWidget);
    expect(veces(f, 'cuadre_san'), 1);
    expect(veces(f, 'mi_cuadre'), 0);
    expect(datosDe(f, 'cuadre_san'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Se le debe RD\$1,500'), findsOneWidget);
    expect(find.text('Al día'), findsOneWidget);
    expect(find.text('Debe RD\$500'), findsOneWidget);
    expect(find.text('Descargar este cuadre (Excel)'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Mi cuadre»: quien no organiza llama mi_cuadre y no ve «Cuadre del san»', (WidgetTester tester) async {
    final ServidorFalso f = conCuotas();
    f.respuestasRpc['mi_cuadre'] = <Map<String, Object?>>[cuadre[1]];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await ir(tester, '/cuadre', 's-1');
    expect(find.text('Mi cuadre'), findsOneWidget);
    expect(find.text('Cuadre del san'), findsNothing);
    expect(veces(f, 'cuadre_san'), 0);
    expect(datosDe(f, 'mi_cuadre'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Descargar este cuadre (Excel)'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('el cuadre sin red dice el mensaje y deja intentar otra vez', (WidgetTester tester) async {
    final ServidorFalso f = conCuotas(anaOrganiza: true);
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    await ir(tester, '/cuadre', 's-1');
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    f.respuestasRpc['cuadre_san'] = cuadre;
    await tester.tap(find.text('Intentar otra vez'));
    await tester.pumpAndSettle();
    expect(find.text('Debe RD\$500'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el cuadre con la sesión vencida vuelve a Entrar', (WidgetTester tester) async {
    final ServidorFalso f = conCuotas(anaOrganiza: true);
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    f.fallarCon(ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true));
    await ir(tester, '/cuadre', 's-1');
    expect(find.text('Entra con tu correo'), findsOneWidget);
    await cerrar(tester);
  });

  test('el Excel del cuadre lleva las cifras del servidor tal cual', () async {
    final List<FilaCuadreReal> filas = <FilaCuadreReal>[
      for (final Map<String, Object?> f in cuadre) FilaCuadreReal.deFila(f),
    ];
    final List<List<String>> x = filasDelCuadreReal(filas, moneda: Moneda.dop);
    expect(x.first, <String>['Persona', 'Pagado', 'Cobrado', 'Debía pagar', 'Debía cobrar', 'Debe', 'Se le debe']);
    expect(x[1].first, 'Berta Luna');
    expect(x[1].last, '\u00011500');
    expect(x[3][5], '\u0001500');
    expect(x, hasLength(4));
  });

  test('las cubiertas se leen del servidor', () async {
    final ServidorFalso f = conCuotas();
    f.tablas['cubiertas'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'u-1', 'san_id': 's-1', 'fecha_id': 'f-1', 'deudor_miembro_id': 'm-2',
        'cubre_miembro_id': 'm-1', 'cobra_miembro_id': 'm-1', 'monto': 1000, 'estado': 'abierta', //
      },
      <String, Object?>{
        'id': 'u-2', 'san_id': 's-1', 'fecha_id': 'f-1', 'deudor_miembro_id': 'm-4',
        'cubre_miembro_id': 'm-1', 'cobra_miembro_id': 'm-1', 'monto': 500, 'estado': 'abierta', //
      },
    ];
    prepararReal(f);
    await sanesReales.cargar();
    expect(sanesReales.libro.misCubiertasAbiertas().map((CubiertaReal u) => '${u.id}:${u.monto}').toList(),
        <String>['u-1:1000']);
  });
}
