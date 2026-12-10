import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.29.0: «Recordarle por WhatsApp» (D) y la versión.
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

  testWidgets('con puede_recordar falso, «Recordarle por WhatsApp» igual se ve y abre wa.me/?text= con motivo y enlace',
      (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': false, 'porque_no': 'Aún no.'}),
    ]);
    expect(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')), findsNothing);
    expect(find.text('Recordarle por WhatsApp'), findsOneWidget);
    await tester.tap(find.text('Recordarle por WhatsApp'));
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.length, 1);
    expect(enlacesAbiertos.single, startsWith('https://wa.me/?text='));
    final String texto = Uri.parse(enlacesAbiertos.single).queryParameters['text']!;
    expect(texto, startsWith('Hola Beto R., te recuerdo tu cuota de RD\$1,000 del san “'));
    expect(texto, endsWith('Puedes pagarla aquí: https://duralt.github.io/misan/beta/#/pagos'));
    await cerrar(tester);
  });

  testWidgets('en la ventana «Recordarle a»: con celular va a su número; el recordatorio de la app sigue igual',
      (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': true, 'telefono': '8095550101'}),
    ]);
    await tester.tap(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Recordarle por WhatsApp')), findsOneWidget);
    expect(find.text('Enviar recordatorio'), findsOneWidget);
    await tester.tap(find.text('Recordarle por WhatsApp'));
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.length, 1);
    expect(enlacesAbiertos.single, startsWith('https://wa.me/1809555'));
    expect(Uri.parse(enlacesAbiertos.single).queryParameters['text'], contains('#/pagos'));
    expect(f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'recordar_pago'), isEmpty);
    await cerrar(tester);
  });

  testWidgets('sin la app no hay «Recordarle por WhatsApp»', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-4', 'Doña Tita', 1000, 'falta', <String, Object?>{'puede_recordar': true, 'sin_app': true}),
    ]);
    expect(find.text('Recordarle por WhatsApp'), findsNothing);
    await cerrar(tester);
  });
}
