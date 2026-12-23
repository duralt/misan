import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/moneda.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/detalle_cobro.dart' show textoComprobacionComision;
import 'package:misan/real/detalle_cobro.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.5: la administración sale de la campana y vive en /admin. Desde 0.39.0, «Administración de MiSan» abre el
/// panel completo (ver apk_completa_0390_test.dart) y la pantalla /admin ya no existe.
void main() {
  ServidorFalso conAdmin({int personas = 2}) {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['soy_admin'] = true;
    f.respuestasRpc['resumen_admin'] = <Object?>[
      <String, Object?>{'reportes_personas': personas, 'errores_app': 5, 'opiniones_7_dias': 1},
    ];
    f.respuestasRpc['reportes_para_revisar'] = <Object?>[
      <String, Object?>{
        'id': 'r-1', 'creado': '2030-01-02T10:00:00Z', 'texto': 'Se quedó en blanco', 'pantalla': '/pagos',
        'version': '0.22.5', 'estado': 'abierto', 'de_nombre': 'Fabio Prueba', 'de_prueba': true, 'origen': 'persona',
      },
    ];
    f.respuestasRpc['resumen_opiniones'] = <Object?>[
      <String, Object?>{'cuantas': 0, 'promedio': 0, 'con_1': 0, 'con_2': 0, 'con_3': 0, 'con_4': 0, 'con_5': 0},
    ];
    f.respuestasRpc['opiniones_para_revisar'] = <Object?>[];
    return f;
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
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

  testWidgets('Perfil: una fila «Administración de MiSan» que lleva al panel y punto en la pestaña', (tester) async {
    final ServidorFalso f = conAdmin();
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.text('Administración de MiSan'), findsOneWidget);
    expect(find.text('2 reportes sin revisar. Abre el panel completo; te pide tu código de verificación.'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('punto-perfil')), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin reportes de personas no hay punto; quien no administra no ve nada y /admin lo devuelve', (tester) async {
    final ServidorFalso f = conAdmin(personas: 0);
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.byKey(const ValueKey<String>('punto-perfil')), findsNothing);
    await cerrar(tester);

    final ServidorFalso g = servidorConSesion();
    g.respuestasRpc['soy_admin'] = false;
    prepararReal(g);
    await abrir(tester, '/perfil');
    expect(find.text('Administración de MiSan'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/admin');
    await tester.pumpAndSettle();
    expect(find.text('Incluir cuentas de prueba'), findsNothing);
    await cerrar(tester);
  });

  test('renglón de estado contando personas', () {
    FilaDetalleCobro f(EstadoDeAporte e) => FilaDetalleCobro(nombre: 'X', monto: 1000, estado: e);
    final DateTime hoy = DateTime(2030, 2, 6);
    final DateTime pasada = DateTime(2030, 2, 1);
    final DateTime futura = DateTime(2030, 2, 20);
    String? t(DateTime fe, List<FilaDetalleCobro> l) => textoPersonasQuePagaron(fecha: fe, hoy: hoy, filas: l, moneda: Moneda.dop);
    expect(t(pasada, <FilaDetalleCobro>[f(EstadoDeAporte.confirmado), f(EstadoDeAporte.falta), f(EstadoDeAporte.falta)]),
        'Te han pagado 1 de 3 personas · RD\$1,000 de RD\$3,000');
    expect(t(pasada, <FilaDetalleCobro>[f(EstadoDeAporte.confirmado), f(EstadoDeAporte.confirmado), f(EstadoDeAporte.confirmado)]),
        'Ya te pagaron las 3 personas: RD\$3,000');
    expect(t(pasada, <FilaDetalleCobro>[f(EstadoDeAporte.falta), f(EstadoDeAporte.falta)]), '0 de 2 confirmados');
    expect(t(futura, <FilaDetalleCobro>[f(EstadoDeAporte.falta), f(EstadoDeAporte.falta)]), isNull);
    expect(t(pasada, <FilaDetalleCobro>[f(EstadoDeAporte.confirmado), f(EstadoDeAporte.porConfirmar), f(EstadoDeAporte.falta)]),
        'Te han pagado 1 de 3 personas · RD\$1,000 de RD\$3,000 · 1 espera que lo confirmes');
    expect(t(pasada, <FilaDetalleCobro>[f(EstadoDeAporte.porConfirmar), f(EstadoDeAporte.porConfirmar)]),
        '0 de 2 confirmados · 2 por confirmar');
    // 0.34.1 (J9): con las cifras de los pagos confirmados de esa fecha.
    FilaDetalleCobro g(EstadoDeAporte e) => FilaDetalleCobro(nombre: 'X', monto: 5000, estado: e);
    expect(
        t(pasada, <FilaDetalleCobro>[
          for (int i = 0; i < 9; i++) g(i < 3 ? EstadoDeAporte.confirmado : EstadoDeAporte.falta),
        ]),
        'Te han pagado 3 de 9 personas · RD\$15,000 de RD\$45,000');
    expect(t(pasada, <FilaDetalleCobro>[for (int i = 0; i < 9; i++) g(EstadoDeAporte.confirmado)]),
        'Ya te pagaron las 9 personas: RD\$45,000');
  });

  testWidgets('hoja con ganancia: «Lo que te queda» y la cuenta cierra en el mismo número', (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 150, 'neto': 1850, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 500, 'por_confirmar': 0,
      },
    ];
    f.respuestasRpc['detalle_de_cobro'] = <Object?>[
      <String, Object?>{'de_miembro_id': 'm-4', 'de_nombre': 'Beto R.', 'monto': 1500, 'estado': 'falta', 'cuando': null, 'sin_app': false},
      <String, Object?>{'de_miembro_id': 'm-1', 'de_nombre': 'Berta L.', 'monto': 500, 'estado': 'confirmado', 'cuando': '2030-02-10T10:00:00Z', 'sin_app': false},
    ];
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    expect(find.text('Lo que te queda'), findsOneWidget);
    expect(find.text('RD\$1,850'), findsNWidgets(2));
    expect(find.text('Te quedan'), findsOneWidget);
    expect(find.text('Los demás te pagan'), findsOneWidget);
    expect(find.text('RD\$2,000'), findsWidgets);
    expect(find.text('− RD\$150'), findsOneWidget);
    expect(find.textContaining('son la comisión de quien organiza'), findsOneWidget);
    expect(find.textContaining('Comisión de quien organiza ('), findsOneWidget);
    // La suma ya está arriba: no se repite.
    expect(find.text(textoComprobacionComision(1850, 150, moneda: Moneda.dop)), findsNothing);
    expect(textoComprobacionComision(1850, 150, moneda: Moneda.dop).replaceAll('\u00A0', ' '), 'RD\$1,850 + RD\$150 de comisión = RD\$2,000');
    await cerrar(tester);
  });
}
