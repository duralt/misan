import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.8: la hoja «Agregar persona» de Armar ignora la segunda llamada (doble toque).
/// Servidor falso, nombres inventados.
void main() {
  Future<void> abrirArmar(WidgetTester tester) async {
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
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-9'));
    await tester.pumpAndSettle();
    final Finder ir = find.text('Agregar personas').evaluate().isNotEmpty
        ? find.text('Agregar personas')
        : find.text('Personas y fechas');
    await tester.ensureVisible(ir.first);
    await tester.pumpAndSettle();
    await tester.tap(ir.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar persona').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mora');
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  testWidgets('Agregar tocado dos veces seguidas: Armar sigue ahí, la hoja se cierra y se agrega una sola persona',
      (tester) async {
    await abrirArmar(tester);
    final Finder boton = find.widgetWithText(FilledButton, 'Agregar');
    final VoidCallback alTocar = tester.widget<FilledButton>(boton).onPressed!;
    // Dos toques sin cuadro de por medio.
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Agregar y poner otra'), findsNothing);
    // Una sola persona agregada: falta 1 de los 3 números.
    expect(find.text('Falta 1 número por repartir. Puedes agregar a esa persona después.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Agregar y poner otra» tocado dos veces seguidas: Armar sigue ahí y se agrega una sola persona',
      (tester) async {
    await abrirArmar(tester);
    final VoidCallback alTocar =
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Agregar y poner otra')).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    // La hoja sigue abierta para poner a otra persona, vacía.
    expect(find.text('Agregar y poner otra'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Guardar» de la hoja de una persona tocado dos veces seguidas: Armar sigue ahí', (tester) async {
    await abrirArmar(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elsa Mora').first);
    await tester.pumpAndSettle();
    final VoidCallback alTocar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar')).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Guardar'), findsNothing);
    await cerrar(tester);
  });
}
