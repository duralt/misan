import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

  for (final String ruta in <String>['/inicio', '/sanes']) {
    for (final bool conSanes_ in <bool>[false, true]) {
      testWidgets('«Calculadora» sale en $ruta ${conSanes_ ? 'con' : 'sin'} sanes y abre una sola pantalla',
          (tester) async {
        await abrir(tester, conSanes_ ? conSanes() : servidorConSesion(), ruta);
        expect(boton(), findsOneWidget);
        final VoidCallback alTocar = tester.widget<OutlinedButton>(boton()).onPressed!;
        alTocar();
        alTocar();
        await tester.pumpAndSettle();
        expect(find.byType(PantallaCalculadora), findsOneWidget);
        await cerrar(tester);
      });
    }
  }

  testWidgets('en la barra de Inicio hay un ícono «Calculadora» junto al «+»', (tester) async {
    await abrir(tester, conSanes(), '/inicio');
    expect(find.byTooltip('Nuevo san'), findsOneWidget);
    expect(find.byTooltip('Calculadora'), findsOneWidget);
    await tester.tap(find.byTooltip('Calculadora'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaCalculadora), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en «Nuevo san» el enlace a la calculadora está antes del primer campo y no al final', (tester) async {
    await abrir(tester, servidorConSesion(), '/nuevo');
    const String texto = '¿Solo quieres ver los números? Abre la calculadora';
    expect(find.text(texto), findsOneWidget);
    expect(find.text('Solo quiero calcular'), findsNothing);
    final double enlace = tester.getTopLeft(find.text(texto)).dy;
    final double campo = tester.getTopLeft(find.widgetWithText(TextField, 'Nombre del san')).dy;
    expect(enlace, lessThan(campo));
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaCalculadora), findsOneWidget);
    await cerrar(tester);
  });
}
