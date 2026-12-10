import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'nuevo_ayuda.dart';
import 'package:misan/main.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.23.1: un san puede tener hasta 100 números: las pantallas aguantan 100 personas en 390×844.
void main() {
  ServidorFalso sanGrande(String estado) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        id: 's-1', nombre: 'San grande', modalidad: 'igual', cupo: 100, numerosPorFecha: 1, tope: null,
        cuota: 500, medios: false, estado: estado, organizadoraId: 'p-1', frecuencia: 'mensual'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      for (int i = 2; i <= 100; i++) filaMiembro('m-$i', 's-1', 'p-$i', 'Persona Número$i Apellido', 1),
    ];
    f.tablas['fechas'] = <Map<String, Object?>>[
      for (int i = 1; i <= 100; i++)
        filaFecha('f-$i', 's-1', i, '${2030 + (i - 1) ~/ 12}-${(((i - 1) % 12) + 1).toString().padLeft(2, '0')}-15'),
    ];
    f.tablas['cobros'] = <Map<String, Object?>>[
      for (int i = 1; i <= 100; i++) filaCobro('c-$i', 'f-$i', 'm-$i', 1),
    ];
    return f;
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed(ruta);
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  testWidgets('un san de 100 personas: la pantalla del san y sus pestañas no desbordan', (tester) async {
    await abrir(tester, sanGrande('activo'), '/san/s-1');
    expect(tester.takeException(), isNull);
    for (final String pestana in <String>['Cobros', 'Este mes', 'Miembros']) {
      if (find.text(pestana).evaluate().isEmpty) continue;
      await tester.tap(find.text(pestana).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: pestana);
    }
    expect(find.text('Miembros'), findsWidgets);
    await cerrar(tester);
  });

  testWidgets('un san de 100 personas: «Tu cobro del…» abre sin desbordes', (tester) async {
    final ServidorFalso f = sanGrande('activo');
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 50000, 'cuota_propia': 500, 'ganancia': 0, 'neto': 49500, 'n': 1, 'fecha': '2030-01-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    f.respuestasRpc['detalle_de_cobro'] = <Object?>[
      for (int i = 2; i <= 100; i++)
        <String, Object?>{
          'de_miembro_id': 'm-$i', 'de_nombre': 'Persona Número$i Apellido', 'monto': 500,
          'estado': i.isEven ? 'falta' : 'confirmado', 'cuando': null, 'sin_app': false, 'puede_recordar': true,
        },
    ];
    await abrir(tester, f, '/san/s-1');
    final Finder ver = find.text('Ver el detalle ›');
    if (ver.evaluate().isNotEmpty) {
      await tester.ensureVisible(ver.first);
      await tester.tap(ver.first);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('un san de 100 personas: Armar abre sin desbordes', (tester) async {
    await abrir(tester, sanGrande('formando'), '/san/s-1');
    final Finder ir = find.text('Personas y fechas').evaluate().isNotEmpty
        ? find.text('Personas y fechas')
        : find.text('Agregar personas');
    if (ir.evaluate().isNotEmpty) {
      await tester.ensureVisible(ir.first);
      await tester.tap(ir.first);
      await tester.pumpAndSettle();
      expect(find.text('Armar el san'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('la calculadora pasa 80 números a «Nuevo san» sin recortar; el rango se dice', (tester) async {
    await abrir(tester, servidorConSesion(), '/calculadora');
    tester.view.physicalSize = const Size(390, 4000);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Cuántos números'), '80');
    await tester.pumpAndSettle();
    final Finder boton = find.widgetWithText(FilledButton, 'Crear un san con estos datos');
    await tester.ensureVisible(boton);
    await tester.tap(boton);
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
    await escribirCampo(tester, 'Nombre del san', 'San grande');
    await seguirPregunta(tester);
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    await cerrar(tester);
  });
}
