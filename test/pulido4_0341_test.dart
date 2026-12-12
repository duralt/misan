import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/modo.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.34.1: «Invitaciones» con 26 personas (J5–J7) y nombres cortos que no se repiten (J8).
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  setUp(() {
    invitacionesEnviadas.clear();
    invitacionesConEnviada = false;
  });

  // ---------- J8: nombres cortos ----------

  test('J8: «Luis R. Montero» y «Luis R. Calderon» ya no son los dos «Luis R.»', () {
    expect(nombreCortoDe('Luis R. Montero'), 'Luis R. M.');
    expect(nombreCortoDe('Luis R. Calderon'), 'Luis R. C.');
    expect(nombreCortoDe('Luis R Montero'), 'Luis R. M.');
    // Lo demás no cambia.
    expect(nombreCortoDe('Marta Luna Vidal'), 'Marta L.');
    expect(nombreCortoDe('Luis R.'), 'Luis R.');
    expect(nombreCortoDe('Doña Tita Pérez'), 'Doña Tita P.');
  });

  test('J8: dentro de un san, dos nombres cortos iguales se muestran con el nombre completo', () {
    modoRealForzado = true;
    addTearDown(() => modoRealForzado = null);
    final San s = armarSanes(
      sanes: <Map<String, Object?>>[
        filaSan(organizadoraId: 'p-1', modalidad: 'igual', cupo: 4, numerosPorFecha: 1, tope: null, medios: false),
      ],
      miembros: <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        filaMiembro('m-2', 's-1', null, 'José Rivas Soto', 1, estado: 'invitado'),
        filaMiembro('m-3', 's-1', null, 'José Rojas Paz', 1, estado: 'invitado'),
        filaMiembro('m-4', 's-1', null, 'Luis R. Montero', 1, estado: 'invitado'),
      ],
      fechas: const <Map<String, Object?>>[],
      cobros: const <Map<String, Object?>>[],
      personaId: 'p-1',
      yoMismo: miembroReal(id: 'p-1', nombre: 'Ana Pérez'),
    ).single;
    final List<String> cortos = <String>[for (final Participacion p in s.participaciones) p.miembro.corto];
    expect(cortos, containsAll(<String>['José Rivas Soto', 'José Rojas Paz']));
    expect(cortos, contains('Luis R. M.'));
    expect(cortos, contains('Ana P.'));
  });

  // ---------- J5, J6, J7: «Invitaciones» ----------

  const String codigo = 'aB3-dE5_gH7jK9mN';

  ServidorFalso sanConInvitados({required bool conEnviada}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', estado: 'formando');
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 1),
      filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 1, estado: 'invitado'),
      filaMiembro('m-4', 's-1', null, 'Dora Sosa', 1, estado: 'invitado'),
      filaMiembro('m-5', 's-1', null, 'Elsa Mora', 1, estado: 'invitado'),
    ];
    Map<String, Object?> fila(String id, String nombre, {String? enviada}) => <String, Object?>{
          'miembro_id': id,
          'nombre': nombre,
          'numeros': 1,
          'codigo': codigo,
          if (conEnviada) 'enviada_en': enviada,
        };
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[
      fila('m-3', 'Carlos Ruiz', enviada: '2026-12-10T10:00:00Z'),
      fila('m-4', 'Dora Sosa'),
      fila('m-5', 'Elsa Mora'),
    ];
    return f;
  }

  Future<void> abrirInvitaciones(WidgetTester tester) async {
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/invitaciones/s-1');
    await tester.pumpAndSettle();
  }

  testWidgets('J5 y J6: con enviada_en hay tres estados, la cuenta, el buscador y el botón con los que faltan',
      (WidgetTester tester) async {
    final ServidorFalso f = sanConInvitados(conEnviada: true);
    prepararReal(f);
    telefonoReal(tester);
    await abrirInvitaciones(tester);
    expect(find.text('Enviadas 2 de 4 · aceptaron 1'), findsOneWidget);
    expect(find.text('Enviada · falta que acepte'), findsOneWidget);
    expect(find.text('Por enviar'), findsNWidgets(2));
    expect(find.text('Aceptó'), findsOneWidget);
    expect(find.text('Sin aceptar'), findsNothing);
    expect(find.text('Enviar a los 2 que faltan, uno por uno'), findsOneWidget);
    // Buscar: sin tildes ni mayúsculas.
    await tester.enterText(find.widgetWithText(TextField, 'Buscar por nombre'), 'DÓRA');
    await tester.pumpAndSettle();
    expect(find.text('Dora Sosa'), findsOneWidget);
    expect(find.text('Carlos Ruiz'), findsNothing);
    expect(find.text('Elsa Mora'), findsNothing);
    // «Enviar invitación»: marca al momento y avisa al servidor (sin esperarlo).
    await tester.tap(find.text('Enviar invitación'));
    await tester.pumpAndSettle();
    expect(f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'marcar_invitacion_enviada').map(((String, Map<String, Object?>) d) => d.$2).toList(),
        <Map<String, Object?>>[<String, Object?>{'p_miembro': 'm-4'}]);
    expect(find.text('Enviada · falta que acepte'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Buscar por nombre'), '');
    await tester.pumpAndSettle();
    expect(find.text('Enviadas 3 de 4 · aceptaron 1'), findsOneWidget);
    expect(find.text('Por enviar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin enviada_en en el servidor todo queda como hoy: «Sin aceptar», sin cuenta y sin errores',
      (WidgetTester tester) async {
    final ServidorFalso f = sanConInvitados(conEnviada: false);
    prepararReal(f);
    telefonoReal(tester);
    await abrirInvitaciones(tester);
    expect(find.text('Sin aceptar'), findsNWidgets(3));
    expect(find.textContaining('Enviadas '), findsNothing);
    expect(find.text('Enviar a todos, uno por uno (3)'), findsOneWidget);
    await tester.tap(find.text('Enviar invitación').first);
    await tester.pumpAndSettle();
    expect(find.text('Sin aceptar'), findsNWidgets(3));
    expect(find.textContaining('No se pudo'), findsNothing);
    await cerrar(tester);
  });
}
