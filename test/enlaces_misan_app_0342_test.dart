import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show conPunto;
import 'package:misan/pantallas/importar.dart' show verFechasAMedida;
import 'package:misan/real/mensajes.dart';
import 'package:misan/servidor/modo.dart';

void main() {
  test('solo modo.dart conoce la dirección fija de la app; el resto usa misanApp', () {
    final List<String> malos = <String>[];
    for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      if (e.path.endsWith('lib/servidor/modo.dart')) continue;
      if (e.readAsStringSync().contains('duralt.github.io/misan/')) malos.add(e.path);
    }
    expect(malos, isEmpty, reason: 'Usa misanApp (lib/servidor/modo.dart) en vez de escribir la dirección.');
  });

  test('por defecto la dirección es la beta y los enlaces salen de ella', () {
    expect(misanApp, 'https://duralt.github.io/misan/beta');
    expect(enlaceDeLaApp('pagos'), '$misanApp/#/pagos');
  });

  test('conPunto no repite el punto de un nombre corto', () {
    expect(conPunto('Elena M.'), 'Elena M.');
    expect(conPunto('Elena'), 'Elena.');
  });

  testWidgets('«Las fechas las puso Elena M.» lleva un solo punto', (WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (BuildContext c) {
      ctx = c;
      return const SizedBox();
    })));
    verFechasAMedida(ctx, <DateTime>[DateTime(2026, 12, 17), DateTime(2026, 12, 24)], puso: 'Elena M.');
    await tester.pumpAndSettle();
    expect(find.text('Las fechas las puso Elena M.'), findsOneWidget);
    expect(find.textContaining('M..'), findsNothing);
  });
}
