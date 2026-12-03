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

  test('la clave de la rifa tiene el formato BARRIO-2026-12-05-5', () {
    expect(barrio.claveDeRifa(DateTime(2026, 12, 5), 5), 'BARRIO-2026-12-05-5');
  });

  test('rifando entrega por entrega hasta vaciar la bolsa, cada boleto sale una vez', () {
    final List<Boleto> resta = boletosDe(barrio);
    final Set<Boleto> salidos = <Boleto>{};
    final List<DateTime> fechas = barrio.fechasCobro;
    expect(fechas.length, 8);
    for (int i = 0; i < 8; i++) {
      final List<Boleto> r = rifarEntrega(
          bolsa: resta, cuantos: 1, clave: barrio.claveDeRifa(fechas[i], resta.length));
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
      final String clave = san.claveDeRifa(san.fechasCobro[i], resta.length);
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
        bolsa: boletosDe(san), cuantos: 10, clave: san.claveDeRifa(san.fechasCobro[0], 100));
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
        <String>['sáb 14 nov', 'sáb 21 nov', 'sáb 28 nov']);
    expect(hechas[0].clave, 'BARRIO-2026-11-14-8');
    expect(hechas[1].conPapelito, isTrue);
    expect(hechas[1].anotadaPor, Gente.yokasta);
    expect(hechas[2].clave, 'BARRIO-2026-11-28-6');
    expect(hechas.where((Rifa r) => r.conPapelito).length, 1);
    expect(e.bolsaDe(barrio).length, 5);
    expect(fechaCorta(e.proximaEntrega(barrio)!), 'sáb 5 dic');
    expect(e.faltanPorPagar(barrio), 0);
    expect(e.listoParaRifar(barrio), isTrue);

    final Rifa? r = e.rifarAhora(barrio);
    expect(r, isNotNull);
    expect(r!.clave, 'BARRIO-2026-12-05-5');
    expect(r.salieron.single.miembro, Gente.junior);
    expect(e.rifasDe(barrio).length, 4);
    expect(e.bolsaDe(barrio).length, 4);
    expect(fechaCorta(e.proximaEntrega(barrio)!), 'sáb 12 dic');
    expect(e.pagaronDe(barrio), isEmpty);
    // No se puede repetir ni anotar otra: hasta que paguen no está lista.
    expect(e.rifarAhora(barrio), isNull);
    expect(e.anotarPapelito(barrio, e.bolsaDe(barrio).first), isNull);
    expect(e.rifasDe(barrio).length, 4);
    expect(e.bandeja.any((Aviso a) => a.texto == 'Salió Junior M. en la rifa del sáb 5 dic'), isTrue);
  });

  test('con papelito: queda anotada, con quién la anotó, y sale de la bolsa', () {
    final EstadoApp e = EstadoApp();
    final Boleto b = e.bolsaDe(barrio).first;
    final Rifa? r = e.anotarPapelito(barrio, b);
    expect(r, isNotNull);
    expect(r!.conPapelito, isTrue);
    expect(r.anotadaPor, Gente.yokasta);
    expect(e.bolsaDe(barrio).contains(b), isFalse);
    expect(e.bolsaDe(barrio).length, 4);
  });
}
