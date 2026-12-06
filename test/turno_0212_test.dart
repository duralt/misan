import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/sanes_reales.dart' show cortoDe;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.21.2: la fila de MI turno en Cobros se lee bien.
void main() {
  final DateTime hoyDia = DateTime(2027, 2, 6);

  test('los cuatro textos de mi turno según la fecha', () {
    String t(DateTime f, {int? recibido, String parte = ''}) =>
        textoMiTurno(fecha: f, hoy: hoyDia, neto: 925, recibido: recibido, parte: parte).replaceAll(' ', ' ');
    expect(t(DateTime(2027, 2, 20), recibido: 0), 'Te toca cobrar · te llegan RD\$925');
    expect(t(DateTime(2027, 2, 6), recibido: 0), 'Hoy cobras · te llegan RD\$925');
    expect(t(DateTime(2027, 1, 30), recibido: 400), 'Te tocaba cobrar · te faltan RD\$525');
    expect(t(DateTime(2027, 1, 30), recibido: 925), 'Cobraste RD\$925');
    expect(t(DateTime(2027, 2, 20), recibido: 0, parte: '(1 de tus 2 números)'),
        'Te toca cobrar (1 de tus 2 números) · te llegan RD\$925');
  });

  test('el desglose con y sin ganancia, con espacio duro antes de cada monto', () {
    expect(textoDesgloseMiTurno(bruto: 1500, cuotaPropia: 500, ganancia: 75).replaceAll(' ', ' '),
        'RD\$1,500 − tu cuota RD\$500 − ganancia RD\$75');
    expect(textoDesgloseMiTurno(bruto: 1500, cuotaPropia: 500, ganancia: 0).replaceAll(' ', ' '),
        'RD\$1,500 − tu cuota RD\$500');
    expect(textoDesgloseMiTurno(bruto: 1500, cuotaPropia: 500, ganancia: 75), contains('cuota RD\$500'));
  });

  test('«Recibido» no sale en fecha futura sin nada; con algo, sí', () {
    final DateTime futura = DateTime(2027, 2, 20);
    expect(textoRecibidoMiTurno(fecha: futura, hoy: hoyDia, neto: 925, recibido: 0, porConfirmar: 0), isNull);
    expect(textoRecibidoMiTurno(fecha: futura, hoy: hoyDia, neto: 925), isNull);
    expect(
        textoRecibidoMiTurno(fecha: futura, hoy: hoyDia, neto: 925, recibido: 300, porConfirmar: 0)!
            .replaceAll(' ', ' '),
        'Recibido RD\$300 de RD\$925');
    expect(
        textoRecibidoMiTurno(fecha: DateTime(2027, 2, 1), hoy: hoyDia, neto: 925, recibido: 0, porConfirmar: 0),
        isNotNull);
    expect(
        textoRecibidoMiTurno(fecha: futura, hoy: hoyDia, neto: 925, recibido: 300, porConfirmar: 100)!
            .replaceAll(' ', ' '),
        'Recibido RD\$300 de RD\$925 · por confirmar RD\$100');
  });

  test('nombre corto e iniciales con la misma regla', () {
    expect(nombreCortoDe('Alex Duran Alberto'), 'Alex D.');
    expect(inicialesDe('Alex Duran Alberto'), 'AD');
    expect(cortoDe('Alex Duran Alberto'), 'Alex D.');
    expect(cortoDe('Ana'), 'Ana');
  });

  testWidgets('Cobros en fecha futura sin nada recibido no enseña «Recibido» y dice «Te toca cobrar»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 1000, 'cuota_propia': 500, 'ganancia': 0, 'neto': 500, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Recibido'), findsNothing);
    expect(find.textContaining('Te toca cobrar'), findsOneWidget);
    expect(find.text('Tu turno'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}
