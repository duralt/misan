import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/widgets/cerrar_hoja.dart';

/// 0.35.4 (pulido): los botones con [unaVez] se apagan mientras su acción espera al servidor.
void main() {
  testWidgets('MientrasUnaVez apaga el botón mientras corre la acción y lo vuelve a encender al terminar',
      (WidgetTester tester) async {
    const String clave = 'prueba-pulido-0354';
    int llamadas = 0;
    final Completer<void> servidor = Completer<void>();
    Future<void> accion() => unaVez(clave, () async {
          llamadas++;
          await servidor.future;
        });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: MientrasUnaVez(
            clave: clave,
            builder: (BuildContext _, bool ocupado) =>
                FilledButton(onPressed: ocupado ? null : accion, child: const Text('Enviar la prueba')),
          ),
        ),
      ),
    ));
    FilledButton boton() => tester.widget<FilledButton>(find.byType(FilledButton));

    expect(accionesEnCurso.value.contains(clave), isFalse);
    expect(boton().onPressed, isNotNull);

    final Future<void> enCurso = accion();
    await tester.pump();
    expect(accionesEnCurso.value.contains(clave), isTrue);
    expect(boton().onPressed, isNull);

    // Un segundo intento mientras espera no vuelve a llamar.
    await unaVez(clave, () async {
      llamadas++;
    });
    expect(llamadas, 1);

    servidor.complete();
    await enCurso;
    await tester.pump();
    expect(accionesEnCurso.value.contains(clave), isFalse);
    expect(boton().onPressed, isNotNull);
    expect(find.text('Enviar la prueba'), findsOneWidget);
  });
}
