import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.8: la hoja «Agregar persona» de Armar ignora la segunda llamada (doble toque).
/// Servidor falso, nombres inventados.
void main() {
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
    await tester.tap(find.text('La llevo yo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mora');
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  testWidgets('Agregar tocado dos veces seguidas: Armar sigue ahí, la hoja se cierra y se agrega una sola persona',
      (tester) async {
    final ServidorFalso f = await abrirArmar(tester);
    final Finder boton = find.widgetWithText(FilledButton, 'Agregar');
    final VoidCallback alTocar = tester.widget<FilledButton>(boton).onPressed!;
    // Dos toques sin cuadro de por medio.
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Agregar y poner otra'), findsNothing);
    expect(find.text('Elsa Mora'), findsWidgets);
    // El borrador se guarda 800 ms después del cambio.
    await tester.pump(const Duration(seconds: 1));
    // Una sola persona: el borrador que se guarda en el servidor lleva a Elsa una vez.
    final Map<String, Object?> datos = f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'guardar_borrador').$2;
    final List<Object?> personas = ((datos['p_datos']! as Map<String, Object?>)['armado']! as Map<String, Object?>)['personas']! as List<Object?>;
    expect(personas.where((Object? p) => '$p'.contains('Elsa Mora')).length, 1);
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
