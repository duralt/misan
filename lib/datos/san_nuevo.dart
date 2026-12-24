import '../datos.dart';
import '../idioma.dart';

/// Un san que todavía se está armando: la gente entra con un código o un enlace.
class SanNuevo {
  SanNuevo({
    required this.nombre,
    required this.cuota,
    required this.participantes,
    required this.calendario,
    required this.primerPago,
    required this.organiza,
    this.orden = OrdenSan.sorteo,
    this.entranSolos = true,
    this.gracia = 2,
    this.dentro = 1,
    this.codigo = 'K7M2-QX9P',
    this.modalidad = ModalidadSan.igual,
    this.pagoVia = PagoVia.directo,
    this.gananciaPct = 0,
    this.topeNumeros = 1,
    this.numerosPorFecha = 1,
    this.numerosOcupados = 0,
    this.asignaNumeros = AsignaNumeros.cadaQuien,
    this.apartados = 0,
    this.cuandoRifa = CuandoRifa.alReunir,
    this.diasAntesRifa = 2,
    this.medios = false,
    this.eleccion,
    this.topePersonas,
    this.sinTope = false,
    this.fechasAMedida,
    this.migrar = false,
    this.pideFecha = false,
    this.misUnidades,
    this.moneda = Moneda.dop,
  }) {
    // Validación de verdad (un assert no corre en la versión publicada).
    if (medios && cuota.isOdd) {
      throw ArgumentError('Con medio número, lo que paga cada número tiene que ser par.');
    }
    // 0.33.0: quien lleva más números de los que cobra una fecha cobra en varias fechas (con fechas a mano).
    // El máximo del sorteo lo pone el paso a paso; aquí ya no se prohíbe.
    if (medios && orden == OrdenSan.rifaCadaEntrega) {
      throw ArgumentError('En un san que se rifa no se admite medio número.');
    }
    if (gananciaPct < 0 || gananciaPct > 10) {
      throw ArgumentError('La comisión va de 1 % a 10 % de cada entrega.');
    }
    // Cada persona lleva medio número o números enteros, nunca 1½ (los topes van en mitades).
    if (!cantidadValida(topeNumeros, escala) || !cantidadValida(apartados, escala)) {
      throw ArgumentError(textoMediosOEnteros);
    }
  }

  /// Tope de personas (opcional, solo modo real).
  final int? topePersonas;

  /// «Sin tope» de números por persona (san por números con fechas a mano): `tope_por_persona` va nulo.
  final bool sinTope;

  /// 0.34.0: las fechas exactas de un san «a la medida» (traídas de Excel); nulo con un calendario parejo.
  final List<DateTime>? fechasAMedida;

  /// 0.40.0: un san que ya empezó en libreta, Excel o WhatsApp y se pasa a MiSan («Migrar un san»): acepta fechas
  /// pasadas y lleva el orden a mano.
  final bool migrar;

  /// 0.42.0: por números con sorteo: cada quien puede decir cuándo prefiere cobrar (no es seguro).
  final bool pideFecha;

  /// 0.43.0: por números, lo que lleva quien organiza al crear, en unidades; nulo = un número.
  final int? misUnidades;

  bool get aMedida => fechasAMedida != null;

  /// La moneda del san (una sola).
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);

  /// Verdadero si el san admite medio número como lo mínimo.
  final bool medios;

  /// Porcentaje de cada entrega que gana quien organiza (0 = sin ganancia; de 1 a 10).
  final int gananciaPct;

  /// Solo se puede poner o cambiar mientras no haya nadie dentro (más que quien organiza).
  bool get puedeCambiarGanancia => puedeCambiarGananciaCon(dentro);

  /// La ganancia de quien organiza sobre un cobro de [cobro] pesos (hacia abajo, en pesos enteros).
  int gananciaDe(int cobro) => cobro * gananciaPct ~/ 100;

  /// Lo que cobra cada fecha el san completo: números de la fecha × lo que cobra cada número.
  int get entregaDeFecha => numerosPorFecha * cobroPorNumero ~/ escala;

  /// «De cada entrega de RD$20,000 se descuentan RD$1,000. En todo el san ganas RD$9,000.»
  String get lineaCuentaGanancia =>
      tr('De cada entrega de {dinero} se descuentan {dinero2}. '
      'En todo el san, tu comisión es {dinero3}.', {'dinero': dinero(entregaDeFecha), 'dinero2': dinero(gananciaDe(entregaDeFecha)), 'dinero3': dinero(gananciaDe(entregaDeFecha) * (participantes - 1))});

  /// «Quien organiza gana 5 % de cada entrega: RD$1,000 de la tuya.» Nulo sin ganancia.
  String? lineaGananciaDe(int n) => gananciaPct == 0
      ? null
      : tr('Quien organiza cobra una comisión de {comisionPct} % de cada entrega: {dinero} de la tuya.', {'comisionPct': gananciaPct, 'dinero': dinero(gananciaDe(cobroDeU(n)))});

  /// Si quien organiza abrió el san para que cada quien elija su fecha por el enlace.
  final EleccionAbierta? eleccion;

  /// Solo «por números»: quién decide cuántos números lleva cada quien.
  final AsignaNumeros asignaNumeros;

  /// Solo si [asignaNumeros] es `organizadora`: los números que la organizadora le apartó a quien recibe la invitación.
  final int apartados;

  /// Solo si [orden] es `rifaCadaEntrega`.
  final CuandoRifa cuandoRifa;
  final int diasAntesRifa;

  final String nombre;
  final int cuota;
  final int participantes;
  final Calendario calendario;
  final DateTime primerPago;
  final Miembro organiza;
  final OrdenSan orden;

  /// Verdadero: entran con el enlace sin que nadie los apruebe.
  final bool entranSolos;
  final int gracia;

  /// Cuántos ya están dentro (contando a quien organiza).
  final int dentro;
  final String codigo;

  /// En «por números», [cuota] es el valor del número y [participantes] es la cantidad de fechas.
  final ModalidadSan modalidad;
  final PagoVia pagoVia;
  final int topeNumeros;
  final int numerosPorFecha;

  /// Números ya tomados (solo «por números»).
  final int numerosOcupados;

  bool get porNumeros => modalidad == ModalidadSan.porNumeros;

  /// Cupo total de números: fechas × números que cobran en cada fecha.
  int get cupo => participantes * numerosPorFecha;

  int get quedan => cupo - numerosOcupados;

  /// 1, o 2 si el san admite medio número: entonces [topeNumeros], [numerosPorFecha],
  /// [numerosOcupados], [apartados], [cupo] y [quedan] van en mitades de número.
  int get escala => medios ? 2 : 1;

  /// Lo que pagan [u] unidades por fecha y lo que cobran (exacto: la cuota es par con medios).
  int cuotaDeU(int u) {
    return u * cuota ~/ escala;
  }

  int cobroDeU(int u) {
    return u * cobroPorNumero ~/ escala;
  }

  /// Lo que cobra cada número: valor × fechas (en «igual», es la entrega).
  int get cobroPorNumero => cuota * participantes;

  /// Lo que le llega a quien lleva [n] unidades el día que cobra: lo que cobra menos su cuota.
  int netoDeU(int n) => cobroDeU(n) - cuotaDeU(n) - gananciaDe(cobroDeU(n));

  /// «Ese día no pagas tu cuota: te llegan RD$18,000.»
  String lineaNeto(int n) => gananciaPct == 0
      ? tr('Ese día no pagas tu cuota: te llegan {dinero}.', {'dinero': dinero(netoDeU(n))})
      : tr('Ese día no pagas tu cuota y se descuenta la comisión: te llegan {dinero}.', {'dinero': dinero(netoDeU(n))});

  /// «Pagas RD$4,000 cada 27 · cobras RD$40,000 en tu fecha».
  String lineaNumeros(int n) =>
      tr('Pagas {dinero} {cadaCorto} · cobras {dinero2} en tu fecha', {'dinero': dinero(cuotaDeU(n)), 'cadaCorto': _cadaCorto, 'dinero2': dinero(cobroDeU(n))});

  String get _cadaCorto {
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        return tr('cada {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.semanal:
        return tr('cada {nombreDiaSemana}', {'nombreDiaSemana': nombreDiaSemana(calendario.dias.first)});
      case Frecuencia.mensual:
        return tr('cada {dias}', {'dias': calendario.dias.first});
    }
  }

  /// «Al entrar te comprometes a pagar RD$4,000 cada 27 durante 10 meses.»
  String compromisoCon(int n) =>
      tr('Al entrar te comprometes a pagar {dinero} {cadaCorto} durante {duracion}.', {'dinero': dinero(cuotaDeU(n)), 'cadaCorto': _cadaCorto, 'duracion': duracion});

  int get entrega => cuota * participantes;

  List<DateTime> get fechas => fechasAMedida ?? fechasDePago(calendario, primerPago, participantes);

  String get enlace => 'misan.do/u/${codigo.replaceAll('-', '')}';

  String get duracion => duracionDe(calendario.frecuencia, participantes);

  /// «mié 27 feb 2027»: cuando termina el san.
  String get terminaTexto {
    final DateTime f = fechas.last;
    return '${fechaCorta(f)} ${f.year}';
  }

  /// «mar 12 ene 2027».
  String get primerPagoTexto => '${fechaCorta(primerPago)} ${primerPago.year}';

  String get ordenTexto {
    switch (orden) {
      case OrdenSan.sorteo:
        return tr('Se sortea cuando estén todos');
      case OrdenSan.papelitos:
        return tr('Se saca con papelitos, en persona');
      case OrdenSan.acuerdo:
        return tr('Lo acuerdan entre todos');
      case OrdenSan.rifaCadaEntrega:
        return tr('Se rifa en cada entrega');
    }
  }

  /// «Quincenal, los 12 y 27».
  String get frecuenciaLinea {
    if (aMedida) return textoEnFechasAMedida(fechasAMedida!.length);
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        return tr('Quincenal, los {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.semanal:
        return tr('Semanal, {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.mensual:
        return tr('Mensual, {descripcion}', {'descripcion': calendario.descripcion});
    }
  }

  /// «En diciembre hay 2 pagos extra: 5 (Regalía) y 18 (Bono)», una línea por mes.
  List<String> get lineasExtras {
    final List<String> lineas = <String>[];
    final List<int> meses = calendario.extras.map((PagoExtra e) => e.mes).toSet().toList()..sort();
    for (final int m in meses) {
      final List<PagoExtra> deMes = calendario.extras.where((PagoExtra e) => e.mes == m).toList()
        ..sort((PagoExtra a, PagoExtra b) => a.dia.compareTo(b.dia));
      final List<String> items = <String>[
        for (final PagoExtra e in deMes) e.nombre.isEmpty ? '${e.dia}' : '${e.dia} (${e.nombre})',
      ];
      final String lista = items.length == 1
          ? items.first
          : tr('{items} y {items2}', {'items': items.sublist(0, items.length - 1).join(', '), 'items2': items.last});
      lineas.add(
          tr('En {mesLargo} hay {deMes} {v1}: {lista}', {'mesLargo': mesLargo(m), 'deMes': deMes.length, 'v1': deMes.length == 1 ? tr('pago extra') : tr('pagos extra'), 'lista': lista}));
    }
    return lineas;
  }

  /// «5 dic» de la primera fecha y «27 feb» de la última.
  String _sinDia(DateTime d) => fechaSinDia(d);

  /// «Al entrar te comprometes a pagar RD$1,500 cada 12 y 27 durante 4 meses.»
  /// Con pagos extra cuenta todas las cuotas: «... 8 cuotas de RD$1,500 entre el 5 dic y el 27 feb.»
  String get compromiso {
    if (calendario.extras.isNotEmpty) {
      final List<DateTime> f = fechas;
      return tr('Al entrar te comprometes a pagar {participantes} cuotas de {dinero} '
          'entre el {sinDia} y el {sinDia2}.', {'participantes': participantes, 'dinero': dinero(cuota), 'sinDia': _sinDia(f.first), 'sinDia2': _sinDia(f.last)});
    }
    final String cada;
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        cada = tr('cada {descripcion}', {'descripcion': calendario.descripcion});
        break;
      case Frecuencia.semanal:
        cada = tr('cada {nombreDiaSemana}', {'nombreDiaSemana': nombreDiaSemana(calendario.dias.first)});
        break;
      case Frecuencia.mensual:
        cada = tr('el día {dias} de cada mes', {'dias': calendario.dias.first});
        break;
    }
    return tr('Al entrar te comprometes a pagar {dinero} {cada} durante {duracion}.', {'dinero': dinero(cuota), 'cada': cada, 'duracion': duracion});
  }

  /// «RD$1,500 quincenal (12 y 27)».
  String get cuotaTexto =>
      aMedida ? '${dinero(cuota)} · ${textoFechasAMedida(fechasAMedida!.length)}' : '${dinero(cuota)} ${calendario.frecuenciaTexto}';
}

// idiomas: fuera
/// San de muestra al que te invitan (organiza Ana Lucía F.; 5 ya dentro).
final SanNuevo sanPrimas = SanNuevo(
  nombre: 'San de las primas',
  cuota: 1500,
  participantes: 8,
  calendario: const Calendario(Frecuencia.quincenal, <int>[12, 27]),
  primerPago: DateTime(2027, 1, 12),
  organiza: Gente.ana,
  dentro: 5,
);

/// El mismo san, pero quien organiza aprueba a cada persona.
final SanNuevo sanPrimasConAprobacion = SanNuevo(
  nombre: 'San de las primas',
  cuota: 1500,
  participantes: 8,
  calendario: const Calendario(Frecuencia.quincenal, <int>[12, 27]),
  primerPago: DateTime(2027, 1, 12),
  organiza: Gente.ana,
  entranSolos: false,
  dentro: 5,
);

/// El san de muestra de «Invita a tu gente»: lo organizas tú (Yokasta) y ya hay 2 dentro.
final SanNuevo sanEquipo = SanNuevo(
  nombre: 'San del equipo',
  cuota: 2000,
  participantes: 8,
  calendario: const Calendario(Frecuencia.quincenal, <int>[15, 30]),
  primerPago: DateTime(2027, 1, 15),
  organiza: Gente.yokasta,
  dentro: 2,
);

/// San «por números» al que te invita Altagracia R. (quedan 37 de 100 números).
final SanNuevo sanAlmacen = SanNuevo(
  nombre: 'San del almacén',
  cuota: 1000,
  participantes: 10,
  calendario: const Calendario(Frecuencia.mensual, <int>[27]),
  primerPago: DateTime(2026, 12, 27),
  organiza: Gente.altagracia,
  dentro: 14,
  codigo: 'R9T4-ALMC',
  modalidad: ModalidadSan.porNumeros,
  gananciaPct: 5,
  topeNumeros: 6,
  numerosPorFecha: 10,
  numerosOcupados: 63,
  // Quien organiza abrió tres fechas para que cada quien elija (la 2.ª, la 4.ª y la 7.ª).
  eleccion: EleccionAbierta(
    hasta: DateTime(2026, 12, 11),
    caben: <int, int>{1: 3, 3: 5, 6: 1},
    // Un pedido que Altagracia R. todavía no acepta: aparta su lugar.
    porAceptar: <PedidoEleccion>[PedidoEleccion('almacen-1', Gente.dario, 2, 3)],
  ),
);

/// El san de un enlace de invitación con elección abierta, por su código (con o sin guion).
SanNuevo? sanDeInvitacion(String codigo) {
  final String c = codigo.replaceAll('-', '').toUpperCase();
  if (c == sanAlmacen.codigo.replaceAll('-', '')) return sanAlmacen;
  if (c == sanCooperativa.codigo.replaceAll('-', '')) return sanCooperativa;
  return null;
}

/// La invitación al «San de la cooperativa»: Yokasta R. le apartó 5 números a quien la recibe.
final SanNuevo sanCooperativa = SanNuevo(
  nombre: 'San de la cooperativa',
  cuota: 1000,
  participantes: 10,
  calendario: const Calendario(Frecuencia.mensual, <int>[27]),
  primerPago: DateTime(2026, 12, 27),
  organiza: Gente.yokasta,
  dentro: 18,
  codigo: 'COOP-2026',
  modalidad: ModalidadSan.porNumeros,
  topeNumeros: 5,
  numerosPorFecha: 10,
  numerosOcupados: 87,
  asignaNumeros: AsignaNumeros.organizadora,
  apartados: 5,
);

// idiomas: dentro
