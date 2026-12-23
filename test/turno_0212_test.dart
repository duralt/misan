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

  test('línea 1 de mi cobro según la fecha, sin montos', () {
    String t(DateTime f, {String parte = ''}) => textoMiTurno(fecha: f, hoy: hoyDia, parte: parte);
    expect(t(DateTime(2027, 2, 20)), 'Te toca cobrar el 20 feb');
    expect(t(DateTime(2027, 2, 6)), 'Hoy cobras');
    expect(t(DateTime(2027, 1, 30)), 'Te tocaba cobrar el 30 ene');
    expect(t(DateTime(2027, 2, 20), parte: '(1 de tus 2 números)'), 'Te toca cobrar el 20 feb (1 de tus 2 números)');
  });

  test('línea 2: de dónde sale lo que te llega, en positivo', () {
    String n(List<String> l) => l.join('|').replaceAll('\u00A0', ' ');
    expect(n(textosDeDondeSale(neto: 4000, personasQuePagan: 4, cuotaCadaUna: 1000, moneda: Moneda.dop)),
        '4 personas te pagan RD\$1,000 cada una');
    expect(n(textosDeDondeSale(neto: 1000, personasQuePagan: 1, cuotaCadaUna: 1000, moneda: Moneda.dop)), '1 persona te paga RD\$1,000');
    expect(n(textosDeDondeSale(neto: 2000, moneda: Moneda.dop)), 'Los demás te pagan RD\$2,000');
    expect(n(textosDeDondeSale(neto: 2000, personasQuePagan: 3, cuotaCadaUna: 1000, moneda: Moneda.dop)), 'Los demás te pagan RD\$2,000');
    expect(n(textosDeDondeSale(neto: 1850, ganancia: 150, moneda: Moneda.dop)),
        'Los demás te pagan RD\$2,000|De ahí, RD\$150 son la comisión de quien organiza');
    expect(notaCuotaPropia, 'Tu propia cuota no te la pagas a ti.');
  });

  test('línea 3: cómo va', () {
    final DateTime futura = DateTime(2027, 2, 20);
    final DateTime pasada = DateTime(2027, 1, 30);
    String? p(AvanceDeMiCobro a) => a.principal?.replaceAll('\u00A0', ' ');
    expect(p(textosAvanceMiCobro(fecha: futura, hoy: hoyDia, neto: 4000, recibido: 0, porConfirmar: 0, moneda: Moneda.dop)), isNull);
    expect(p(textosAvanceMiCobro(fecha: pasada, hoy: hoyDia, neto: 4000, moneda: Moneda.dop)), isNull);
    final AvanceDeMiCobro v = textosAvanceMiCobro(
        fecha: pasada,
        hoy: hoyDia,
        neto: 4000,
        recibido: 2000,
        porConfirmar: 1000,
        faltan: <(String, int)>[('Beto R.', 1000), ('Doña Tita', 1000), ('Ana R.', 500), ('Luz M.', 500)], moneda: Moneda.dop);
    expect(p(v), 'Te han llegado RD\$2,000 de RD\$4,000');
    expect(v.barra, 0.5);
    expect(v.faltan!.replaceAll('\u00A0', ' '), 'Faltan: Beto R. (RD\$1,000), Doña Tita (RD\$1,000), Ana R. (RD\$500) y 1 más');
    expect(v.porConfirmar!.replaceAll('\u00A0', ' '), 'RD\$1,000 esperan que los confirmes');
    expect(
        textosAvanceMiCobro(
                fecha: pasada, hoy: hoyDia, neto: 2000, recibido: 500, faltan: <(String, int)>[('Beto R.', 1500)], moneda: Moneda.dop)
            .faltan!
            .replaceAll('\u00A0', ' '),
        'Falta: Beto R. (RD\$1,500)');
    expect(p(textosAvanceMiCobro(fecha: pasada, hoy: hoyDia, neto: 4000, recibido: 4000, moneda: Moneda.dop)), 'Ya te llegó todo: RD\$4,000');
    // Hoy sin nada: ya toca decir cómo va.
    expect(p(textosAvanceMiCobro(fecha: hoyDia, hoy: hoyDia, neto: 4000, recibido: 0, porConfirmar: 0, moneda: Moneda.dop)),
        'Te han llegado RD\$0 de RD\$4,000');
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
    expect(find.text('Tu cobro'), findsWidgets);
    expect(find.textContaining('− tu cuota'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}
