import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show fechaCorta, fechaLarga;
import 'package:misan/main.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.24.0: cambio de turno entre dos personas (modo real, servidor falso con las funciones del contrato).
/// En el san de ejemplo: Berta Luna (organiza) cobra el 15 ene 2030; Ana (la sesión) el 15 feb 2030.
void main() {
  final String dBerta = fechaCorta(DateTime(2030, 1, 15));
  final String dAna = fechaCorta(DateTime(2030, 2, 15));

  Map<String, Object?> cambio({
    String estado = 'pedido',
    String papel = 'me_piden',
    bool responder = false,
    bool aprobar = false,
    bool cancelar = false,
    bool deBerta = true,
  }) =>
      <String, Object?>{
        'id': 'k-1',
        'san_id': 's-1',
        'san_nombre': 'San de ejemplo',
        'estado': estado,
        'de_miembro_id': deBerta ? 'm-1' : 'm-2',
        'de_nombre': deBerta ? 'Berta' : 'Ana',
        'con_miembro_id': deBerta ? 'm-2' : 'm-1',
        'con_nombre': deBerta ? 'Ana' : 'Berta',
        'fecha_de_id': deBerta ? 'f-1' : 'f-2',
        'fecha_de': deBerta ? '2030-01-15' : '2030-02-15',
        'fecha_con_id': deBerta ? 'f-2' : 'f-1',
        'fecha_con': deBerta ? '2030-02-15' : '2030-01-15',
        'mi_papel': papel,
        'puedo_responder': responder,
        'puedo_aprobar': aprobar,
        'puedo_cancelar': cancelar,
        'creado': '2026-12-08T10:00:00Z',
        'resuelto': null,
      };

  ServidorFalso conCambios(List<Map<String, Object?>> cambios, {bool conTurnos = true}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_cambios'] = cambios;
    if (conTurnos) {
      f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
        <String, Object?>{'miembro_id': 'm-1', 'nombre': 'Berta', 'fecha_id': 'f-1', 'fecha': '2030-01-15', 'numeros': 1},
      ];
    }
    return f;
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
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

  List<Map<String, Object?>> llamadas(ServidorFalso f, String fn) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == fn) d.$2,
      ];

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Dos toques seguidos al mismo botón: la acción tiene que salir una sola vez.
  Future<void> dobleToque(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    final Widget w = tester.widget(f);
    final VoidCallback? alPulsar = w is FilledButton
        ? w.onPressed
        : w is TextButton
            ? w.onPressed
            : null;
    alPulsar!();
    alPulsar();
    await tester.pumpAndSettle();
  }

  Future<void> abrirHoja(WidgetTester tester, ServidorFalso f) async {
    await abrir(tester, f, '/san/s-1');
    await tocar(tester, find.text('Cambiar mi turno'));
  }

  testWidgets('la hoja: «Tu turno», la pregunta y la lista de turnos', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    await abrirHoja(tester, f);
    expect(find.text('Cambiar tu turno'), findsOneWidget);
    expect(find.text('Tu turno: ${fechaLarga(DateTime(2030, 2, 15))} de 2030'), findsOneWidget);
    expect(find.text('¿Con quién quieres cambiar?'), findsOneWidget);
    expect(find.text('Berta · $dBerta'), findsOneWidget);
    expect(llamadas(f, 'turnos_para_cambiar'), <Map<String, Object?>>[
      <String, Object?>{'p_fecha_mia': 'f-2'},
    ]);
    await cerrar(tester);
  });

  testWidgets('F80: con un pedido mío esperando, la hoja lo dice, deja retirarlo y tiene «Cerrar»', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(papel: 'pido', cancelar: true, deBerta: false),
    ]);
    f.respuestasRpc['turnos_para_cambiar'] = <Object?>[];
    await abrirHoja(tester, f);
    expect(find.text('Ya pediste cambiar con Berta ($dBerta). Espera a que Berta lo acepte o retira el pedido.'),
        findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Cerrar'), findsOneWidget);
    final Finder retirar = find.widgetWithText(OutlinedButton, 'Retirar el pedido');
    expect(retirar, findsOneWidget);
    final VoidCallback alTocar = tester.widget<OutlinedButton>(retirar).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(llamadas(f, 'cancelar_cambio'), <Map<String, Object?>>[
      <String, Object?>{'p_cambio': 'k-1'},
    ]);
    await cerrar(tester);
  });

  testWidgets('la hoja con lista vacía dice por qué', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    f.respuestasRpc['turnos_para_cambiar'] = <Object?>[];
    await abrirHoja(tester, f);
    expect(
        find.text('No hay turnos con los que puedas cambiar. Solo se cambia con fechas que no han llegado y que no tienen pagos.'),
        findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Cerrar'), findsOneWidget);
    expect(find.text('Pedir el cambio'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('pedir: llama una vez a pedir_cambio con los tres ids y avisa', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    await abrirHoja(tester, f);
    await tocar(tester, find.text('Berta · $dBerta'));
    expect(find.text('Le pediremos a Berta que acepte.'), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(FilledButton, 'Pedir el cambio'));
    expect(llamadas(f, 'pedir_cambio'), <Map<String, Object?>>[
      <String, Object?>{'p_fecha_mia': 'f-2', 'p_con_miembro': 'm-1', 'p_fecha_suya': 'f-1'},
    ]);
    expect(find.text('Listo: le avisamos a Berta.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('atajo: si quien organiza soy yo, solo se pide que acepte B', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    f.tablas['sanes']![0]['organizadora_id'] = 'p-1';
    f.tablas['miembros']![0]['rol'] = 'miembro';
    f.tablas['miembros']![1]['rol'] = 'organizadora';
    f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-4', 'nombre': 'Dora', 'fecha_id': 'f-1', 'fecha': '2030-01-15', 'numeros': 1},
    ];
    await abrirHoja(tester, f);
    await tocar(tester, find.text('Dora · $dBerta'));
    expect(find.text('Le pediremos a Dora que acepte.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('los textos: acepta B y después aprueba quien organiza; B sin la app lo aprueba quien organiza',
      (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-4', 'nombre': 'Dora', 'fecha_id': 'f-1', 'fecha': '2030-01-15', 'numeros': 1},
      <String, Object?>{'miembro_id': 'm-3', 'nombre': 'Carlos', 'fecha_id': 'f-1', 'fecha': '2030-01-15', 'numeros': 1},
    ];
    f.tablas['miembros']![2]['sin_app'] = true;
    await abrirHoja(tester, f);
    await tocar(tester, find.text('Dora · $dBerta'));
    expect(find.text('Le pediremos a Dora que acepte. Después lo aprueba quien organiza (Berta).'), findsOneWidget);
    await tocar(tester, find.text('Carlos · $dBerta'));
    expect(find.text('Carlos no tiene la app: lo aprueba quien organiza (Berta).'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('me piden: texto, Aceptar con confirmación y una sola llamada; No aceptar', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[cambio(responder: true)]);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Cambios de turno'), findsOneWidget);
    expect(find.text('Berta quiere cambiar su turno del $dBerta por el tuyo del $dAna.'), findsOneWidget);
    await tocar(tester, find.widgetWithText(FilledButton, 'Aceptar'));
    expect(find.text('Si aceptas, pasas a cobrar el $dBerta en vez del $dAna.'), findsOneWidget);
    f.respuestasRpc['responder_cambio'] = 'por_aprobar';
    await tocar(tester, find.widgetWithText(FilledButton, 'Aceptar').last);
    expect(llamadas(f, 'responder_cambio'), <Map<String, Object?>>[
      <String, Object?>{'p_cambio': 'k-1', 'p_acepta': true},
    ]);
    expect(find.text('Listo: falta que Berta lo apruebe.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«No aceptar» llama con false y el doble toque es una llamada', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[cambio(responder: true)]);
    f.demora = const Duration(milliseconds: 200);
    await abrir(tester, f, '/san/s-1');
    await dobleToque(tester, find.widgetWithText(TextButton, 'No aceptar'));
    expect(llamadas(f, 'responder_cambio'), <Map<String, Object?>>[
      <String, Object?>{'p_cambio': 'k-1', 'p_acepta': false},
    ]);
    await cerrar(tester);
  });

  testWidgets('organizo: texto, Aprobar con confirmación y No aprobar', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(estado: 'por_aprobar', papel: 'organizo', aprobar: true),
    ]);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Berta ($dBerta) y Ana ($dAna) quieren cambiar sus turnos.'), findsOneWidget);
    await tocar(tester, find.widgetWithText(FilledButton, 'Aprobar el cambio'));
    expect(find.text('Berta cobrará el $dAna y Ana el $dBerta.'), findsOneWidget);
    await tocar(tester, find.widgetWithText(FilledButton, 'Aprobar').last);
    expect(llamadas(f, 'resolver_cambio'), <Map<String, Object?>>[
      <String, Object?>{'p_cambio': 'k-1', 'p_acepta': true},
    ]);
    await tocar(tester, find.widgetWithText(OutlinedButton, 'No aprobar'));
    expect(llamadas(f, 'resolver_cambio').last, <String, Object?>{'p_cambio': 'k-1', 'p_acepta': false});
    await cerrar(tester);
  });

  testWidgets('pido: espera a B y «Retirar el pedido» llama una vez a cancelar_cambio', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(papel: 'pido', cancelar: true, deBerta: false),
    ]);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Pediste cambiar tu $dAna por el $dBerta de Berta. Esperando a que Berta acepte.'), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(TextButton, 'Retirar el pedido'));
    expect(llamadas(f, 'cancelar_cambio'), <Map<String, Object?>>[
      <String, Object?>{'p_cambio': 'k-1'},
    ]);
    await cerrar(tester);
  });

  testWidgets('pido y ya aceptó B: espera a quien organiza', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(estado: 'por_aprobar', papel: 'pido', cancelar: true, deBerta: false),
    ]);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Pediste cambiar tu $dAna por el $dBerta de Berta. Esperando a que Berta lo apruebe.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('pido y también organizo (B sin app): Aprobar, No aprobar y Retirar según los booleanos', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(estado: 'por_aprobar', papel: 'pido', aprobar: true, cancelar: true, deBerta: false),
    ]);
    await abrir(tester, f, '/san/s-1');
    expect(find.widgetWithText(FilledButton, 'Aprobar el cambio'), findsOneWidget);
    expect(find.text('No aprobar'), findsOneWidget);
    expect(find.text('Retirar el pedido'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('resueltos: sin botones', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(estado: 'aceptado', papel: 'me_piden'),
    ]);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Cambio aprobado: ahora cobras el $dBerta.'), findsOneWidget);
    expect(find.text('Aceptar'), findsNothing);
    expect(find.text('Retirar el pedido'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('un error del servidor al aceptar se enseña tal cual, el cambio sigue y la tarjeta se relee', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[cambio(responder: true)]);
    await abrir(tester, f, '/san/s-1');
    final int antes = llamadas(f, 'mis_cambios').length;
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'responder_cambio') throw ErrorDeServidor('Ese turno ya tiene pagos: no se puede cambiar');
    };
    await tocar(tester, find.widgetWithText(FilledButton, 'Aceptar'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Aceptar').last);
    expect(find.text('Ese turno ya tiene pagos: no se puede cambiar'), findsOneWidget);
    expect(llamadas(f, 'mis_cambios').length, greaterThan(antes));
    expect(find.text('Berta quiere cambiar su turno del $dBerta por el tuyo del $dAna.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Aceptar'), findsOneWidget);
    expect(find.text('No aceptar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('un error al aprobar: el cambio sigue abierto con «No aprobar»', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[
      cambio(estado: 'por_aprobar', papel: 'organizo', aprobar: true),
    ]);
    await abrir(tester, f, '/san/s-1');
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'resolver_cambio' && d['p_acepta'] == true) {
        throw ErrorDeServidor('Ese turno ya tiene pagos: no se puede cambiar');
      }
    };
    await tocar(tester, find.widgetWithText(FilledButton, 'Aprobar el cambio'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Aprobar').last);
    expect(find.text('Ese turno ya tiene pagos: no se puede cambiar'), findsOneWidget);
    expect(find.text('No aprobar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el menú ⋮ trae «Cambiar de turno» y abre la hoja', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    await abrir(tester, f, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar de turno'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar tu turno'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('si el servidor no tiene las funciones no hay entradas', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[]);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'mis_cambios') throw ErrorDeServidor('no existe', funcionNoExiste: true);
    };
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Cambiar mi turno'), findsNothing);
    expect(find.text('Cambios de turno'), findsNothing);
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar de turno'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Inicio: «Te toca» tiene una fila por cambio que espera mi respuesta', (tester) async {
    final ServidorFalso f = conCambios(<Map<String, Object?>>[cambio(responder: true)]);
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Cambio de turno en San de ejemplo: falta tu respuesta'), findsOneWidget);
    expect(find.textContaining('llegan después'), findsNothing);
    await cerrar(tester);
  });
}
