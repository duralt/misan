import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

/// «Se rifa en cada entrega»: la bolsa, la rifa y los pagos.
void main() {
  Map<Miembro, int> neto(List<Transferencia> plan) {
    final Map<Miembro, int> r = <Miembro, int>{};
    for (final Transferencia t in plan) {
      expect(t.de, isNot(t.para), reason: 'nadie se paga a sí mismo');
      r[t.de] = (r[t.de] ?? 0) - t.monto;
      r[t.para] = (r[t.para] ?? 0) + t.monto;
    }
    return r;
  }

  test('rifarEntrega saca exactamente cuantos boletos distintos de la bolsa', () {
    final List<Boleto> todos = boletosDe(contabilidad);
    expect(todos.length, 100);
    final List<Boleto> r = rifarEntrega(bolsa: todos, cuantos: 10, clave: 'PRUEBA-1');
    expect(r.length, 10);
    expect(r.toSet().length, 10);
    expect(r.every(todos.contains), isTrue);
    expect(rifarEntrega(bolsa: todos, cuantos: 0, clave: 'X'), isEmpty);
    expect(rifarEntrega(bolsa: todos.take(3).toList(), cuantos: 10, clave: 'X').length, 3);
  });

  test('misma clave, mismo resultado, aunque la bolsa venga en otro orden', () {
    final List<Boleto> todos = boletosDe(contabilidad);
    final List<Boleto> al_reves = todos.reversed.toList();
    final List<Boleto> mezclada = <Boleto>[...todos.skip(37), ...todos.take(37)];
    final List<Boleto> a = rifarEntrega(bolsa: todos, cuantos: 10, clave: 'CONTA-2026-12-27-100');
    expect(rifarEntrega(bolsa: al_reves, cuantos: 10, clave: 'CONTA-2026-12-27-100'), a);
    expect(rifarEntrega(bolsa: mezclada, cuantos: 10, clave: 'CONTA-2026-12-27-100'), a);
    expect(rifarEntrega(bolsa: todos, cuantos: 10, clave: 'OTRA-CLAVE'), isNot(a));
  });

  test('la clave de la rifa: CODIGO-AAAA-MM-DD-quedaban-XXXX', () {
    expect(barrio.claveDeRifa(DateTime(2026, 12, 5), 5, 'Q7KM'), 'BARRIO-2026-12-05-5-Q7KM');
    final RegExp formato = RegExp(r'^BARRIO-\d{4}-\d{2}-\d{2}-\d+-[A-HJ-NP-Z2-9]{4}$');
    for (int i = 0; i < 50; i++) {
      final String suf = generarSufijo();
      expect(suf.length, 4);
      expect(formato.hasMatch(barrio.claveDeRifa(DateTime(2026, 12, 5), 5, suf)), isTrue, reason: suf);
    }
    final EstadoApp e = EstadoApp();
    expect(formato.hasMatch(e.rifasDe(barrio)[0].clave), isTrue);
    expect(formato.hasMatch(e.rifarAhora(barrio)!.clave), isTrue);
  });

  test('rifando entrega por entrega hasta vaciar la bolsa, cada boleto sale una vez', () {
    final List<Boleto> resta = boletosDe(barrio);
    final Set<Boleto> salidos = <Boleto>{};
    final List<DateTime> fechas = barrio.fechasCobro;
    expect(fechas.length, 8);
    for (int i = 0; i < 8; i++) {
      final List<Boleto> r = rifarEntrega(
          bolsa: resta, cuantos: 1, clave: barrio.claveDeRifa(fechas[i], resta.length, 'ABCD'));
      expect(r.length, 1);
      expect(salidos.add(r.single), isTrue, reason: 'no repite');
      resta.remove(r.single);
    }
    expect(resta, isEmpty);
    expect(salidos.length, 8);
  });

  test('bolsa por números (Contabilidad, 10 por entrega): cada entrega suma 10 números', () {
    final San san = contabilidad;
    final List<Boleto> resta = boletosDe(san);
    final Map<Miembro, int> cobrados = <Miembro, int>{};
    for (int i = 0; i < san.nFechas; i++) {
      final String clave = san.claveDeRifa(san.fechasCobro[i], resta.length, 'ABCD');
      final List<Boleto> r = rifarEntrega(bolsa: resta, cuantos: san.numerosPorFecha, clave: clave);
      final List<Cobro> cobran = cobranDe(r);
      expect(cobran.fold(0, (int a, Cobro c) => a + c.numeros), 10);
      for (final Boleto b in r) {
        resta.remove(b);
      }
      // La persona cobra por cada boleto suyo que salió.
      for (final Transferencia t in entregasDeRifa(san, r)) {
        final int boletos = r.where((Boleto b) => b.miembro == t.para).length;
        expect(t.monto, boletos * san.cobroPorNumero);
      }
      for (final Boleto b in r) {
        cobrados[b.miembro] = (cobrados[b.miembro] ?? 0) + 1;
      }
    }
    expect(resta, isEmpty);
    for (final Participacion p in san.participaciones) {
      expect(cobrados[p.miembro], p.numeros, reason: p.miembro.nombre);
    }
  });

  test('plan al reunir: todos pagan su cuota completa a la organizadora y ella entrega el cobro', () {
    final San san = contabilidad;
    final Miembro org = san.organizadora;
    final List<Boleto> r = rifarEntrega(
        bolsa: boletosDe(san), cuantos: 10, clave: san.claveDeRifa(san.fechasCobro[0], 100, 'ABCD'));
    final List<Transferencia> antes = pagosAlReunir(san);
    final List<Transferencia> despues = entregasDeRifa(san, r);
    for (final Transferencia t in antes) {
      expect(t.para, org);
      expect(t.monto, san.cuotaDe(t.de));
    }
    expect(antes.length, san.participaciones.length - 1);
    for (final Transferencia t in despues) {
      expect(t.de, org);
      expect(t.monto, r.where((Boleto b) => b.miembro == t.para).length * san.cobroPorNumero);
    }
    // Los totales cuadran: cada quien queda con (lo que cobra − su cuota), la organizadora incluida.
    final Map<Miembro, int> n = neto(<Transferencia>[...antes, ...despues]);
    for (final Participacion p in san.participaciones) {
      final int cobra = r.where((Boleto b) => b.miembro == p.miembro).length * san.cobroPorNumero;
      expect(n[p.miembro] ?? 0, cobra - san.cuotaDe(p.miembro), reason: p.miembro.nombre);
    }
    expect(n.values.fold(0, (int a, int b) => a + b), 0);
  });

  test('si gana la organizadora, no hay entrega y no se transfiere a sí misma', () {
    final List<Transferencia> e =
        entregasDeRifa(barrio, <Boleto>[const Boleto(Gente.yokasta, 1)]);
    expect(e, isEmpty);
    final Map<Miembro, int> n = neto(pagosAlReunir(barrio));
    expect(n[Gente.yokasta], 7000);
  });

  test('unos días antes: el plan de siempre con los ganadores como los que cobran', () {
    final San san = barrio;
    final List<Boleto> r = <Boleto>[const Boleto(Gente.junior, 1)];
    final List<Transferencia> plan = pagosDiasAntes(san, r);
    final Map<Miembro, int> n = neto(plan);
    for (final Participacion p in san.participaciones) {
      final int cobra = p.miembro == Gente.junior ? san.cobroPorNumero : 0;
      expect(n[p.miembro] ?? 0, cobra - san.cuotaDe(p.miembro), reason: p.miembro.nombre);
    }
  });

  test('San del barrio: tres entregas ya rifadas, la próxima lista y la rifa no se repite', () {
    final EstadoApp e = EstadoApp();
    final List<Rifa> hechas = e.rifasDe(barrio);
    expect(hechas.length, 3);
    expect(hechas.map((Rifa r) => fechaCorta(r.fecha)).toList(),
        <String>['sábado 14 nov', 'sábado 21 nov', 'sábado 28 nov']);
    expect(hechas[0].clave, 'BARRIO-2026-11-14-8-H4TZ');
    expect(hechas[1].conPapelito, isTrue);
    expect(hechas[1].clave, '');
    expect(hechas[1].salieron.single.miembro, Gente.pedro);
    expect(hechas[1].anotadaPor, Gente.yokasta);
    expect(hechas[2].clave, 'BARRIO-2026-11-28-6-R7WE');
    expect(hechas.where((Rifa r) => r.conPapelito).length, 1);
    expect(e.bolsaDe(barrio).length, 5);
    expect(fechaCorta(e.proximaEntrega(barrio)!), 'sábado 5 dic');
    expect(e.faltanPorPagar(barrio), 0);
    expect(e.listoParaRifar(barrio), isTrue);

    final Rifa? r = e.rifarAhora(barrio, sufijo: 'Q7KM');
    expect(r, isNotNull);
    expect(r!.clave, 'BARRIO-2026-12-05-5-Q7KM');
    expect(r.salieron.single.miembro, Gente.ramon);
    expect(e.rifasDe(barrio).length, 4);
    expect(e.bolsaDe(barrio).length, 4);
    expect(fechaCorta(e.proximaEntrega(barrio)!), 'sábado 12 dic');
    // Los pagos de la próxima llegan por confirmar: no se puede rifar ni anotar hasta confirmarlos.
    // Solo cuenta ya la propia cuota de quien organiza.
    expect(e.pagaronDe(barrio), <Miembro>{barrio.organizadora});
    expect(e.faltanPorPagar(barrio), 7);
    expect(e.rifarAhora(barrio), isNull);
    expect(e.anotarPapelito(barrio, <Boleto>[e.bolsaDe(barrio).first]), isNull);
    expect(e.rifasDe(barrio).length, 4);
    expect(e.bandeja.any((Aviso a) => a.texto == 'Salió Ramón P. en la rifa del sábado 5 dic'), isTrue);
  });

  test('con 7 de 8 confirmados la rifa no se activa; con 8 sí', () {
    final EstadoApp e = EstadoApp();
    e.rifarAhora(barrio);
    final List<Miembro> todos = <Miembro>[
      for (final Participacion p in barrio.participaciones)
        if (p.miembro != barrio.organizadora) p.miembro,
    ];
    for (final Miembro m in todos.take(6)) {
      e.confirmarPagoRifa(barrio, m);
    }
    expect(e.faltanPorPagar(barrio), 1);
    expect(e.listoParaRifar(barrio), isFalse);
    expect(e.rifarAhora(barrio), isNull);
    expect(e.anotarPapelito(barrio, <Boleto>[e.bolsaDe(barrio).first]), isNull);
    e.confirmarPagoRifa(barrio, todos.last);
    expect(e.listoParaRifar(barrio), isTrue);
    expect(e.rifarAhora(barrio), isNotNull);
    expect(e.rifasDe(barrio).length, 5);
  });

  test('bolsa vacía: rifando todas las entregas el san termina y no se rifa más', () {
    final EstadoApp e = EstadoApp();
    final Set<Boleto> salidos = <Boleto>{for (final Rifa r in e.rifasDe(barrio)) ...r.salieron};
    while (e.proximaEntrega(barrio) != null) {
      final Rifa? r = e.rifarAhora(barrio);
      expect(r, isNotNull);
      expect(salidos.add(r!.salieron.single), isTrue);
      for (final Participacion p in barrio.participaciones) {
        e.confirmarPagoRifa(barrio, p.miembro);
      }
    }
    expect(e.bolsaDe(barrio), isEmpty);
    expect(e.rifasDe(barrio).length, 8);
    expect(salidos.length, 8);
    expect(e.entregadoEnRifas(barrio), 64000);
    expect(e.listoParaRifar(barrio), isFalse);
    expect(e.rifarAhora(barrio), isNull);
  });

  test('con papelito: queda anotada, con quién la anotó, y sale de la bolsa', () {
    final EstadoApp e = EstadoApp();
    final Boleto b = e.bolsaDe(barrio).first;
    final Rifa? r = e.anotarPapelito(barrio, <Boleto>[b]);
    expect(r, isNotNull);
    expect(r!.conPapelito, isTrue);
    expect(r.anotadaPor, Gente.yokasta);
    expect(e.bolsaDe(barrio).contains(b), isFalse);
    expect(e.bolsaDe(barrio).length, 4);
  });

  test('el papelito por números pide exactamente n boletos distintos', () {
    final EstadoApp e = EstadoApp();
    final San san = contabilidad;
    expect(san.numerosPorFecha, 10);
    final List<Boleto> bolsa10 = e.bolsaDe(san).take(10).toList();
    expect(e.anotarPapelito(san, bolsa10.take(9).toList()), isNull);
    expect(e.anotarPapelito(san, <Boleto>[...bolsa10, e.bolsaDe(san)[10]]), isNull);
    expect(e.anotarPapelito(san, <Boleto>[...bolsa10.take(9), bolsa10.first]), isNull);
    final Rifa? r = e.anotarPapelito(san, bolsa10);
    expect(r, isNotNull);
    expect(r!.salieron.length, 10);
    expect(e.bolsaDe(san).length, 90);
  });
}
