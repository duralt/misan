import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/arranque_real.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  testWidgets('si iniciar falla, no queda en blanco: mensaje y «Reintentar» que vuelve a intentar',
      (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    telefonoReal(tester);
    int intentos = 0;
    await tester.pumpWidget(ArranqueReal(
      iniciar: () async {
        intentos++;
        if (intentos == 1) throw StateError('sin red');
        servidor = ServidorFalso();
      },
      app: const MisanApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos conectar. Revisa tu conexión.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(intentos, 2);
    expect(find.text('No pudimos conectar. Revisa tu conexión.'), findsNothing);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
