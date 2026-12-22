import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.11: el doble toque, de raíz. Servidor lento y dos toques antes de que responda.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  /// Abre Inicio y encima el san [id] (si se cerraran dos rutas, se vería).
  Future<void> abrirSan(WidgetTester tester, String id) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/san/$id');
    await tester.pumpAndSettle();
  }

  ServidorFalso conSan() {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1),
    ];
    return f;
  }

  Future<void> doble(WidgetTester tester, Finder boton) async {
    final VoidCallback alTocar = tester.widget<FilledButton>(boton).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
  }

  testWidgets('«Cambiar el nombre» → Guardar tocado dos veces: el san sigue y se cambia una vez', (tester) async {
    final ServidorFalso f = conSan();
    f.tablas['sanes']![0]['estado'] = 'activo';
    f.tablas['fechas'] = <Map<String, Object?>>[filaFecha('f-1', 's-1', 1, '2030-01-15')];
    prepararReal(f);
    await abrirSan(tester, 's-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar el nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'San del barrio');
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 300);
    await doble(tester, find.widgetWithText(FilledButton, 'Guardar'));
    expect(veces(f, 'cambiar_san'), 1);
    expect(rutaVisible.value, '/san/s-1');
    await cerrar(tester);
  });

  testWidgets('«Editar el san» → «Guardar cambios» tocado dos veces: el san sigue y se cambia una vez', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrirSan(tester, 's-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar el san'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'San del barrio');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar y volver'));
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 300);
    await doble(tester, find.widgetWithText(FilledButton, 'Guardar cambios'));
    expect(veces(f, 'editar_san'), 1);
    expect(rutaVisible.value, '/san/s-1');
    await cerrar(tester);
  });

  testWidgets('«Empezar el san» → Empezar tocado dos veces: el san sigue y se activa una vez', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        id: 's-9', modalidad: 'igual', cupo: 2, numerosPorFecha: 1, tope: null, medios: false,
        estado: 'formando', organizadoraId: 'p-1'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-8', 's-9', 'p-5', 'Elsa Mora', 1),
    ];
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-1', 's-9', 1, '2030-01-15'),
      filaFecha('f-2', 's-9', 2, '2030-02-15'),
    ];
    f.tablas['cobros'] = <Map<String, Object?>>[
      filaCobro('c-1', 'f-1', 'm-9', 1),
      filaCobro('c-2', 'f-2', 'm-8', 1),
    ];
    prepararReal(f);
    await abrirSan(tester, 's-9');
    await tester.tap(find.text('Empezar el san'));
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 300);
    await doble(tester, find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Empezar')));
    expect(veces(f, 'activar_san'), 1);
    expect(rutaVisible.value, '/san/s-9');
    await cerrar(tester);
  });

  // ---------- prueba guardiana ----------

  test('ningún archivo de lib/pantallas/real cierra con un pop() directo: todo pasa por cerrarUnaVez', () {
    // Excepciones: ninguna por ahora. Si alguna hiciera falta, va aquí con su motivo.
    const Set<String> excepciones = <String>{};
    final List<String> malos = <String>[];
    for (final FileSystemEntity e in Directory('lib/pantallas/real').listSync()) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final String nombre = e.path.split('/').last;
      if (excepciones.contains(nombre)) continue;
      final List<String> lineas = e.readAsLinesSync();
      for (int i = 0; i < lineas.length; i++) {
        final String l = lineas[i];
        if (l.trimLeft().startsWith('//')) continue;
        if (RegExp(r'\.pop\(').hasMatch(l)) malos.add('$nombre:${i + 1}: ${l.trim()}');
      }
    }
    expect(malos, isEmpty, reason: 'Usa cerrarUnaVez(context[, resultado]) de lib/widgets/cerrar_hoja.dart.');
  });
}
