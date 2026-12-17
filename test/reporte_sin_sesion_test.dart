import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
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
    expect(find.text('Tu correo'), findsOneWidget);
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
}
