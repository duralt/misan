import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/widgets/grupo.dart';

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
}
