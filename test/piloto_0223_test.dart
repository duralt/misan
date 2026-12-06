import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/avisos_real.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal, textoConfirmadoPor, textoNoLlego;
import 'package:misan/real/avisos_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.3: mi cobro se entiende solo y cada aviso lleva a su pantalla.
void main() {
  AvisoReal aviso(String tipo, {String? san = 's-1', String? fecha, String? pago}) => AvisoReal(
        id: 'a', tipo: tipo, texto: 'x', sanId: san, leida: false, creada: DateTime(2030), fechaId: fecha, pagoId: pago);

  group('a dónde lleva cada aviso', () {
    test('pago_revisado con fecha: Pagar mi cuota de esa fecha', () {
      final DestinoDeAviso d = destinoDeAviso(aviso('pago_revisado', fecha: 'f-2', pago: 'g-1'), sanEsMio: true)!;
      expect(d.ruta, '/pagar');
      final ArgumentosPagarReal a = d.argumentos! as ArgumentosPagarReal;
      expect(a.sanId, 's-1');
      expect(a.fechaId, 'f-2');
    });
    test('pago_revisado viejo, sin fecha: el san', () {
      expect(destinoDeAviso(aviso('pago_revisado'), sanEsMio: true)!.ruta, '/san/s-1');
    });
    test('pago_enviado: Confirmar pagos', () {
      expect(destinoDeAviso(aviso('pago_enviado'), sanEsMio: true)!.ruta, '/validar');
    });
    test('los demás tipos del san: el san', () {
      for (final String t in <String>[
        'se_unio', 'miembro_salio', 'quitado_del_san', 'cuota_cambiada', 'invitacion', 'invitacion_respondida',
        'salida_pedida', 'salida_aprobada',
      ]) {
        expect(destinoDeAviso(aviso(t), sanEsMio: true)!.ruta, '/san/s-1', reason: t);
      }
    });
    test('san_borrado no lleva a ningún lado; reporte va a /admin/reportes; un san que no es mío no se abre', () {
      expect(destinoDeAviso(aviso('san_borrado'), sanEsMio: true), isNull);
      expect(destinoDeAviso(aviso('reporte', san: null), sanEsMio: false)!.ruta, '/admin/reportes');
      expect(destinoDeAviso(aviso('se_unio'), sanEsMio: false), isNull);
    });
  });

  test('título y segunda línea del aviso', () {
    expect(partesDelAviso('Ana R. confirmó tu pago de RD\$1,000 · cuota del 6 dic en Robots · organiza Ana'),
        ('Ana R. confirmó tu pago de RD\$1,000', 'cuota del 6 dic en Robots · organiza Ana'));
    expect(partesDelAviso('Berta Luna confirmó tu pago'), ('Berta Luna confirmó tu pago', null));
  });

  test('la tarjeta de Pagar mi cuota dice quién y cuándo', () {
    expect(textoConfirmadoPor('Ana R.', DateTime(2030, 12, 6)), 'Confirmado por Ana R. · 6 dic');
    expect(textoConfirmadoPor('Ana R.', null), 'Confirmado por Ana R.');
    expect(textoNoLlego('Ana R.'), 'Ana R. dice que no le llegó: revisa y vuelve a enviarlo');
  });

  testWidgets('tocar «confirmó tu pago» abre Pagar mi cuota de esa fecha', (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_avisos'] = <Object?>[
      <String, Object?>{
        'id': 'a-1',
        'tipo': 'pago_revisado',
        'texto': 'Ana R. confirmó tu pago de RD\$1,000 · cuota del 6 dic en San de ejemplo',
        'datos': <String, Object?>{'san_id': 's-1', 'fecha_id': 'f-2', 'pago_id': 'g-1'},
        'leida': true,
        'creada': DateTime.now().toUtc().toIso8601String(),
      },
    ];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/avisos');
    await tester.pumpAndSettle();
    expect(find.text('Ana R. confirmó tu pago de RD\$1,000'), findsOneWidget);
    expect(find.textContaining('cuota del 6 dic en San de ejemplo'), findsOneWidget);
    await tester.tap(find.text('Ana R. confirmó tu pago de RD\$1,000'));
    await tester.pumpAndSettle();
    expect(find.text('Pagar mi cuota'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}
