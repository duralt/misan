import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.35.2: quien organiza corrige el nombre de una persona que aún no tiene cuenta (`cambiar_nombre_miembro`).
void main() {
  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'cambiar_nombre_miembro').length;

  /// Ana (p-1) organiza; Berta tiene cuenta; Wader Soto está invitado sin cuenta; Dora Sosa la lleva Ana (sin la app).
  ServidorFalso conSan({bool organizo = true}) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: organizo ? 'p-1' : 'p-2', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: organizo ? 'organizadora' : 'miembro'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1, rol: organizo ? 'miembro' : 'organizadora'),
      filaMiembro('m-3', 's-1', null, 'Wader Soto', 1, estado: 'invitado'),
      filaMiembro('m-4', 's-1', null, 'Dora Sosa', 1, estado: 'invitado'),
    ];
    f.tablas['miembros']![3]['sin_app'] = true;
    return f;
  }

  Future<void> corregir(WidgetTester tester, String nombreActual, String nuevo) async {
    await tester.tap(find.text('Corregir el nombre').first);
    await tester.pumpAndSettle();
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), nuevo);
    await tester.pump();
  }

  testWidgets('la acción sale solo para quien organiza y solo en personas sin cuenta', (tester) async {
    prepararReal(conSan());
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    // Wader (invitado) a la vista; Dora (sin la app), en su menú ⋮ (F20); Berta y Ana, con cuenta: ninguna.
    expect(find.text('Corregir el nombre'), findsOneWidget);
    await tester.tap(find.byTooltip('Más opciones de Dora S.'));
    await tester.pumpAndSettle();
    expect(find.text('Corregir el nombre'), findsNWidgets(2));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await cerrar(tester);

    prepararReal(conSan(organizo: false));
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    expect(find.text('Corregir el nombre'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('guardar llama a la función con el id y el nombre recortado, y dice «Nombre corregido.»', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Corregir el nombre').first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Nombre')).controller!.text, isNotEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), '  Wander Soto  ');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(veces(f), 1);
    final Map<String, Object?> d = f.datosRpc.lastWhere(((String, Map<String, Object?>) x) => x.$1 == 'cambiar_nombre_miembro').$2;
    expect(d['p_nombre'], 'Wander Soto');
    expect(d['p_miembro'], anyOf('m-3', 'm-4'));
    expect(find.text('Nombre corregido.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await cerrar(tester);
  });

  testWidgets('un nombre de 1 carácter no se guarda ni llama; «Cancelar» tampoco llama', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    await corregir(tester, 'Wader Soto', 'W');
    await tester.tap(find.text('Guardar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f), 0);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar')).onPressed, isNull);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(veces(f), 0);
    expect(find.text('Cancelar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('si la base rechaza, se muestra su mensaje tal cual', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    await corregir(tester, 'Wader Soto', 'Wander Soto');
    f.fallarCon(ErrorDeServidor('Esa persona ya tiene su cuenta; el nombre lo cambia ella en su Perfil.'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Esa persona ya tiene su cuenta; el nombre lo cambia ella en su Perfil.'), findsOneWidget);
    expect(find.text('Nombre corregido.'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await cerrar(tester);
  });

  testWidgets('en Invitaciones, tras corregir, el mensaje de WhatsApp usa el nombre nuevo', (tester) async {
    enlacesAbiertos.clear();
    final ServidorFalso f = conSan();
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-3', 'nombre': 'Wader Soto', 'numeros': 1, 'codigo': 'aB3-dE5_gH7jK9mN'},
    ];
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'cambiar_nombre_miembro') {
        f.respuestasRpc['invitaciones_del_san'] = <Object?>[
          <String, Object?>{'miembro_id': 'm-3', 'nombre': '${datos['p_nombre']}', 'numeros': 1, 'codigo': 'aB3-dE5_gH7jK9mN'},
        ];
        f.tablas['miembros']![2]['nombre'] = '${datos['p_nombre']}';
      }
    };
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/invitaciones/s-1');
    await tester.pumpAndSettle();
    expect(find.text('Corregir el nombre'), findsOneWidget);
    await corregir(tester, 'Wader Soto', 'Wander Soto');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Nombre corregido.'), findsOneWidget);
    expect(find.text('Wander Soto'), findsWidgets);
    await tester.tap(find.text('Enviar invitación'));
    await tester.pump();
    expect(enlacesAbiertos.single, contains(Uri.encodeComponent('Wander Soto')));
    expect(enlacesAbiertos.single, isNot(contains('Wader')));
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });
}
