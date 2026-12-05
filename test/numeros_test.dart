import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

/// Reparto de cobros y plan de pagos de los sanes «por números».
/// Las cuentas tienen que cuadrar siempre.
void main() {
  /// Lo que cobra cada fecha, como «nombre:números».
  List<List<String>> comoTexto(List<List<Cobro>> r) => <List<String>>[
        for (final List<Cobro> f in r)
          <String>[for (final Cobro c in f) '${c.miembro.nombre}:${c.numeros}'],
      ];

  const List<List<String>> esperadoConta = <List<String>>[
    <String>['Lisbeth Ortiz:5', 'Franklin Tavárez:5'],
    <String>['Junior Matos:6', 'Ana Lucía Féliz:4'],
    <String>['Eddy Núñez:4', 'Wilkin Sosa:4', 'Anderson Vólquez:2'],
    <String>['Marisol Cabrera:3', 'Johan Tejeda:3', 'Domingo Báez:3', 'Wanda Encarnación:1'],
    <String>['Massiel Ureña:5', 'Yudelka Batista:5'],
    <String>['Rafael Rodríguez:5', 'Mildred Peña:5'],
    <String>['Yaneris Polanco:2', 'Ramón Peña:2', 'Esmeralda Cruz:2', 'Luis Rodríguez:2', 'Kelvin Mejía:1', 'Altagracia Rodríguez:1'],
    <String>['Nena Rodríguez:6', 'Yokasta Rodríguez:4'],
    <String>['Carolina Mejía:4', 'Katherine Ventura:3', 'Darío Santana:3'],
    <String>['Rosaura Guzmán:6', 'Pedro Almonte:4'],
  ];

  test('CONTA-2026: el reparto es el esperado, literal', () {
    expect(comoTexto(contabilidad.cobros), esperadoConta);
  });

  test('repartirCobros con el reparto de Contabilidad: 10 fechas de 10, sin divisiones', () {
    final List<List<Cobro>> r = repartirCobros(
        gente: contabilidad.participaciones, fechas: 10, porFecha: 10, clave: 'CONTA-2026');
    expect(r.length, 10);
    for (final List<Cobro> f in r) {
      expect(f.fold(0, (int a, Cobro c) => a + c.numeros), 10);
    }
    // Cada persona cobra exactamente sus números y en una sola fecha.
    for (final Participacion p in contabilidad.participaciones) {
      int total = 0;
      int fechas = 0;
      for (final List<Cobro> f in r) {
        final Iterable<Cobro> mias = f.where((Cobro c) => c.miembro == p.miembro);
        total += mias.fold(0, (int a, Cobro c) => a + c.numeros);
        if (mias.isNotEmpty) fechas++;
      }
      expect(total, p.numeros, reason: p.miembro.nombre);
      expect(fechas, 1, reason: p.miembro.nombre);
    }
  });

  test('la misma clave da el mismo resultado; otra clave, otro', () {
    List<List<Cobro>> con(String clave) => repartirCobros(
        gente: contabilidad.participaciones, fechas: 10, porFecha: 10, clave: clave);
    expect(comoTexto(con('CONTA-2026')), comoTexto(con('CONTA-2026')));
    expect(comoTexto(con('CONTA-2026')), isNot(comoTexto(con('OTRA-CLAVE'))));
  });

  test('sin reparto perfecto (6, 6, 6, 6, 6 y 10): hay divisiones y las sumas cuadran', () {
    final List<Participacion> gente = <Participacion>[
      Participacion(Gente.ana, 6),
      Participacion(Gente.ramon, 6),
      Participacion(Gente.massiel, 6),
      Participacion(Gente.pedro, 6),
      Participacion(Gente.wanda, 6),
      Participacion(Gente.junior, 10),
    ];
    final List<List<Cobro>> r =
        repartirCobros(gente: gente, fechas: 4, porFecha: 10, clave: 'PARTES-1');
    for (final List<Cobro> f in r) {
      expect(f.fold(0, (int a, Cobro c) => a + c.numeros), 10);
    }
    int conDivision = 0;
    for (final Participacion p in gente) {
      int total = 0;
      int fechas = 0;
      for (final List<Cobro> f in r) {
        final Iterable<Cobro> mias = f.where((Cobro c) => c.miembro == p.miembro);
        total += mias.fold(0, (int a, Cobro c) => a + c.numeros);
        if (mias.isNotEmpty) fechas++;
      }
      expect(total, p.numeros, reason: p.miembro.nombre);
      if (fechas > 1) conDivision++;
    }
    expect(conDivision, greaterThan(0));
  });

  test('las cuentas del San de Contabilidad cuadran', () {
    final San s = contabilidad;
    expect(s.participaciones.length, 28);
    expect(s.totalNumeros, 100);
    expect(s.errorDeNumeros, isNull);
    expect(s.nFechas, 10);
    expect(s.cobroPorNumero, 10000);
    expect(s.cuotaDe(Gente.yokasta), 4000);
    expect(s.cobroDe(Gente.yokasta), 40000);
    // Lo que se paga en una fecha es lo que se cobra.
    final int paga = s.participaciones.fold(0, (int a, Participacion p) => a + s.cuotaDe(p.miembro));
    expect(paga, 100000);
    expect(s.cobros.length, s.fechasCobro.length);
    expect(fechaCorta(s.fechasCobro[1]), 'dom 27 dic');
    expect(s.proximaFecha, 1);
  });

  test('un san «igual» sigue igual: todas las participaciones valen 1', () {
    expect(oficina.modalidad, ModalidadSan.igual);
    expect(oficina.topeNumeros, 1);
    expect(oficina.numerosPorFecha, 1);
    expect(oficina.valorNumero, oficina.cuota);
    expect(oficina.participaciones.every((Participacion p) => p.numeros == 1), isTrue);
  });

  /// Revisa las garantías de un plan.
  void revisar(San san, List<Cobro> cobran, List<Transferencia> plan, {bool directo = false}) {
    final Map<Miembro, int> sale = <Miembro, int>{};
    final Map<Miembro, int> entra = <Miembro, int>{};
    for (final Transferencia t in plan) {
      expect(t.monto, greaterThan(0));
      expect(t.de, isNot(t.para));
      sale[t.de] = (sale[t.de] ?? 0) + t.monto;
      entra[t.para] = (entra[t.para] ?? 0) + t.monto;
    }
    final Set<Miembro> cobradores = <Miembro>{for (final Cobro c in cobran) c.miembro};
    final Miembro org = san.organizadora;
    // El dinero que entra es igual al que sale en total.
    expect(sale.values.fold(0, (int a, int b) => a + b),
        entra.values.fold(0, (int a, int b) => a + b));
    // Cada cobrador queda con (cobro − su cuota) recibido, descontando lo que reenvía la organizadora.
    for (final Participacion p in san.participaciones) {
      final int cobro =
          cobran.where((Cobro c) => c.miembro == p.miembro).fold(0, (int a, Cobro c) => a + c.numeros * san.cobroPorNumero);
      final int neto = (entra[p.miembro] ?? 0) - (sale[p.miembro] ?? 0);
      // Neto de cada persona = cobro − su cuota, salvo la organizadora si pasó dinero ajeno.
      if (p.miembro == org) continue;
      expect(neto, cobro - san.cuotaDe(p.miembro), reason: p.miembro.nombre);
    }
    // Y el neto de la organizadora también cuadra con lo suyo.
    final int cobroOrg =
        cobran.where((Cobro c) => c.miembro == org).fold(0, (int a, Cobro c) => a + c.numeros * san.cobroPorNumero);
    expect((entra[org] ?? 0) - (sale[org] ?? 0), cobroOrg - san.cuotaDe(org));
    if (directo) {
      // En directo, cada pagador transfiere en total su cuota.
      for (final Participacion p in san.participaciones) {
        if (cobradores.contains(p.miembro)) continue;
        expect(sale[p.miembro] ?? 0, san.cuotaDe(p.miembro), reason: p.miembro.nombre);
      }
    }
  }

  test('planDePagos directo: cada pagador paga su cuota y cada cobrador recibe cobro − cuota', () {
    final San san = contabilidad;
    for (int i = 0; i < san.nFechas; i++) {
      final List<Transferencia> plan = planDePagos(
          san: san, cobranEsaFecha: san.cobros[i], todosVia: PagoVia.directo);
      revisar(san, san.cobros[i], plan, directo: true);
      // Como máximo (cobradores − 1) pagadores se dividen.
      final Map<Miembro, int> partes = <Miembro, int>{};
      for (final Transferencia t in plan) {
        partes[t.de] = (partes[t.de] ?? 0) + 1;
      }
      final int divididos = partes.values.where((int n) => n > 1).length;
      expect(divididos, lessThanOrEqualTo(san.cobros[i].length - 1));
      // Quien cobra no se transfiere a sí mismo ni paga su propia cuota.
      for (final Cobro c in san.cobros[i]) {
        expect(plan.any((Transferencia t) => t.de == c.miembro), isFalse);
      }
    }
  });

  test('planDePagos con una cuota que se divide entre dos cobradores', () {
    final San san = contabilidad;
    // Fecha de muestra: Junior (6) y Ana (4) cobran; hay pagadores de 3, 5 y más que se parten.
    final List<Cobro> cobran = <Cobro>[Cobro(Gente.junior, 5), Cobro(Gente.ana, 5)];
    final List<Transferencia> plan =
        planDePagos(san: san, cobranEsaFecha: cobran, todosVia: PagoVia.directo);
    revisar(san, cobran, plan, directo: true);
  });

  test('planDePagos a la organizadora: todos pagan a Yokasta y ella paga a quien cobra', () {
    final San san = contabilidad;
    for (int i = 0; i < san.nFechas; i++) {
      final List<Cobro> cobran = san.cobros[i];
      final List<Transferencia> plan = planDePagos(
          san: san, cobranEsaFecha: cobran, todosVia: PagoVia.organizadora);
      revisar(san, cobran, plan);
      final Miembro org = san.organizadora;
      final Set<Miembro> cobradores = <Miembro>{for (final Cobro c in cobran) c.miembro};
      for (final Transferencia t in plan) {
        // Todo pasa por la organizadora.
        expect(t.de == org || t.para == org, isTrue);
        // Quien cobra (y no es ella) solo recibe de ella.
        if (cobradores.contains(t.para) && t.para != org) expect(t.de, org);
      }
      // Cada pagador que no es ella transfiere en total su cuota a ella.
      for (final Participacion p in san.participaciones) {
        if (cobradores.contains(p.miembro) || p.miembro == org) continue;
        final int a = plan
            .where((Transferencia t) => t.de == p.miembro)
            .fold(0, (int s, Transferencia t) => s + t.monto);
        expect(a, san.cuotaDe(p.miembro), reason: p.miembro.nombre);
      }
    }
  });

  test('Junior cobra por la organizadora: solo Yokasta le transfiere', () {
    final San san = contabilidad;
    int visto = 0;
    for (int i = 0; i < san.nFechas; i++) {
      final List<Cobro> cobran = san.cobros[i];
      if (!cobran.any((Cobro c) => c.miembro == Gente.junior)) continue;
      visto++;
      final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: cobran);
      revisar(san, cobran, plan);
      for (final Transferencia t in plan) {
        if (t.para == Gente.junior) expect(t.de, Gente.yokasta);
      }
      final int recibido = plan
          .where((Transferencia t) => t.para == Gente.junior)
          .fold(0, (int a, Transferencia t) => a + t.monto);
      expect(recibido, san.cobroDe(Gente.junior) - san.cuotaDe(Gente.junior));
    }
    expect(visto, 1);
  });

  test('Yokasta, organizadora y pagadora: su parte nunca se transfiere a sí misma', () {
    final San san = contabilidad;
    final List<Cobro> cobran = <Cobro>[Cobro(Gente.junior, 10)];
    final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: cobran);
    revisar(san, cobran, plan);
    expect(plan.any((Transferencia t) => t.de == t.para), isFalse);
    // Todo lo que recibe Junior viene de Yokasta, en una sola transferencia.
    expect(plan.where((Transferencia t) => t.para == Gente.junior).length, 1);
  });

  test('la próxima fecha de Yokasta: paga su cuota de RD\$4,000 a una sola persona', () {
    final EstadoApp e = EstadoApp();
    final List<Transferencia> pagos = e.pagosDeLaSesion(contabilidad);
    expect(pagos.fold(0, (int a, Transferencia t) => a + t.monto), 4000);
  });

  // ---------- 0.5.1: guardas y cuentas por persona ----------

  /// Un san «por números» de prueba (la organizadora es siempre Yokasta).
  San sanDe(
    List<Participacion> gente, {
    required int porFecha,
    int valor = 1000,
    PagoVia via = PagoVia.directo,
    String clave = 'PRUEBA-1',
  }) =>
      San(
        id: 'prueba',
        nombre: 'San de prueba',
        rol: Rol.administras,
        cuota: valor,
        frecuencia: 'mensual',
        numeros: gente.fold(0, (int a, Participacion p) => a + p.numeros),
        ganancia: 0,
        entrega: 0,
        fechaCuota: '27 dic',
        proximo: 0,
        tuNumero: 0,
        administradora: 'Yokasta R.',
        turnos: const <Turno>[],
        cuotas: const <CuotaMiembro>[],
        gracia: 2,
        orden: OrdenSan.sorteo,
        ordenFecha: '2 nov',
        ordenPor: 'Yokasta R.',
        clave: clave,
        modalidad: ModalidadSan.porNumeros,
        pagoVia: via,
        valorNumero: valor,
        topeNumeros: 10,
        numerosPorFecha: porFecha,
        participaciones: gente,
      );

  /// Lo que sale y lo que entra de cada persona en un plan.
  (Map<Miembro, int>, Map<Miembro, int>) flujos(List<Transferencia> plan) {
    final Map<Miembro, int> sale = <Miembro, int>{};
    final Map<Miembro, int> entra = <Miembro, int>{};
    for (final Transferencia t in plan) {
      expect(t.de, isNot(t.para), reason: 'nadie se paga a sí mismo');
      sale[t.de] = (sale[t.de] ?? 0) + t.monto;
      entra[t.para] = (entra[t.para] ?? 0) + t.monto;
    }
    return (sale, entra);
  }

  /// Conservación: lo que transfiere − lo que recibe = su cuota − lo que cobra esa fecha.
  /// Vale para todos, también para quien cobra y para la organizadora.
  void conserva(San san, List<Cobro> cobran, List<Transferencia> plan) {
    final (Map<Miembro, int> sale, Map<Miembro, int> entra) = flujos(plan);
    for (final Participacion p in san.participaciones) {
      final int cobra = cobran
          .where((Cobro c) => c.miembro == p.miembro)
          .fold(0, (int a, Cobro c) => a + c.numeros * san.cobroPorNumero);
      expect((sale[p.miembro] ?? 0) - (entra[p.miembro] ?? 0), san.cuotaDe(p.miembro) - cobra,
          reason: p.miembro.nombre);
    }
  }

  test('conservación por persona en cada fecha, en las tres formas de pago', () {
    final San san = contabilidad;
    for (int i = 0; i < san.nFechas; i++) {
      for (final PagoVia? via in <PagoVia?>[null, PagoVia.directo, PagoVia.organizadora]) {
        final List<Transferencia> plan =
            planDePagos(san: san, cobranEsaFecha: san.cobros[i], todosVia: via);
        conserva(san, san.cobros[i], plan);
      }
    }
  });

  test('pocas fechas: alguien cobra menos que su cuota (en partes) y las cuentas cuadran', () {
    final List<Participacion> gente = <Participacion>[
      Participacion(Gente.ana, 6),
      Participacion(Gente.ramon, 6),
      Participacion(Gente.massiel, 6),
      Participacion(Gente.pedro, 6),
      Participacion(Gente.wanda, 6),
      Participacion(Gente.junior, 10),
    ];
    // Con 2 fechas cada número cobra 2 cuotas; quien cobra 1 o 2 números de 6 cobra menos que paga.
    bool visto = false;
    for (int k = 0; k < 40 && !visto; k++) {
      final San san = sanDe(gente, porFecha: 20, clave: 'PARTES-$k');
      expect(san.nFechas, 2);
      for (int i = 0; i < san.nFechas; i++) {
        final List<Cobro> cobran = san.cobros[i];
        final bool parcial = cobran.any((Cobro c) =>
            c.numeros * san.cobroPorNumero < san.cuotaDe(c.miembro));
        if (!parcial) continue;
        visto = true;
        for (final PagoVia? via in <PagoVia?>[null, PagoVia.directo, PagoVia.organizadora]) {
          final List<Transferencia> plan =
              planDePagos(san: san, cobranEsaFecha: cobran, todosVia: via);
          conserva(san, cobran, plan);
        }
      }
    }
    expect(visto, isTrue, reason: 'debe existir un reparto con cobro menor que la cuota');
  });

  test('la organizadora paga a quien cobra por ella; su parte va dentro y no se paga a sí misma', () {
    final List<Participacion> gente = <Participacion>[
      Participacion(Gente.yokasta, 3),
      Participacion(Gente.junior, 3, recibeVia: PagoVia.organizadora),
      Participacion(Gente.ana, 3),
      Participacion(Gente.ramon, 3),
    ];
    final San san = sanDe(gente, porFecha: 3);
    expect(san.nFechas, 4);
    int visto = 0;
    for (int i = 0; i < san.nFechas; i++) {
      final List<Cobro> cobran = san.cobros[i];
      if (!cobran.any((Cobro c) => c.miembro == Gente.junior)) continue;
      visto++;
      final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: cobran);
      conserva(san, cobran, plan);
      final (Map<Miembro, int> sale, Map<Miembro, int> entra) = flujos(plan);
      // Junior recibe de una sola transferencia, de Yokasta, por todo (cobro − su cuota).
      final List<Transferencia> aJunior =
          plan.where((Transferencia t) => t.para == Gente.junior).toList();
      expect(aJunior.length, 1);
      expect(aJunior.single.de, Gente.yokasta);
      final int cobraJunior = cobran
          .where((Cobro c) => c.miembro == Gente.junior)
          .fold(0, (int a, Cobro c) => a + c.numeros * san.cobroPorNumero);
      expect(aJunior.single.monto, cobraJunior - san.cuotaDe(Gente.junior));
      // Su propia parte va dentro: reenvía más de lo que recibe, justo su cuota.
      expect((sale[Gente.yokasta] ?? 0) - (entra[Gente.yokasta] ?? 0), san.cuotaDe(Gente.yokasta));
    }
    expect(visto, 1);
  });

  test('pagoVia = organizadora sin excepciones: todos le pagan a ella y ella a cada cobrador', () {
    final List<Participacion> gente = <Participacion>[
      Participacion(Gente.yokasta, 2),
      Participacion(Gente.junior, 2),
      Participacion(Gente.ana, 2),
      Participacion(Gente.ramon, 2),
      Participacion(Gente.pedro, 2),
    ];
    final San san = sanDe(gente, porFecha: 2, via: PagoVia.organizadora);
    expect(san.nFechas, 5);
    for (final Participacion p in gente) {
      expect(san.recibeViaDe(p.miembro), PagoVia.organizadora);
    }
    for (int i = 0; i < san.nFechas; i++) {
      final List<Cobro> cobran = san.cobros[i];
      final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: cobran);
      conserva(san, cobran, plan);
      final Set<Miembro> cobradores = <Miembro>{for (final Cobro c in cobran) c.miembro};
      for (final Transferencia t in plan) {
        expect(t.de == Gente.yokasta || t.para == Gente.yokasta, isTrue);
        // Quien cobra (y no es ella) solo recibe de ella.
        if (cobradores.contains(t.para) && t.para != Gente.yokasta) expect(t.de, Gente.yokasta);
      }
      // Cada cobrador que no es ella recibe una transferencia de Yokasta.
      for (final Miembro m in cobradores) {
        if (m == Gente.yokasta) continue;
        expect(plan.any((Transferencia t) => t.de == Gente.yokasta && t.para == m), isTrue,
            reason: m.nombre);
      }
    }
  });

  test('errorDeNumeros: el total no se divide exacto', () {
    final San san = sanDe(<Participacion>[
      Participacion(Gente.ana, 4),
      Participacion(Gente.ramon, 3),
      Participacion(Gente.junior, 3),
    ], porFecha: 3);
    expect(san.totalNumeros, 10);
    expect(san.errorDeNumeros, 'El cupo (10) debe repartirse exacto entre 3 números por fecha');
    expect(san.nFechas, 0);
    expect(san.cobros, isEmpty);
    expect(san.fechasCobro, isEmpty);
    expect(planDePagos(san: san, cobranEsaFecha: const <Cobro>[]), isEmpty);
  });

  test('errorDeNumeros: cero números por fecha no lanza y no hace cuentas', () {
    final San san = sanDe(<Participacion>[
      Participacion(Gente.ana, 5),
      Participacion(Gente.ramon, 5),
    ], porFecha: 0);
    expect(san.errorDeNumeros, 'El cupo (10) debe repartirse exacto entre 0 números por fecha');
    expect(san.nFechas, 0);
    expect(san.cobros, isEmpty);
    expect(san.cobroPorNumero, 0);
    expect(planDePagos(san: san, cobranEsaFecha: const <Cobro>[]), isEmpty);
    expect(repartirCobros(gente: san.participaciones, fechas: 2, porFecha: 0, clave: 'X'), isEmpty);
  });

  test('el caché de cobros distingue sanes con la misma clave pero otro reparto', () {
    final List<Participacion> a = <Participacion>[
      Participacion(Gente.ana, 2), Participacion(Gente.ramon, 2)];
    final List<Participacion> b = <Participacion>[
      Participacion(Gente.ana, 3), Participacion(Gente.ramon, 1)];
    final San x = sanDe(a, porFecha: 2);
    final San y = sanDe(b, porFecha: 2);
    expect(comoTexto(x.cobros), isNot(comoTexto(y.cobros)));
    final San z = sanDe(a, porFecha: 1);
    expect(z.nFechas, 4);
    expect(x.nFechas, 2);
  });

  test('lo que pasa por la organizadora: solo quienes cobran por ella, sin su aporte', () {
    final San san = contabilidad;
    final Miembro org = san.organizadora;
    int conPaso = 0;
    for (int i = 0; i < san.nFechas; i++) {
      final List<Cobro> cobran = san.cobros[i];
      final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: cobran);
      final List<Miembro> por = cobranPorLaOrganizadora(san, plan);
      // Solo quien cobra por ella (recibeVia efectivo = organizadora), nunca ella ni los directos.
      for (final Miembro m in por) {
        expect(san.recibeViaDe(m), PagoVia.organizadora);
        expect(m, isNot(org));
      }
      // Lo que falta a esos cobradores, menos lo que ella misma aporta.
      int falta = 0;
      for (final Miembro m in por) {
        final int cobra = cobran
            .where((Cobro c) => c.miembro == m)
            .fold(0, (int a, Cobro c) => a + c.numeros * san.cobroPorNumero);
        falta += cobra - san.cuotaDe(m);
      }
      final int directoDeOrg = plan
          .where((Transferencia t) => t.de == org && !por.contains(t.para))
          .fold(0, (int a, Transferencia t) => a + t.monto);
      final bool orgCobra = cobran.any((Cobro c) => c.miembro == org);
      final int aporte = orgCobra ? 0 : (san.cuotaDe(org) - directoDeOrg).clamp(0, falta);
      expect(pasaPorLaOrganizadora(san, plan, cobran), falta - aporte, reason: 'fecha $i');
      if (por.isNotEmpty) conPaso++;
    }
    expect(conPaso, 1);
    // 27 dic: cobra Junior (por ella) y Ana; Ana cobra directo y no cuenta.
    final List<Cobro> cobran = san.cobros[1];
    final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: cobran);
    expect(cobranPorLaOrganizadora(san, plan), <Miembro>[Gente.junior]);
    expect(pasaPorLaOrganizadora(san, plan, cobran), 54000);
  });

  // ---------- 0.8: sugerencias para cuadrar el cupo ----------

  List<String> formas(int quedan, int tope) => <String>[
        for (final List<(int, int)> f in sugerenciasCupo(quedan, tope)) textoSugerencia(f),
      ];

  test('sugerenciasCupo: quedan 13, tope 5', () {
    expect(formas(13, 5), <String>['2 de 5 y 1 de 3', '1 de 5 y 2 de 4', '1 de 4 y 3 de 3']);
  });

  test('sugerenciasCupo: quedan 20, tope 5', () {
    expect(formas(20, 5), <String>['4 personas de 5', '5 personas de 4', '10 personas de 2']);
  });

  test('sugerenciasCupo: quedan 1 y quedan 0', () {
    expect(formas(1, 5), <String>['1 persona de 1']);
    expect(sugerenciasCupo(0, 5), isEmpty);
  });

  test('sugerenciasCupo: nunca más de 3, sin repetir, y todas suman lo que queda', () {
    for (int tope = 1; tope <= 8; tope++) {
      for (int quedan = 1; quedan <= 60; quedan++) {
        final List<List<(int, int)>> todas = sugerenciasCupo(quedan, tope);
        expect(todas.length, inInclusiveRange(1, 3), reason: '$quedan/$tope');
        expect(todas.map(textoSugerencia).toSet().length, todas.length, reason: '$quedan/$tope');
        for (final List<(int, int)> f in todas) {
          expect(f.fold(0, (int a, (int, int) g) => a + g.$1 * g.$2), quedan,
              reason: '$quedan/$tope');
          for (final (int, int) g in f) {
            expect(g.$2, lessThanOrEqualTo(tope), reason: '$quedan/$tope');
            expect(g.$2, greaterThanOrEqualTo(1), reason: '$quedan/$tope');
          }
        }
      }
    }
  });

  test('resumenFilas', () {
    expect(resumenFilas(87, 10, 10), '8 llenas · a la 9.ª le faltan 3 · 1 vacía');
    expect(resumenFilas(100, 10, 10), 'Las 10 llenas');
    expect(resumenFilas(0, 10, 10), 'Las 10 vacías');
    expect(resumenFilas(10, 10, 10), '1 llena · 9 vacías');
    expect(resumenFilas(5, 10, 10), 'a la 1.ª le faltan 5 · 9 vacías');
  });

  test('la cooperativa lleva medio número: 95 de 100 entre 27 personas, en mitades', () {
    // Todo va en mitades de número: 200 = 100 números, 20 = 10 por fecha, 10 = tope de 5.
    expect(cooperativa.escala, 2);
    expect(cooperativa.asignaNumeros, AsignaNumeros.organizadora);
    expect(cooperativa.numeros, 200);
    expect(cooperativa.numerosPorFecha, 20);
    expect(cooperativa.topeNumeros, 10);
    expect(cooperativa.valorNumero, 1000);
    expect(cooperativa.participaciones.length, 27);
    expect(cooperativa.totalNumeros, 190);
    expect(cooperativa.numeros - cooperativa.totalNumeros, 10);
    expect(cooperativa.participaciones.where((Participacion p) => p.numeros == 8).length, 4);
    expect(cooperativa.participaciones.where((Participacion p) => p.numeros == 1).length, 2);
    expect(cooperativa.participaciones.every((Participacion p) => p.numeros <= 10), isTrue);
    expect(cooperativa.numerosDe(Gente.yokasta), 10);
    // El dinero sale exacto: cada número paga RD$1,000 y cobra RD$10,000; medio número, la mitad.
    expect(cooperativa.cobroPorNumero, 10000);
    expect(cooperativa.cobroDeUnidades(1), 5000);
    expect(cooperativa.cuotaDeUnidades(1), 500);
    expect(cooperativa.cobroDe(Gente.yokasta), 50000);
  });

  test('los sanes que ya existían siguen igual y los de «igual» no cambian', () {
    expect(contabilidad.asignaNumeros, AsignaNumeros.organizadora);
    expect(contabilidad.totalNumeros, 100);
    expect(contabilidad.nFechas, 10);
    expect(sanAlmacen.asignaNumeros, AsignaNumeros.cadaQuien);
    expect(sanAlmacen.quedan, 37);
    expect(sanCooperativa.apartados, 5);
    expect(sanCooperativa.quedan, 13);
  });
}
