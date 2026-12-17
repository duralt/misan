import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/persona_real.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, StorageException;
import 'package:misan/real/fallos.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/version/version.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.36.1: quien todavía no ha entrado (pantalla «Entrar») puede mandar el error desde la franja,
/// sin navegar y sin perder lo que escribía; quien ya entró sigue con «Reportar».
void main() {
  const String textoSin = 'Parece que algo falló. ¿Nos mandas el error?';
  const String textoCon = 'Parece que algo falló. ¿Quieres reportarlo?';
  const String textoEnviado = 'Enviado. Gracias por avisar.';
  const String textoFalla = 'No se pudo enviar. Prueba más tarde.';
  const String correo = 'maria.inventada@ejemplo.com';

  int veces(ServidorFalso f, String fn) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == fn).length;

  Map<String, Object?> datosDe(ServidorFalso f, String fn) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == fn).$2;

  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<ServidorFalso> sinSesion(WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    fallos.activo = true;
    fallos.pantalla = () => '/entrar';
    addTearDown(() => fallos.pantalla = () => '/');
    await abrir(tester, '/entrar');
    await tester.enterText(find.byType(TextField).first, correo);
    await tester.pump();
    return f;
  }

  String campo(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField).first).controller!.text;

  testWidgets('sin sesión: «Enviar» manda el reporte una vez, sin navegar, y la franja se va', (tester) async {
    final ServidorFalso f = await sinSesion(tester);
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false, funcion: 'mi_funcion', codigo: 'XX000'));
    await tester.pumpAndSettle();
    expect(find.text(textoSin), findsOneWidget);
    expect(find.text(textoCon), findsNothing);
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Enviar'), findsOneWidget);

    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();

    expect(veces(f, 'reportar_fallo_sin_sesion'), 1);
    final Map<String, Object?> d = datosDe(f, 'reportar_fallo_sin_sesion');
    expect(d['p_pantalla'], '/entrar');
    expect(d['p_version'], versionCompilada);
    expect(d['p_detalle'], contains('función: mi_funcion'));
    expect(d['p_detalle'], contains('mensaje: Se rompió'));
    // No navegó: sigue en «Entrar» con lo escrito.
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(campo(tester), correo);
    expect(find.text(textoEnviado), findsOneWidget);
    expect(find.text(textoSin), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text(textoEnviado), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(veces(f, 'reportar_fallo_sin_sesion'), 1);
    await cerrar(tester);
  });

  testWidgets('sin sesión: mientras envía, el botón dice «Enviando…» y no se puede tocar otra vez', (tester) async {
    final ServidorFalso f = await sinSesion(tester);
    f.demora = const Duration(seconds: 2);
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar'));
    await tester.pump();
    expect(find.text('Enviando…'), findsOneWidget);
    await tester.tap(find.text('Enviando…'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 3));
    expect(veces(f, 'reportar_fallo_sin_sesion'), 1);
    expect(find.text(textoEnviado), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await cerrar(tester);
  });

  testWidgets('sin sesión y el servidor falla: lo dice, se va y no sale otra franja', (tester) async {
    final ServidorFalso f = await sinSesion(tester);
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false));
    await tester.pumpAndSettle();
    // Pasa mucho tiempo: si el fallo al enviar se registrara, ya podría salir otra franja.
    final DateTime base = DateTime.now().add(const Duration(minutes: 10));
    fallos.ahora = () => base;
    f.fallarCon(ErrorDeServidor('Otro fallo al enviar', esRegla: false, funcion: 'reportar_fallo_sin_sesion', codigo: 'XX000'));
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();
    expect(find.text(textoFalla), findsOneWidget);
    expect(fallos.pendiente, isNull);
    expect(find.text(textoSin), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text(textoFalla), findsNothing);
    expect(find.text(textoSin), findsNothing);
    expect(fallos.pendiente, isNull);
    expect(campo(tester), correo);
    await cerrar(tester);
  });

  testWidgets('sin sesión: el detalle enviado no lleva el correo escrito ni el código', (tester) async {
    final ServidorFalso f = await sinSesion(tester);
    fallos.alExcepcion(StateError('falló con $correo y el código 123456'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();
    final String detalle = '${datosDe(f, 'reportar_fallo_sin_sesion')['p_detalle']}';
    expect(detalle, contains('pantalla: /entrar'));
    expect(detalle, isNot(contains(correo)));
    expect(detalle, isNot(contains('maria.inventada')));
    expect(detalle, isNot(contains('123456')));
    await cerrar(tester);
  });

  testWidgets('con sesión: sigue «¿Quieres reportarlo?» / «Reportar» y abre /reportar', (tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    fallos.activo = true;
    await abrir(tester, '/perfil');
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false));
    await tester.pumpAndSettle();
    expect(find.text(textoCon), findsOneWidget);
    expect(find.text(textoSin), findsNothing);
    expect(find.text('Reportar'), findsOneWidget);
    expect(find.text('Enviar'), findsNothing);
    await tester.tap(find.text('Reportar'));
    await tester.pumpAndSettle();
    expect(find.text('Reportar un problema'), findsOneWidget);
    expect(veces(f, 'reportar_fallo_sin_sesion'), 0);
    await cerrar(tester);
  });

  testWidgets('sin sesión y el servidor contesta «tope»: dice que no se pudo ahora, sin «Enviado» ni otra franja', (tester) async {
    final ServidorFalso f = await sinSesion(tester);
    f.respuestasRpc['reportar_fallo_sin_sesion'] = 'tope';
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo enviar ahora. Inténtalo más tarde.'), findsOneWidget);
    expect(find.text(textoEnviado), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('No se pudo enviar ahora. Inténtalo más tarde.'), findsNothing);
    expect(fallos.pendiente, isNull);
    expect(veces(f, 'reportar_fallo_sin_sesion'), 1);
    await cerrar(tester);
  });

  testWidgets('sin sesión y el servidor contesta «recibido» o nada: cuenta como enviado', (tester) async {
    final ServidorFalso f = await sinSesion(tester);
    f.respuestasRpc['reportar_fallo_sin_sesion'] = 'recibido';
    fallos.alErrorDelServidor(ErrorDeServidor('Se rompió', esRegla: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();
    expect(find.text(textoEnviado), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await cerrar(tester);
  });

  group('sesión que el servidor ya no reconoce', () {
    test('sin sesión, «sin permiso» (42501) y los 401/403 del almacén son sesión terminada', () {
      final ErrorDeServidor a = traducirError(PostgrestException(message: 'permission denied for table personas', code: '42501'), haySesion: false);
      expect(a.sesionVencida, isTrue);
      expect(a.mensaje, 'Tu sesión venció. Entra otra vez.');
      expect(traducirError(StorageException('x', statusCode: '401'), haySesion: false).sesionVencida, isTrue);
      expect(traducirError(StorageException('x', statusCode: '403'), haySesion: false).sesionVencida, isTrue);
    });

    test('con sesión, 42501 sigue siendo un fallo', () {
      final ErrorDeServidor a = traducirError(PostgrestException(message: 'permission denied', code: '42501'));
      expect(a.sesionVencida, isFalse);
      expect(esFalloDelServidor(a), isTrue);
      expect(traducirError(StorageException('x', statusCode: '401')).sesionVencida, isFalse);
    });

    testWidgets('en «Entrar», un error de «sin permiso» que llega tarde no abre franja', (tester) async {
      await sinSesion(tester);
      try {
        await vigilarSesion<void>(() async => throw traducirError(
            PostgrestException(message: 'permission denied for table personas', code: '42501'),
            haySesion: false));
      } on ErrorDeServidor {
        // esperado
      }
      await tester.pumpAndSettle();
      expect(fallos.pendiente, isNull);
      expect(find.text(textoSin), findsNothing);
      expect(find.text(textoCon), findsNothing);
      await cerrar(tester);
    });
  });

  group('cuenta borrada desde otro aparato', () {
    testWidgets('sin perfil y el servidor dice que la cuenta no existe: se cierra la sesión, sin franja', (tester) async {
      final ServidorFalso f = servidorConSesion();
      f.tablas['personas']!.clear();
      f.cuentaViva = false;
      prepararReal(f);
      fallos.activo = true;
      Object? error;
      try {
        await miPersona();
      } catch (e) {
        error = e;
      }
      expect(error, isA<ErrorDeServidor>());
      expect((error! as ErrorDeServidor).sesionVencida, isTrue);
      expect(sesionReal.actual, isNull);
      expect(sesionReal.aviso, 'Tu sesión venció. Entra otra vez.');
      expect(fallos.pendiente, isNull);
    });

    testWidgets('sin perfil pero la cuenta sigue viva: todo queda como hoy', (tester) async {
      final ServidorFalso f = servidorConSesion();
      f.tablas['personas']!.clear();
      prepararReal(f);
      Object? error;
      try {
        await miPersona();
      } catch (e) {
        error = e;
      }
      expect((error! as ErrorDeServidor).mensaje, 'No encontramos tu perfil. Inténtalo otra vez.');
      expect(sesionReal.actual, isNotNull);
    });
  });

  group('frenado (429)', () {
    test('Postgrest y Storage 429 se traducen a «Vas muy rápido» y marcados como frenado', () {
      for (final ErrorDeServidor e in <ErrorDeServidor>[
        traducirError(PostgrestException(message: 'Too Many Requests', code: '429')),
        traducirError(StorageException('Too Many Requests', statusCode: '429')),
      ]) {
        expect(e.mensaje, 'Vas muy rápido. Espera un momento e inténtalo otra vez.');
        expect(e.frenado, isTrue);
        expect(esFalloDelServidor(e), isFalse);
      }
    });

    test('nunca abre la franja, ni repetido', () {
      fallos.limpiar();
      fallos.activo = true;
      addTearDown(() {
        fallos.limpiar();
        fallos.activo = false;
      });
      final ErrorDeServidor e = traducirError(PostgrestException(message: 'Too Many Requests', code: '429'));
      fallos.alErrorDelServidor(e);
      fallos.alErrorDelServidor(e);
      fallos.alErrorDelServidor(e);
      expect(fallos.pendiente, isNull);
    });
  });

  group('fallos al pedir o verificar el código en «Entrar»', () {
    const String textoFallo500 = 'No pudimos enviar el código. Inténtalo en un momento.';

    Future<void> pedirCodigo(WidgetTester tester) async {
      await tester.tap(find.text('Enviarme el código'));
      await tester.pumpAndSettle();
    }

    Future<void> verificar(WidgetTester tester, String codigo) async {
      await tester.enterText(find.byType(TextField).first, codigo);
      await tester.pump();
      await tester.tap(find.text('Entrar').last);
      await tester.pumpAndSettle();
    }

    testWidgets('un fallo de verdad al pedir el código ofrece mandar el error, sin el correo', (tester) async {
      final ServidorFalso f = await sinSesion(tester);
      f.fallarCon(ErrorDeServidor(textoFallo500, esRegla: false, codigo: 'unexpected_failure'));
      await pedirCodigo(tester);
      expect(find.text(textoFallo500), findsOneWidget);
      expect(find.text(textoSin), findsOneWidget);
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'reportar_fallo_sin_sesion'), 1);
      final String detalle = '${datosDe(f, 'reportar_fallo_sin_sesion')['p_detalle']}';
      expect(detalle, contains(textoFallo500));
      expect(detalle, isNot(contains(correo)));
      await tester.pump(const Duration(seconds: 5));
      await cerrar(tester);
    });

    testWidgets('un fallo de verdad al verificar el código ofrece mandar el error', (tester) async {
      final ServidorFalso f = await sinSesion(tester);
      await pedirCodigo(tester);
      expect(find.textContaining('Escribe el código'), findsOneWidget);
      f.fallarCon(ErrorDeServidor(textoFallo500, esRegla: false, codigo: 'unexpected_failure'));
      await verificar(tester, '123456');
      expect(find.text(textoSin), findsOneWidget);
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'reportar_fallo_sin_sesion'), 1);
      expect('${datosDe(f, 'reportar_fallo_sin_sesion')['p_detalle']}', isNot(contains(correo)));
      await tester.pump(const Duration(seconds: 5));
      await cerrar(tester);
    });

    testWidgets('código equivocado dos veces seguidas: sin franja', (tester) async {
      await sinSesion(tester);
      await pedirCodigo(tester);
      await verificar(tester, '000000');
      await verificar(tester, '000000');
      expect(find.text('Código incorrecto o vencido.'), findsOneWidget);
      expect(find.text(textoSin), findsNothing);
      expect(fallos.pendiente, isNull);
      await cerrar(tester);
    });

    testWidgets('sin red o frenado (429), también repetido: sin franja', (tester) async {
      final ServidorFalso f = await sinSesion(tester);
      for (int i = 0; i < 2; i++) {
        f.fallarCon(ErrorDeServidor(textoSinConexion, sinRed: true));
        await pedirCodigo(tester);
        expect(find.text(textoSin), findsNothing);
      }
      for (int i = 0; i < 2; i++) {
        f.fallarCon(ErrorDeServidor('Vas muy rápido. Espera un momento e inténtalo otra vez.', frenado: true));
        await pedirCodigo(tester);
        expect(find.text(textoSin), findsNothing);
      }
      expect(fallos.pendiente, isNull);
      await cerrar(tester);
    });
  });
}
