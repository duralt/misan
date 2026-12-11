import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.33.3 (R16): lo que no está guardado en el servidor no se dice guardado; y los errores al empezar se ven.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  const String msgActivar = 'La fecha 3 suma 0 números y tiene que sumar 1';

  /// Un san formando de 2 números, organizado por p-1, con las dos fechas cubiertas (o no).
  ServidorFalso sanFormando({bool conCobros = true, bool estricto = false}) {
    final ServidorFalso f = servidorConSesion();
    f.estricto = estricto;
    f.tablas['sanes']!.add(filaSan(
        id: 's-1', nombre: 'San de prueba', modalidad: 'igual', cupo: 2, numerosPorFecha: 1, tope: null,
        medios: false, estado: 'formando', organizadoraId: 'p-1'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1),
    ];
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-1', 's-1', 1, '2030-01-15'),
      filaFecha('f-2', 's-1', 2, '2030-02-15'),
    ];
    f.tablas['cobros'] = <Map<String, Object?>>[
      filaCobro('c-1', 'f-1', 'm-1', 1),
      if (conCobros) filaCobro('c-2', 'f-2', 'm-2', 1),
    ];
    return f;
  }

  test('el servidor de mentira estricto rechaza activar un san con una fecha sin cobros', () async {
    final ServidorFalso f = sanFormando(conCobros: false, estricto: true);
    await expectLater(
        f.rpc('activar_san', <String, Object?>{'p_san': 's-1'}),
        throwsA(isA<ErrorDeServidor>().having((ErrorDeServidor e) => e.mensaje, 'mensaje',
            'La fecha 2 suma 0 números y tiene que sumar 1')));
    final ServidorFalso ok = sanFormando(estricto: true);
    await ok.rpc('activar_san', <String, Object?>{'p_san': 's-1'});
  });

  testWidgets('«Empezar el san»: el error del servidor queda a la vista con su texto, no solo un aviso que se va',
      (WidgetTester tester) async {
    telefonoReal(tester);
    final ServidorFalso f = sanFormando();
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empezar el san'));
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor(msgActivar));
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    expect(find.text(msgActivar), findsOneWidget);
    // Sigue a la vista pasados los segundos en que un aviso se iría.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text(msgActivar), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('con cambios de Armar sin guardar, el san lo dice en vez de «Falta poner quién cobra…»',
      (WidgetTester tester) async {
    telefonoReal(tester);
    final ServidorFalso f = sanFormando(conCobros: false);
    prepararReal(f);
    sanesReales.borradorDeSan['s-1'] = 'b-1';
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    expect(find.text('Hay cambios sin guardar en «Personas y fechas»: ábrelo y toca «Listo».'), findsOneWidget);
    expect(find.text('Falta poner quién cobra en cada fecha.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sin borrador, el san sigue diciendo «Falta poner quién cobra en cada fecha.»',
      (WidgetTester tester) async {
    telefonoReal(tester);
    final ServidorFalso f = sanFormando(conCobros: false);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    expect(find.text('Falta poner quién cobra en cada fecha.'), findsOneWidget);
    await cerrar(tester);
  });

  /// Todo el texto que se ve (Text y RichText).
  String textoVisible(WidgetTester tester) => <String>[
        for (final RichText r in tester.widgetList<RichText>(find.byType(RichText))) r.text.toPlainText(),
      ].join(' | ');

  testWidgets('Armar con cambios que solo están en el borrador: no dice «Se guarda solo» ni «Cuadra: …»',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 2, numerosPorFecha: 1, tope: null,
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
    // Sin cambios: el título de siempre.
    expect(find.text('Se guarda solo'), findsOneWidget);
    await tester.tap(find.text('Agregar persona').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('La llevo yo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mora');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    if (find.textContaining('Acomodar a').evaluate().isNotEmpty) {
      await tester.tap(find.textContaining('Acomodar a').first);
      await tester.pumpAndSettle();
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Se guarda solo'), findsNothing);
    expect(find.text('Falta tocar «Listo» para guardar'), findsOneWidget);
    expect(textoVisible(tester), isNot(contains('Cuadra: ')));
    expect(f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'armar_san'), isEmpty);
    await cerrar(tester);
  });
}
