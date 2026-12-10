import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.13: «Recordarle» siempre a la vista en lo que falta de mi cobro; la ventana dice si se puede.
void main() {
  Map<String, Object?> fila(String id, String nombre, int monto, String estado,
          [Map<String, Object?> mas = const <String, Object?>{}]) =>
      <String, Object?>{
        'de_miembro_id': id, 'de_nombre': nombre, 'monto': monto, 'estado': estado, 'cuando': null, 'sin_app': false,
        ...mas,
      };

  Future<ServidorFalso> abrirHoja(WidgetTester tester, List<Object?> filas) async {
    enlacesAbiertos.clear();
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 0, 'neto': 2000, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    f.respuestasRpc['detalle_de_cobro'] = filas;
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Con Inicio debajo: si un toque cerrara una ruta de más, se vería.
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/san/s-1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String fn) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == fn).length;

  const String motivo = 'Beto R. todavía tiene 1 día de gracia (hasta el 19 dic): aún no se le puede enviar recordatorio.';

  testWidgets('no se puede: «Recordarle» sale igual y explica con el motivo del servidor, sin llamarlo', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': false, 'porque_no': motivo}),
    ]);
    expect(find.text('Recordarle'), findsOneWidget);
    await tester.tap(find.text('Recordarle'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no se le puede recordar'), findsOneWidget);
    // El motivo está en la fila y en la ventana, tal cual.
    expect(find.text(motivo), findsNWidgets(2));
    expect(veces(f, 'recordar_pago'), 0);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no se le puede recordar'), findsNothing);
    expect(find.text('Recordarle'), findsOneWidget);
    expect(veces(f, 'recordar_pago'), 0);
    await cerrar(tester);
  });

  testWidgets('no se puede y el servidor no dice por qué: texto de siempre', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': false}),
    ]);
    await tester.tap(find.text('Recordarle'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no se le puede enviar un recordatorio.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('se puede: ventana con el monto y «Enviar recordatorio» llama una vez (doble toque = una)', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': true}),
    ]);
    f.respuestasRpc['recordar_pago'] = 'aviso';
    await tester.tap(find.text('Recordarle'));
    await tester.pumpAndSettle();
    expect(find.text('Recordarle a Beto R.'), findsOneWidget);
    expect(find.textContaining('Le llegará un aviso en MiSan: le falta enviarte RD\$1,000 de tu cobro del '),
        findsOneWidget);
    final VoidCallback alTocar =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar recordatorio')).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(veces(f, 'recordar_pago'), 1);
    expect(find.text('Le recordaste hoy'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Cancelar» no llama al servidor', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': true}),
    ]);
    await tester.tap(find.text('Recordarle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'recordar_pago'), 0);
    expect(find.text('Recordarle'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin la app y con teléfono: «Escribirle por WhatsApp» abre WhatsApp con su número', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Doña Tita', 1000, 'falta', <String, Object?>{
        'puede_recordar': true, 'sin_app': true, 'telefono': '+18095550101',
      }),
    ]);
    // Sin la app no hay «Recordarle»: el estado va primero y debajo quién lo anota.
    expect(find.text('Recordarle'), findsNothing);
    expect(find.text('Falta'), findsOneWidget);
    expect(find.text('Sin la app: lo anota Berta L.'), findsOneWidget);
    await tester.tap(find.text('Escribirle por WhatsApp'));
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.single, startsWith('https://wa.me/18095550101?text='));
    expect(enlacesAbiertos.single, contains(Uri.encodeComponent('Hola, Doña Tita.')));
    expect(veces(f, 'recordar_pago'), 0);
    await cerrar(tester);
  });

  testWidgets('«Confirmado» y «Enviado» no llevan «Recordarle»', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-3', 'Luz M.', 500, 'confirmado'),
      fila('m-5', 'Pía N.', 500, 'por_confirmar'),
    ]);
    expect(find.text('Recordarle'), findsNothing);
    await cerrar(tester);
  });
}
