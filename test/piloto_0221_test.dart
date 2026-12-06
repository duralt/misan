import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/pagos_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.1: comprobante repetido, reportes para quien administra, términos y privacidad, entradas escondidas.
void main() {
  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  // ---------- 1. comprobante repetido ----------

  Map<String, Object?> pago(String id, String de, int monto) => <String, Object?>{
        'id': id,
        'fecha_id': 'f-2',
        'de_miembro_id': de,
        'para_miembro_id': 'm-2',
        'tipo': 'cuota',
        'monto': monto,
        'estado': 'enviado',
        'captura_path': 'p-4/comprobante.jpg',
        'enviado': '2030-02-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      };

  ServidorFalso conUnPago({String? repetidoDonde, bool repetido = true}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'm-4', 500)];
    f.respuestasRpc['pagos_por_confirmar'] = <Object?>[
      <String, Object?>{'id': 'g-1', 'repetido': repetido, 'repetido_donde': repetidoDonde},
    ];
    return f;
  }

  test('el texto de la franja con cada forma de repetido_donde', () {
    String t(String d) => textoComprobanteRepetido(d);
    expect(t('cuota del 15 dic'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic). Revisa en tu banco antes de confirmar.');
    expect(t('cuota del 15 dic en San de la oficina'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic en San de la oficina). Revisa en tu banco antes de confirmar.');
    expect(t('cuota del 15 dic (lo envió otra persona)'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic; lo envió otra persona). Revisa en tu banco antes de confirmar.');
    expect(t('(cuota del 15 dic) (lo envió otra persona)'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic; lo envió otra persona). Revisa en tu banco antes de confirmar.');
    expect(t('en otro san'),
        'Este comprobante ya se usó en otro pago (en otro san). Revisa en tu banco antes de confirmar.');
    expect(t(''), 'Este comprobante ya se usó en otro pago. Revisa en tu banco antes de confirmar.');
  });

  testWidgets('con la franja, «Me llegó» pregunta primero; «Revisar primero» no confirma', (tester) async {
    final ServidorFalso f = conUnPago(repetidoDonde: 'cuota del 15 dic');
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(
        find.text('Este comprobante ya se usó en otro pago (cuota del 15 dic). Revisa en tu banco antes de confirmar.'),
        findsOneWidget);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text('Este comprobante ya se usó en otro pago. ¿Confirmas que los RD\$500 de Dora Sosa sí te llegaron?'),
        findsOneWidget);
    await tester.tap(find.text('Revisar primero'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 0);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, me llegó'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    await cerrar(tester);
  });

  testWidgets('sin franja, «Me llegó» confirma sin preguntar', (tester) async {
    final ServidorFalso f = conUnPago(repetido: false);
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(find.textContaining('ya se usó en otro pago'), findsNothing);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    await cerrar(tester);
  });

  testWidgets('si la función no devuelve nada, la pantalla se ve como antes', (tester) async {
    final ServidorFalso f = conUnPago();
    f.respuestasRpc.remove('pagos_por_confirmar');
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(find.textContaining('ya se usó en otro pago'), findsNothing);
    expect(find.text('Me llegó'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- 4. lo que no está conectado no se enseña ----------

  testWidgets('el menú del san conectado no ofrece plantilla, Excel ni «próximo san»', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar el nombre'), findsOneWidget);
    expect(find.text('Guardar como plantilla'), findsNothing);
    expect(find.text('Exportar a Excel'), findsNothing);
    expect(find.text('Preparar el próximo san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Nuevo san conectado no ofrece plantilla, Excel, foto ni pagos extra', (tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, '/nuevo');
    expect(find.text('En blanco'), findsOneWidget);
    expect(find.text('Desde una plantilla'), findsNothing);
    expect(find.text('Desde Excel'), findsNothing);
    expect(find.text('Desde una foto'), findsNothing);
    await cerrar(tester);
  });
}
