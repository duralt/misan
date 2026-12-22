import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.42.1: «cabía 1», la entrada «Tu fecha de cobro» en el san que se arma y el texto de cómo volver.
void main() {
  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta) async {
    prepararReal(f);
    // Alto de sobra: las dos fechas del san quedan construidas sin desplazar.
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  ServidorFalso sanEn(String estado) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0]['estado'] = estado;
    return f;
  }

  for (final (int cabian, String frase) in <(int, String)>[(1, 'cabía 1'), (2, 'cabían 2')]) {
    testWidgets('lo que pedí, sin salir: «$frase»', (WidgetTester tester) async {
      final ServidorFalso f = sanEn('formando');
      f.respuestasRpc['mi_sorteo'] = <String, Object?>{
        'pidio_fecha': '2030-01-15',
        'salio': false,
        'pidieron': 3,
        'cabian': cabian,
      };
      await abrir(tester, f, '/mi-fecha/s-1');
      expect(find.text('Pediste el 15 de enero. La pidieron 3 personas y $frase: se sorteó y no saliste.'),
          findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('lo que pedí, saliendo: «$frase»', (WidgetTester tester) async {
      final ServidorFalso f = sanEn('formando');
      f.respuestasRpc['mi_sorteo'] = <String, Object?>{
        'pidio_fecha': '2030-02-15',
        'salio': true,
        'pidieron': 3,
        'cabian': cabian,
      };
      await abrir(tester, f, '/mi-fecha/s-1');
      expect(find.text('Pediste el 15 de febrero y saliste: la pidieron 3 personas y $frase.'), findsOneWidget);
      await cerrar(tester);
    });
  }

  testWidgets('san que se arma y con fecha: «Tu fecha de cobro» lleva a /mi-fecha', (WidgetTester tester) async {
    await abrir(tester, sanEn('formando'), '/san/s-1');
    expect(find.text('Cambiar mi turno'), findsNothing);
    final Finder enlace = find.widgetWithText(TextButton, 'Tu fecha de cobro');
    expect(enlace, findsOneWidget);
    await tester.ensureVisible(enlace);
    await tester.pumpAndSettle();
    await tester.tap(enlace);
    await tester.pumpAndSettle();
    expect(find.text('Te toca el 15 de febrero'), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.text('Te toca el 15 de febrero')))!.settings.name, '/mi-fecha/s-1');
    await cerrar(tester);
  });

  testWidgets('con el san activo no sale «Tu fecha de cobro»', (WidgetTester tester) async {
    await abrir(tester, sanEn('activo'), '/san/s-1');
    expect(find.text('Tu cobro'), findsOneWidget);
    expect(find.text('Tu fecha de cobro'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sin fecha asignada no sale «Tu fecha de cobro»', (WidgetTester tester) async {
    final ServidorFalso f = sanEn('formando');
    f.tablas['fechas'] = <Map<String, Object?>>[];
    f.tablas['cobros'] = <Map<String, Object?>>[];
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Todavía no hay fechas'), findsOneWidget);
    expect(find.text('Tu fecha de cobro'), findsNothing);
    await cerrar(tester);
  });

  const String base = 'La otra persona tiene que aceptar y después lo aprueba quien organiza. ';
  for (final (String estado, String texto) in <(String, String)>[
    ('formando', '${base}Puedes pedirlo más tarde: entra al san y toca «Tu fecha de cobro».'),
    ('activo', '${base}Puedes pedirlo más tarde en «Cambiar mi turno».'),
  ]) {
    testWidgets('cómo pedir el cambio más tarde, con el san $estado', (WidgetTester tester) async {
      final ServidorFalso f = sanEn(estado);
      f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
        <String, Object?>{'miembro_id': 'm-1', 'nombre': 'Berta L.', 'fecha_id': 'f-1', 'fecha': '2030-01-15'},
      ];
      await abrir(tester, f, '/mi-fecha/s-1');
      expect(find.text(texto), findsOneWidget);
      await cerrar(tester);
    });
  }
}
