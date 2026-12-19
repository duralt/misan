import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'nuevo_ayuda.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/calculadora.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.23.2: «Calculadora» siempre a la vista junto a «Nuevo san». Siempre con Inicio debajo.
void main() {
  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    if (ruta != '/inicio') {
      claveNavegador.currentState!.pushNamed(ruta);
      await tester.pumpAndSettle();
    }
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  ServidorFalso conSanes() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    return f;
  }

  Finder boton() => find.ancestor(of: find.text('Calculadora'), matching: find.bySubtype<OutlinedButton>());

  /// F24: en Inicio sin sanes, «Calculadora» pasa a ser un enlace al pie del bloque «Empieza tu primer san».
  Finder enlace() => find.ancestor(of: find.text('Probar números en la calculadora'), matching: find.bySubtype<TextButton>());

  for (final String ruta in <String>['/inicio', '/sanes']) {
    for (final bool conSanes_ in <bool>[false, true]) {
      testWidgets('«Calculadora» sale en $ruta ${conSanes_ ? 'con' : 'sin'} sanes y abre una sola pantalla',
          (tester) async {
        await abrir(tester, conSanes_ ? conSanes() : servidorConSesion(), ruta);
        final bool comoEnlace = ruta == '/inicio' && !conSanes_;
        expect(comoEnlace ? enlace() : boton(), findsOneWidget);
        final VoidCallback alTocar =
            comoEnlace ? tester.widget<TextButton>(enlace()).onPressed! : tester.widget<OutlinedButton>(boton()).onPressed!;
        alTocar();
        alTocar();
        await tester.pumpAndSettle();
        expect(find.byType(PantallaCalculadora), findsOneWidget);
        await cerrar(tester);
      });
    }
  }

  testWidgets('en Inicio hay «Calculadora» junto a «Unirme con un código», y «Ver todos» junto a «Tus sanes»', (tester) async {
    await abrir(tester, conSanes(), '/inicio');
    expect(find.widgetWithText(TextButton, 'Ver todos'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Calculadora'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Calculadora'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Calculadora'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaCalculadora), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en «Nuevo san» la calculadora es una de las primeras opciones', (tester) async {
    await abrir(tester, servidorConSesion(), '/nuevo');
    const String texto = 'Calcular un san primero';
    expect(find.text(texto), findsOneWidget);
    expect(find.text('Solo quiero calcular'), findsNothing);
    final double enlace = tester.getTopLeft(find.text(texto)).dy;
    final double excel = tester.getTopLeft(find.text('Traerlo de Excel')).dy;
    expect(enlace, lessThan(excel));
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaCalculadora), findsOneWidget);
    await cerrar(tester);
  });
}
