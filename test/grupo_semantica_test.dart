import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/widgets/grupo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.36.1: en el árbol de lectura el título de un grupo no se funde con su única fila.
void main() {
  Widget grupo(List<Widget> filas) => MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: Grupo(titulo: 'Para ahora', hijos: filas))),
      );

  testWidgets('un Grupo con título y UNA sola fila tocable: encabezado aparte y fila aparte con su toque', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    int toques = 0;
    await tester.pumpWidget(grupo(<Widget>[
      Fila(titulo: 'San Abril', subtitulo: 'Cuota del jueves 17 dic 2026: RD\$1,000', alTocar: () => toques++),
    ]));
    final SemanticsNode cabeza = tester.getSemantics(find.text('Para ahora'));
    expect(cabeza, containsSemantics(isHeader: true));
    expect(cabeza.label, 'Para ahora');

    final SemanticsNode fila = tester.getSemantics(find.text('San Abril'));
    expect(identical(fila, cabeza), isFalse);
    expect(fila.label, contains('San Abril'));
    expect(fila.label, contains('Cuota del jueves'));
    expect(fila.label, isNot(contains('Para ahora')));
    expect(fila, containsSemantics(isButton: true, hasTapAction: true));

    tester.binding.pipelineOwner.semanticsOwner!.performAction(fila.id, SemanticsAction.tap);
    await tester.pump();
    expect(toques, 1);
    h.dispose();
  });

  testWidgets('con dos filas sigue igual de separado', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    await tester.pumpWidget(grupo(<Widget>[
      Fila(titulo: 'Uno', alTocar: () {}),
      Fila(titulo: 'Dos', alTocar: () {}),
    ]));
    expect(tester.getSemantics(find.text('Para ahora')).label, 'Para ahora');
    expect(tester.getSemantics(find.text('Uno')).label, isNot(contains('Para ahora')));
    h.dispose();
  });

  testWidgets('pestaña Pagos real: una cuota de hoy sola en «Para ahora» no se funde con el título', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    final DateTime hoy = DateTime.now();
    final String fecha =
        '${hoy.year.toString().padLeft(4, '0')}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-1', 'fecha_id': 'f-1', 'n': 1, 'fecha': fecha, 'miembro_id': 'm-2', 'nombre': 'Ana Pérez',
        'debe': 1000, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0, 'cuota_propia': 0,
        'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
      },
    ];
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    // 0.37.0: la etiqueta se ve en mayúsculas y se lee «Para ahora», como encabezado aparte de la tarjeta.
    final SemanticsNode cabeza = tester.getSemantics(find.text('PARA AHORA'));
    expect(cabeza.label, 'Para ahora');
    expect(cabeza, containsSemantics(isHeader: true));
    final SemanticsNode tarjeta = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^San de ejemplo\. Cuota del ')));
    expect(identical(tarjeta, cabeza), isFalse);
    expect(tarjeta.label, isNot(contains('Para ahora')));
    expect(tarjeta, containsSemantics(isButton: true, hasTapAction: true));
    h.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}
