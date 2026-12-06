import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/admin_real.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.5: la administración sale de la campana y vive en /admin.
void main() {
  List<(String, Map<String, Object?>)> llamadas(ServidorFalso f, String fn) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == fn).toList();

  test('textos del resumen con singular y plural', () {
    expect(const ResumenAdmin(reportesPersonas: 2, erroresApp: 5, opiniones7Dias: 1).texto,
        '2 reportes de personas · 5 errores de la app · 1 opinión esta semana');
    expect(const ResumenAdmin(reportesPersonas: 1, erroresApp: 1, opiniones7Dias: 3).texto,
        '1 reporte de personas · 1 error de la app · 3 opiniones esta semana');
    expect(const ResumenAdmin(reportesPersonas: 0, erroresApp: 0, opiniones7Dias: 0).texto, 'Nada pendiente');
  });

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

  testWidgets('Perfil: una fila «Administración de MiSan» con el resumen y punto en la pestaña', (tester) async {
    final ServidorFalso f = conAdmin();
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.text('Administración de MiSan'), findsOneWidget);
    expect(find.text('2 reportes de personas · 5 errores de la app · 1 opinión esta semana'), findsOneWidget);
    expect(find.bySemanticsLabel('Hay algo pendiente en Administración'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin reportes de personas no hay punto; quien no administra no ve nada y /admin lo devuelve', (tester) async {
    final ServidorFalso f = conAdmin(personas: 0);
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.bySemanticsLabel('Hay algo pendiente en Administración'), findsNothing);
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

  testWidgets('/admin: cada sección pide lo correcto y el interruptor manda p_con_prueba', (tester) async {
    final ServidorFalso f = conAdmin();
    prepararReal(f);
    await abrir(tester, '/perfil');
    await tester.tap(find.text('Administración de MiSan'));
    await tester.pumpAndSettle();
    expect(find.text('Personas (2)'), findsOneWidget);
    expect(find.text('Errores de la app (5)'), findsOneWidget);
    expect(find.text('Opiniones (1)'), findsOneWidget);
    Map<String, Object?> ultima(String fn) => llamadas(f, fn).last.$2;
    expect(ultima('reportes_para_revisar'), <String, Object?>{'p_estado': 'abierto', 'p_limite': 100, 'p_origen': 'persona'});
    expect(find.textContaining('Prueba'), findsWidgets);
    await tester.tap(find.text('Errores de la app (5)'));
    await tester.pumpAndSettle();
    expect(ultima('reportes_para_revisar')['p_origen'], 'error');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(ultima('reportes_para_revisar')['p_con_prueba'], true);
    await tester.tap(find.text('Opiniones (1)'));
    await tester.pumpAndSettle();
    expect(ultima('opiniones_para_revisar')['p_con_prueba'], true);
    expect(ultima('resumen_opiniones')['p_con_prueba'], true);
    await cerrar(tester);
  });
}
