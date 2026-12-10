import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:misan/main.dart';
import 'package:misan/real/fallos.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/servidor/servidor_supabase.dart';
import 'package:misan/widgets/franja_fallo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// Lo que el navegador lanza sin internet: un `ClientException` de `http`. En la web compilada su
/// nombre de tipo queda abreviado (aquí un nombre cualquiera), así que no se puede reconocer por el texto.
class _ClienteSinRed implements ClientException {
  @override
  String get message => 'Failed to fetch';

  @override
  Uri? get uri => null;

  @override
  String toString() => 'ClientException: Failed to fetch';
}

/// 0.22.9: sin internet no sale la franja de fallo, la franja se va sola y el doble toque en hojas.
void main() {
  const String textoRed = 'No hay conexión a internet. Revisa tu señal e inténtalo de nuevo.';
  const String textoBannerArmar = 'Sin conexión: tus cambios se guardarán cuando vuelva la señal.';
  const String franjaTexto = 'Parece que algo falló. ¿Quieres reportarlo?';

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  ErrorDeServidor sinRed() => traducirError(_ClienteSinRed());

  // ---------- 1. sin internet ----------

  test('un ClientException (sin internet en el navegador) es «sin red» aunque su tipo tenga otro nombre', () {
    final ErrorDeServidor r = sinRed();
    expect(r.sinRed, isTrue);
    expect(r.mensaje, textoRed);
    expect(esFalloDelServidor(r), isFalse);
  });

  group('sin internet en cada acción', () {
    Future<ServidorFalso> abrirArmar(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ServidorFalso f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(
          id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null,
          medios: false, estado: 'formando', organizadoraId: 'p-1'));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
      prepararReal(f);
      fallos.activo = true;
      await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-9'));
      await tester.pumpAndSettle();
      final Finder ir = find.text('Agregar personas').evaluate().isNotEmpty
          ? find.text('Agregar personas')
          : find.text('Personas y fechas');
      await tester.ensureVisible(ir.first);
      await tester.pumpAndSettle();
      await tester.tap(ir.first);
      await tester.pumpAndSettle();
      return f;
    }

    Future<void> escribirYAgregar(WidgetTester tester, ServidorFalso f, {bool sinRedAhora = false}) async {
      await tester.tap(find.text('Agregar persona').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('La llevo yo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mora');
      await tester.pumpAndSettle();
      if (sinRedAhora) f.fallarCon(sinRed());
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();
      // El borrador se guarda 800 ms después del cambio.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    testWidgets('agregar una persona sin internet: mensaje claro, sin franja, Armar sigue y la persona queda', (tester) async {
      final ServidorFalso f = await abrirArmar(tester);
      await escribirYAgregar(tester, f, sinRedAhora: true);
      // Armar lo dice con su aviso fijo (0.22.12) y no ofrece reportar.
      expect(find.text(textoBannerArmar), findsOneWidget);
      expect(find.text(franjaTexto), findsNothing);
      expect(find.text('Armar el san'), findsOneWidget);
      expect(find.text('Elsa Mora'), findsWidgets);
      await cerrar(tester);
    });

    testWidgets('quitar una persona sin internet: mensaje claro, sin franja, Armar sigue', (tester) async {
      final ServidorFalso f = await abrirArmar(tester);
      await escribirYAgregar(tester, f);
      f.fallarCon(sinRed());
      await tester.tap(find.text('Elsa Mora').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Quitar del san'));
      await tester.tap(find.text('Quitar del san'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      // Primero se ve «ya no está»; el aviso de conexión sale justo después.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(textoBannerArmar), findsOneWidget);
      expect(find.text(franjaTexto), findsNothing);
      expect(find.text('Armar el san'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('crear el san sin internet: mensaje claro, sin franja, se sigue en Nuevo san', (tester) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      fallos.activo = true;
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'San de prueba');
      await tester.enterText(find.widgetWithText(TextField, 'Cuota en RD\$'), '1000');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      f.fallarCon(sinRed());
      await tester.tap(find.text('Crear san'));
      await tester.pumpAndSettle();
      expect(find.text(textoRed), findsOneWidget);
      expect(find.text(franjaTexto), findsNothing);
      expect(find.text('Crear san'), findsOneWidget);
      await cerrar(tester);
    });
  });

  // ---------- 2. la franja se va sola ----------

  group('la franja de fallo se va sola', () {
    setUp(() {
      fallos.limpiar();
      fallos.activo = true;
    });
    tearDown(() {
      fallos.limpiar();
      fallos.activo = false;
    });

    testWidgets('a los 11 s sigue y a los 12 s se va; ese fallo puede volver a ofrecerse', (tester) async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      fallos.activo = true;
      DateTime t = DateTime(2030, 1, 1, 10);
      fallos.ahora = () => t;
      addTearDown(() => fallos.ahora = DateTime.now);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      fallos.alExcepcion(StateError('se rompió'));
      await tester.pump();
      expect(find.text(franjaTexto), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
      expect(find.text(franjaTexto), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(franjaTexto), findsNothing);
      expect(fallos.pendiente, isNull);
      // Irse sola no es «No»: pasado el minuto, el mismo fallo se ofrece otra vez.
      t = t.add(const Duration(minutes: 2));
      fallos.alExcepcion(StateError('se rompió'));
      await tester.pump();
      expect(find.text(franjaTexto), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('al cambiar de pantalla la franja desaparece', (tester) async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      fallos.activo = true;
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      fallos.alExcepcion(StateError('se rompió'));
      await tester.pump();
      expect(find.text(franjaTexto), findsOneWidget);
      claveNavegador.currentState!.pushNamed('/perfil');
      await tester.pumpAndSettle();
      expect(find.text(franjaTexto), findsNothing);
      await cerrar(tester);
    });
  });
}
