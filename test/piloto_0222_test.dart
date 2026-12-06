import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/fallos.dart';
import 'package:misan/real/opiniones.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.2: franja «Parece que algo falló» y la hoja «¿Cómo te ha ido con MiSan?».
void main() {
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

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  // ---------- 5. fallos ----------

  group('servicio de fallos', () {
    setUp(() {
      fallos.limpiar();
      fallos.activo = true;
    });
    tearDown(() {
      fallos.limpiar();
      fallos.activo = false;
    });

    ErrorDeServidor falla([String m = 'Falló algo']) => ErrorDeServidor(m, esRegla: false, funcion: 'unir', codigo: '500');

    test('un fallo del servidor ofrece la franja y trae solo ruta, función, código y mensaje', () {
      fallos.pantalla = () => '/pagos';
      fallos.alErrorDelServidor(falla());
      expect(fallos.pendiente, isNotNull);
      expect(fallos.pendiente!.detalle('0.22.2'),
          'pantalla: /pagos\nversión: 0.22.2\nfunción: unir\ncódigo: 500\nmensaje: Falló algo');
    });

    test('sin red, sesión vencida, función inexistente y reglas no ofrecen nada', () {
      fallos.alErrorDelServidor(ErrorDeServidor('x', sinRed: true, esRegla: false));
      fallos.alErrorDelServidor(ErrorDeServidor('x', sesionVencida: true, esRegla: false));
      fallos.alErrorDelServidor(ErrorDeServidor('x', funcionNoExiste: true, esRegla: false));
      fallos.alErrorDelServidor(ErrorDeServidor('Llegaste al tope de hoy (5).'));
      expect(fallos.pendiente, isNull);
    });

    test('la misma regla dos veces seguidas sí se ofrece', () {
      fallos.alErrorDelServidor(ErrorDeServidor('Regla uno'));
      expect(fallos.pendiente, isNull);
      fallos.alErrorDelServidor(ErrorDeServidor('Regla uno'));
      expect(fallos.pendiente, isNotNull);
    });

    test('como máximo una franja por minuto y «No» no repite el mismo fallo', () {
      DateTime t = DateTime(2030, 1, 1, 10);
      fallos.ahora = () => t;
      fallos.alErrorDelServidor(falla('Uno'));
      fallos.descartar();
      expect(fallos.pendiente, isNull);
      t = t.add(const Duration(minutes: 2));
      fallos.alErrorDelServidor(falla('Uno'));
      expect(fallos.pendiente, isNull);
      fallos.alErrorDelServidor(falla('Dos'));
      expect(fallos.pendiente, isNotNull);
      fallos.descartar();
      t = t.add(const Duration(seconds: 20));
      fallos.alErrorDelServidor(falla('Tres'));
      expect(fallos.pendiente, isNull);
      fallos.ahora = DateTime.now;
    });

    test('el mensaje se corta a 2000 caracteres', () {
      fallos.alErrorDelServidor(falla('a' * 3000));
      expect(fallos.pendiente!.mensaje.length, 2000);
      expect(fallos.pendiente!.detalle('v').length, lessThanOrEqualTo(2000));
    });

    test('una excepción de la app también se ofrece', () {
      fallos.alExcepcion(StateError('se rompió'));
      expect(fallos.pendiente, isNotNull);
      expect(fallos.pendiente!.deLaApp, isTrue);
    });
  });

  testWidgets('franja tras un fallo: «Reportar» abre el reporte y manda p_detalle y p_origen', (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    prepararReal(f);
    fallos.activo = true;
    await abrir(tester, '/inicio');
    f.fallarCon(ErrorDeServidor('Se rompió', esRegla: false, funcion: 'mis_sanes', codigo: 'XX000'));
    try {
      await vigilarSesion(() => servidor.rpc('cualquier_funcion'));
    } on ErrorDeServidor {
      // esperado
    }
    await tester.pumpAndSettle();
    expect(find.text('Parece que algo falló. ¿Quieres reportarlo?'), findsOneWidget);
    expect(find.text('Reportar'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    await tester.tap(find.text('Reportar'));
    await tester.pumpAndSettle();
    expect(find.text('Parece que algo falló. ¿Quieres reportarlo?'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Se cerró sola la lista');
    await tester.pump();
    await tester.tap(find.text('Enviar reporte'));
    await tester.pumpAndSettle();
    expect(veces(f, 'reportar_problema'), 1);
    final Map<String, Object?> d = datosDe(f, 'reportar_problema');
    expect(d['p_origen'], 'error');
    expect(d['p_detalle'], contains('función: mis_sanes'));
    expect(d['p_detalle'], contains('mensaje: Se rompió'));
    await cerrar(tester);
  });

  testWidgets('franja: «No» la quita y no manda nada', (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    prepararReal(f);
    fallos.activo = true;
    await abrir(tester, '/inicio');
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false));
    await tester.pumpAndSettle();
    expect(find.text('Parece que algo falló. ¿Quieres reportarlo?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('Parece que algo falló. ¿Quieres reportarlo?'), findsNothing);
    expect(veces(f, 'reportar_problema'), 0);
    await cerrar(tester);
  });

  // ---------- 6. opiniones ----------

  group('opinionToca', () {
    final DateTime ahora = DateTime(2030, 3, 1);
    test('cuenta con menos de 3 días: no', () {
      expect(
          opinionToca(
              cuentaCreada: ahora.subtract(const Duration(days: 2)), ultimaOpinion: null, ultimoAhoraNo: null, ahora: ahora),
          isFalse);
    });
    test('cuenta de 3 días y sin opinión previa: sí', () {
      expect(
          opinionToca(
              cuentaCreada: ahora.subtract(const Duration(days: 3)), ultimaOpinion: null, ultimoAhoraNo: null, ahora: ahora),
          isTrue);
    });
    test('opinó hace menos de 30 días o dijo «Ahora no» hace menos de 30 días: no', () {
      final DateTime vieja = ahora.subtract(const Duration(days: 90));
      expect(
          opinionToca(
              cuentaCreada: vieja, ultimaOpinion: ahora.subtract(const Duration(days: 29)), ultimoAhoraNo: null, ahora: ahora),
          isFalse);
      expect(
          opinionToca(
              cuentaCreada: vieja, ultimaOpinion: null, ultimoAhoraNo: ahora.subtract(const Duration(days: 10)), ahora: ahora),
          isFalse);
      expect(
          opinionToca(
              cuentaCreada: vieja, ultimaOpinion: ahora.subtract(const Duration(days: 31)), ultimoAhoraNo: null, ahora: ahora),
          isTrue);
    });
    test('con franja de fallo reciente o sin fecha de cuenta: no', () {
      final DateTime vieja = ahora.subtract(const Duration(days: 90));
      expect(opinionToca(cuentaCreada: vieja, ultimaOpinion: null, ultimoAhoraNo: null, ahora: ahora, franjaReciente: true),
          isFalse);
      expect(opinionToca(cuentaCreada: null, ultimaOpinion: null, ultimoAhoraNo: null, ahora: ahora), isFalse);
    });
  });

  ServidorFalso conCuenta({int diasDeCuenta = 20}) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['personas']!.first['creada'] =
        DateTime.now().subtract(Duration(days: diasDeCuenta)).toUtc().toIso8601String();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mi_ultima_opinion'] = null;
    return f;
  }

  testWidgets('tras un momento bueno, al volver a una pantalla principal sale la hoja y se manda la opinión',
      (tester) async {
    final ServidorFalso f = conCuenta();
    prepararReal(f);
    await abrir(tester, '/inicio');
    opiniones.momentoBueno('cuota_pagada');
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo te ha ido con MiSan?'), findsOneWidget);
    expect(find.text('Ahora no'), findsOneWidget);
    // Sin nota, el botón no manda nada.
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar mi opinión')).onPressed, isNull);
    await tester.tap(find.text('4 · Bien'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Todo claro');
    await tester.tap(find.text('Enviar mi opinión'));
    await tester.pumpAndSettle();
    expect(veces(f, 'opinar'), 1);
    final Map<String, Object?> d = datosDe(f, 'opinar');
    expect(d['p_puntaje'], 4);
    expect(d['p_comentario'], 'Todo claro');
    expect(d['p_momento'], 'cuota_pagada');
    expect(d['p_version'], isNotNull);
    expect(find.text('Gracias por tu opinión.'), findsOneWidget);
    // Una sola vez por sesión.
    opiniones.momentoBueno('pago_confirmado');
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo te ha ido con MiSan?'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«Ahora no» guarda la marca y no manda nada', (tester) async {
    final ServidorFalso f = conCuenta();
    prepararReal(f);
    await abrir(tester, '/inicio');
    opiniones.momentoBueno('san_empezado');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(veces(f, 'opinar'), 0);
    expect(opiniones.preguntadaEnSesion, isTrue);
    await cerrar(tester);
  });

  testWidgets('cuenta de menos de 3 días: no se pregunta', (tester) async {
    final ServidorFalso f = conCuenta(diasDeCuenta: 1);
    prepararReal(f);
    await abrir(tester, '/inicio');
    opiniones.momentoBueno('cuota_pagada');
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo te ha ido con MiSan?'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('si opinó hace poco, no se pregunta', (tester) async {
    final ServidorFalso f = conCuenta();
    f.respuestasRpc['mi_ultima_opinion'] = DateTime.now().subtract(const Duration(days: 5)).toUtc().toIso8601String();
    prepararReal(f);
    await abrir(tester, '/inicio');
    opiniones.momentoBueno('cuota_pagada');
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo te ha ido con MiSan?'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('si mi_ultima_opinion no existe en el servidor, no se pregunta', (tester) async {
    final ServidorFalso f = conCuenta();
    prepararReal(f);
    await abrir(tester, '/inicio');
    f.fallarCon(ErrorDeServidor('no existe', funcionNoExiste: true));
    opiniones.momentoBueno('cuota_pagada');
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo te ha ido con MiSan?'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Perfil → Ayuda → «Opinar sobre MiSan» abre la hoja sin condiciones', (tester) async {
    final ServidorFalso f = conCuenta(diasDeCuenta: 0);
    prepararReal(f);
    await abrir(tester, '/perfil');
    await tester.scrollUntilVisible(find.text('Opinar sobre MiSan'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Opinar sobre MiSan'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo te ha ido con MiSan?'), findsOneWidget);
    await tester.tap(find.text('5 · Muy bien'));
    await tester.pump();
    await tester.tap(find.text('Enviar mi opinión'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'opinar')['p_puntaje'], 5);
    expect(datosDe(f, 'opinar').containsKey('p_momento'), isFalse);
    await cerrar(tester);
  });

  testWidgets('admin: reporte de la app con «Error de la app» y «Ver detalle»; pestaña Opiniones con resumen',
      (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['soy_admin'] = true;
    f.respuestasRpc['reportes_para_revisar'] = <Object?>[
      <String, Object?>{
        'id': 'r-1',
        'creado': '2030-01-02T10:00:00Z',
        'texto': 'Se cerró sola la lista',
        'pantalla': '/inicio',
        'version': '0.22.2',
        'estado': 'abierto',
        'de_nombre': 'Elsa Mora',
        'detalle': 'pantalla: /inicio\nfunción: mis_sanes',
        'origen': 'error',
      },
    ];
    f.respuestasRpc['resumen_opiniones'] = <Object?>[
      <String, Object?>{'cuantas': 2, 'promedio': 4.5, 'con_1': 0, 'con_2': 0, 'con_3': 0, 'con_4': 1, 'con_5': 1},
    ];
    f.respuestasRpc['opiniones_para_revisar'] = <Object?>[
      <String, Object?>{
        'creado': '2030-01-02T10:00:00Z',
        'puntaje': 5,
        'comentario': 'Muy clara',
        'momento': 'cuota_pagada',
        'version': '0.22.2',
        'de_nombre': 'Elsa Mora',
      },
    ];
    prepararReal(f);
    await abrir(tester, '/inicio');
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/admin/reportes');
    await tester.pumpAndSettle();
    expect(find.text('Error de la app'), findsOneWidget);
    expect(find.text('función: mis_sanes'), findsNothing);
    await tester.tap(find.text('Ver detalle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('función: mis_sanes'), findsOneWidget);
    await tester.tap(find.text('Opiniones'));
    await tester.pumpAndSettle();
    expect(find.text('Promedio 4.5 de 5 · 2 opiniones'), findsOneWidget);
    expect(find.text('5 de 5 · Muy bien'), findsOneWidget);
    expect(find.text('Muy clara'), findsOneWidget);
    expect(find.textContaining('tras pagar una cuota'), findsOneWidget);
    await cerrar(tester);
  });
}
