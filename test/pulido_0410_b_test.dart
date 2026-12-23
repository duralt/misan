import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/numeros.dart' show ritmoDeFechas, seccionesDelSan;
import 'package:misan/pantallas/real/pagos_real.dart'
    show esDeudaDeAntes, textoDeudaDeAntes, textoPagarLaDe, lineaTuComisionReal;
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/real/whatsapp_real.dart' show textoAvisosWaDelSan;
import 'package:misan/widgets/ronda.dart';
import 'package:misan/widgets/tarjeta_san.dart' show esSanClasico, estadoConPildora;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.41.0, pulido Impeccable (parte B): una sola ronda, la comisión, la deuda de antes de MiSan, «Ahora», WhatsApp y
/// las palabras de Pagos. Todo con servidor de mentira y datos inventados.
void main() {
  String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime dia(int desdeHoy) {
    final DateTime n = DateTime.now();
    return DateTime(n.year, n.month, n.day).add(Duration(days: desdeHoy));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Un san clásico de 6 personas inventadas, pasado a MiSan hasta la 3 (cada 2 semanas). Organiza Ana (la sesión),
  /// que cobra en la última; Berta debe la cuota de la fecha 3 (de antes de MiSan).
  ServidorFalso sanPasado({int pct = 0, String via = 'directo'}) {
    const List<int> dias = <int>[-42, -28, -14, 14, 28, 42];
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
      id: 's-1',
      nombre: 'San de la libreta',
      modalidad: 'igual',
      cupo: 6,
      numerosPorFecha: 1,
      tope: null,
      medios: false,
      orden: 'a_mano',
      organizadoraId: 'p-1',
      primerPago: iso(dia(dias.first)),
      migracion: 'hecha',
      gananciaPct: pct,
      pagoVia: via,
    ));
    const List<String> nombres = <String>['Ana Pérez', 'Berta Luna', 'Carlos Ruiz', 'Dora Sosa', 'Elsa Mora', 'Gil Soto'];
    f.tablas['miembros'] = <Map<String, Object?>>[
      for (int i = 0; i < 6; i++)
        filaMiembro('m-${i + 1}', 's-1', 'p-${i + 1}', nombres[i], 1, rol: i == 0 ? 'organizadora' : 'miembro'),
    ];
    f.tablas['fechas'] = <Map<String, Object?>>[
      for (int i = 0; i < 6; i++) filaFecha('f-${i + 1}', 's-1', i + 1, iso(dia(dias[i])), entregada: i < 3),
    ];
    f.tablas['cobros'] = <Map<String, Object?>>[
      for (int i = 0; i < 6; i++) filaCobro('c-${i + 1}', 'f-${i + 1}', i == 5 ? 'm-1' : 'm-${i + 2}', 1, via: via),
    ];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-1', 'fecha_id': 'f-3', 'n': 3, 'fecha': iso(dia(-14)), 'miembro_id': 'm-2', 'nombre': 'Berta Luna',
        'debe': 1000, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0, 'cuota_propia': 1000,
        'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0, //
      },
    ];
    return f;
  }

  group('textos', () {
    test('F15/F16: quién debe, nunca «Faltan 1»', () {
      expect(textoDeben(<String>['Ana M.']), 'Ana M. debe');
      expect(textoDeben(<String>['Tú']), 'Tú debes');
      expect(textoDeben(<String>['Ana M.', 'Luis P.']), 'Ana M. y Luis P. deben');
      expect(textoDeben(<String>['A', 'B', 'C']), '3 deben');
    });

    test('F41: el ritmo de las fechas a la medida en palabras', () {
      final DateTime j = DateTime(2026, 11, 12); // jueves
      expect(ritmoDeFechas(<DateTime>[for (int i = 0; i < 6; i++) j.add(Duration(days: 14 * i))]),
          'cada 2 semanas, los jueves');
      expect(ritmoDeFechas(<DateTime>[for (int i = 0; i < 4; i++) j.add(Duration(days: 7 * i))]),
          'cada semana, los jueves');
      expect(ritmoDeFechas(<DateTime>[DateTime(2026, 11, 14), DateTime(2026, 11, 21)]), 'cada semana, los sábados');
      expect(ritmoDeFechas(<DateTime>[DateTime(2026, 11, 15), DateTime(2026, 12, 15), DateTime(2027, 1, 15)]),
          'cada mes, el día 15');
      expect(ritmoDeFechas(<DateTime>[DateTime(2026, 11, 1), DateTime(2026, 11, 3), DateTime(2026, 11, 20)]), isNull);
    });

    test('F18: WhatsApp del san sin «0 de 1 persona»', () {
      expect(textoAvisosWaDelSan(0, 1, sinApp: 5), 'Nadie recibe avisos por WhatsApp todavía · 5 van sin la app (los llevas tú)');
      expect(textoAvisosWaDelSan(3, 4), '3 de 4 personas reciben avisos por WhatsApp');
      expect(textoAvisosWaDelSan(1, 2, sinApp: 1), '1 de 2 personas reciben avisos por WhatsApp · 1 va sin la app (la llevas tú)');
    });

    test('F7 y F72', () {
      expect(textoComisionAlEntregar(pct: 5, porEntrega: 300, moneda: Moneda.dop), 'Tu comisión: 5 % de cada entrega (RD\$300). La descuentas al entregar.');
      expect(textoTuComision(total: 600, entregado: 0, vencido: 0, pasoAlguna: true, moneda: Moneda.dop),
          'Tu comisión: RD\$600 en el san. Todavía no te han mandado nada. Faltan RD\$600 por venir.');
      expect(textoPagarLaDe(DateTime(2026, 12, 24)), 'Pagar la del 24 dic');
      expect(seccionesDelSan, <String>['Cobros', 'Ahora', 'Miembros']);
      expect(estadoConPildora('activo'), isFalse);
      expect(estadoConPildora('formando'), isTrue);
    });
  });

  group('un san pasado a MiSan', () {
    test('F3: un solo estado por puesto; F17: la deuda de la fecha 3 viene de antes de MiSan', () async {
      prepararReal(sanPasado());
      await sanesReales.cargar();
      final San san = sanPorId('s-1')!;
      expect(esSanClasico(san), isTrue);
      expect(indiceDeLaProxima(san), 3);
      final List<PuestoRonda> p = puestosDeFechas(san);
      expect(<EstadoPuesto>[for (final PuestoRonda x in p) x.estado], <EstadoPuesto>[
        EstadoPuesto.entregada,
        EstadoPuesto.entregada,
        EstadoPuesto.entregadaConDeuda,
        EstadoPuesto.proxima,
        EstadoPuesto.futura,
        EstadoPuesto.tuya,
      ]);
      expect(p[2].deben, <String>['Berta L.']);
      expect(etiquetaDePuesto(p[2]), 'Ya cobró · Berta L. debe');
      expect(p[5].mio, isTrue);
      final CuotaReal c = sanesReales.libro.cuotas.single;
      expect(esDeudaDeAntes(c), isTrue);
      expect(textoDeudaDeAntes('s-1'), 'De antes de MiSan · la anotaste al pasar el san');
      expect(descripcionDeRonda(p), contains('3 fechas ya cobradas (1 con deuda)'));
    });

    test('F7: con «A mí, y yo entrego» la comisión se descuenta al entregar, nunca «RD\$0»', () async {
      prepararReal(sanPasado(pct: 5, via: 'organizadora'));
      await sanesReales.cargar();
      final String? linea = lineaTuComisionReal(sanPorId('s-1')!);
      expect(linea, 'Tu comisión: 5 % de cada entrega (RD\$300). La descuentas al entregar.');
      expect(linea, isNot(contains('RD\$0')));
    });

    testWidgets('en el teléfono: «la cuota» y turnos, la tira con la leyenda de la ronda, «Ahora» y la deuda de antes',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      prepararReal(sanPasado());
      await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('la cuota', findRichText: true), findsOneWidget);
      expect(find.textContaining('turnos', findRichText: true), findsOneWidget);
      expect(find.textContaining('el número', findRichText: true), findsNothing);
      final Finder leyenda = find.byType(LeyendaRonda);
      for (final String l in <String>['Ya cobró', 'Debe', 'Próxima', 'Tú']) {
        expect(find.descendant(of: leyenda, matching: find.text(l)), findsOneWidget, reason: l);
      }
      expect(find.byType(MarcaDeuda), findsWidgets);
      expect(find.text('Ya cobró · Berta L. debe'), findsOneWidget);
      expect(find.text('Este mes'), findsNothing);
      await tester.tap(find.text('Ahora'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('de antes de MiSan · la anotaste al pasar el san'), findsOneWidget);
      expect(find.text('Cobra Elsa M.'), findsOneWidget);
      await cerrar(tester);
    });
  });
}
