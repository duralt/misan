import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails, FlutterExceptionHandler;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show archivosDescargados, fallarDescargas;
import 'package:misan/main.dart';
import 'package:misan/red_de_seguridad.dart';
import 'package:misan/tema.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';

/// 0.32.1: una descarga que falla lo dice (y no dice «Descargamos»); un error de un toque no deja la
/// pantalla muda; y en el paso a paso un valor por defecto no se pinta marcado.
void main() {
  Future<void> abrir(WidgetTester tester, String ruta, {bool real = false}) async {
    if (real) prepararReal(servidorConSesion());
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  group('descargas', () {
    tearDown(() => fallarDescargas = false);

    testWidgets('si el navegador la niega: aviso de fallo, sin «Descargamos», y se puede volver a tocar', (WidgetTester tester) async {
      await abrir(tester, '/nuevo', real: true);
      await tocarTexto(tester, 'Traerlo de Excel');
      fallarDescargas = true;
      archivosDescargados.clear();
      await tocarTexto(tester, 'Todavía no: descargar la plantilla');
      expect(find.text('No se pudo descargar el archivo. Inténtalo de nuevo.'), findsOneWidget);
      expect(find.textContaining('Listo: descargamos'), findsNothing);
      expect(find.textContaining('Llénalo con Nombre'), findsNothing);
      // La pantalla sigue viva: el segundo toque funciona.
      fallarDescargas = false;
      await tocarTexto(tester, 'Todavía no: descargar la plantilla');
      expect(archivosDescargados.length, 1);
      expect(find.text('Listo: descargamos MiSan - plantilla.xlsx. Búscalo en Descargas (en iPhone, app Archivos).'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('red de seguridad', () {
    testWidgets('un botón cuya acción lanza muestra «Algo salió mal» y el segundo toque funciona', (WidgetTester tester) async {
      final FlutterExceptionHandler? antes = FlutterError.onError;
      addTearDown(() {
        FlutterError.onError = antes;
        olvidarAvisoDeFallo();
      });
      olvidarAvisoDeFallo();
      instalarRedDeSeguridad();
      // Lo que llega a la consola de la prueba no la tumba: el aviso es lo que se mira.
      final FlutterExceptionHandler? mia = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails d) => mia!(FlutterErrorDetails(exception: d.exception));
      int toques = 0;
      await tester.pumpWidget(MaterialApp(
        scaffoldMessengerKey: claveAvisos,
        home: Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () {
                toques++;
                if (toques == 1) throw StateError('falla en el toque');
              },
              child: const Text('Tocar'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Tocar'));
      await tester.pump();
      expect(tester.takeException(), isNotNull);
      expect(find.text('Algo salió mal. Inténtalo de nuevo.'), findsOneWidget);
      await tester.tap(find.text('Tocar'));
      await tester.pump();
      expect(toques, 2);
      await tester.pump(const Duration(seconds: 9));
    });
  });

  group('paso a paso: marcas', () {
    testWidgets('un valor por defecto no lleva ✓ ni «Seguir»; al volver con «Atrás» sí', (WidgetTester tester) async {
      await abrir(tester, '/nuevo');
      await tocarTexto(tester, 'Crear un san');
      await escribirCampo(tester, 'Nombre del san', 'San de prueba');
      await seguirPregunta(tester);
      expect(find.text('¿Todos llevan lo mismo?'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Seguir'), findsNothing);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('¿Todos llevan lo mismo?'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Seguir'), findsOneWidget);
      await seguirPregunta(tester);
      expect(find.text('¿De cuánto es la cuota de cada persona?'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('cada pregunta de opciones: sin ✓ al llegar y con «Seguir» cuando algo está marcado', (WidgetTester tester) async {
      await abrir(tester, '/nuevo');
      await llegarAlResumen(tester, pararEnComision: true);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Seguir'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('«¿Cuándo se rifa?» en real no se pregunta: va en el resumen con su explicación', (WidgetTester tester) async {
      await abrir(tester, '/nuevo', real: true);
      await llegarAlResumen(tester, orden: 'Se rifa en cada entrega', pararEnComision: true);
      expect(find.text('¿Cuándo se rifa?'), findsNothing);
      expect(find.text('¿Cobras comisión por organizar?'), findsOneWidget);
      await tocarTexto(tester, 'No');
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.text('¿Cuándo se rifa?'), findsOneWidget);
      expect(find.textContaining('Cuando se reúna el dinero'), findsOneWidget);
      await cerrar(tester);
    });
  });
}
