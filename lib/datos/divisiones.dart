import '../datos.dart';
import '../idioma.dart';
import '../sin_terminar.dart' show miembroAJson, miembroDeJson;

// ---------- 0.15.7: «Dividir mi número» ----------

/// Dónde está una división: lo que se ve en el estado de la solicitud.
enum EstadoDivision { espera, aceptoOtra, esperaPago, aceptada, orgNoAcepto, otraNoAcepto, cancelada, noAplicada }

/// El pago de la persona nueva a quien divide, cuando el san ya andaba: lo ya pagado se reparte.
enum EstadoPagoDivision { ninguno, esperando, enviado, confirmado }

/// Lo que hace falta saber de un san «por números» o «que se rifa» para dividir un número:
/// todo en mitades de número (la división siempre es en mitades, aunque el san no admita
/// medio número para entrar).
class ContextoDivision {
  const ContextoDivision({
    required this.clave,
    this.sanId,
    required this.sanNombre,
    required this.mitades,
    required this.cuotaNumero,
    required this.cobroNumero,
    this.fecha,
    required this.empezo,
    required this.organiza,
    required this.enlace,
    Miembro? de,
    this.gananciaPct = 0,
    this.medios = true,
    this.moneda = Moneda.dop,
  }) : _de = de;

  /// La moneda del san.
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);

  /// Si el san admite medio número. Si no, de un número no se divide y de dos o más solo
  /// pasan números enteros.
  final bool medios;

  /// Porcentaje de cada entrega que gana quien organiza (a quien organiza no se le descuenta).
  final int gananciaPct;

  /// El código del san o su id: con esto se reconoce la división.
  final String clave;

  /// El id del san si ya es un san de la persona (nulo si es una invitación).
  final String? sanId;
  final String sanNombre;

  /// Lo que lleva quien divide, en mitades de número (un número son 2).
  final int mitades;

  /// Lo que paga cada número por fecha y lo que cobra cada número.
  final int cuotaNumero;
  final int cobroNumero;

  /// «dom 27 dic 2026», o nulo si se rifa o no tiene fecha.
  final String? fecha;
  final bool empezo;
  final Miembro organiza;
  final String enlace;
  final Miembro? _de;

  /// Quien divide: la persona de la sesión si no se dijo otra.
  Miembro get de => _de ?? yo;

  /// Un número se divide en ½ y ½; dos o más, en números enteros (nadie queda con 1½); de ½ no
  /// se divide. Y la mitad de la cuota tiene que ser en pesos enteros.
  bool get puedeDividir =>
      mitades >= 2 && mitades.isEven && cuotaNumero.isEven && (medios || mitades >= 4);

  /// Si [pasa] mitades es una parte posible: nadie queda con 0, con menos de ½ ni con 1½, y sin
  /// medio número en el san solo pasan (y quedan) números enteros.
  bool parteValida(int pasa) {
    final int queda = mitades - pasa;
    bool buena(int m) => m >= (medios ? 1 : 2) && cantidadValida(m, 2) && (medios || m.isEven);
    return buena(pasa) && buena(queda);
  }

  /// «Dividir mi número», o «Dividir mis números» si lleva más de uno.
  String get etiqueta => mitades > 2 ? tr('Dividir mis números') : tr('Dividir mi número');
}

/// Una solicitud de división: quién la hace, con quién, cuánto y en qué paso va.
class DivisionDeNumero {
  const DivisionDeNumero({
    required this.id,
    required this.contexto,
    required this.nombre,
    required this.celular,
    required this.mitadesPasa,
    this.otraAcepto = false,
    this.orgAcepto = false,
    this.orgRechazo = false,
    this.otraRechazo = false,
    this.cancelada = false,
    this.sinAplicar = false,
    this.paraTi = false,
    this.pagoMonto = 0,
    this.pagoCuotas = 0,
    this.pagoComprobante = false,
    this.desdeEntrega = 0,
    this.pagoEstado = EstadoPagoDivision.ninguno,
    this.cuandoConfirmo,
  });

  final String id;
  final ContextoDivision contexto;

  /// Con el san ya andando: lo que la persona nueva le paga a quien divide (su parte de lo ya
  /// pagado), en cuántas cuotas, desde qué entrega paga cada quien lo suyo y cómo va el pago.
  final int pagoMonto;
  final int pagoCuotas;

  /// La persona nueva ya adjuntó el comprobante de su pago.
  final bool pagoComprobante;
  final int desdeEntrega;
  final EstadoPagoDivision pagoEstado;
  final DateTime? cuandoConfirmo;

  /// La persona invitada eres tú (la invitó otra a llevar parte de su número): es la que
  /// ve «Rafael R. te invita…» en Avisos.
  final bool paraTi;

  /// A quien se le pasa parte del número, y su celular.
  final String nombre;
  final String celular;
  final int mitadesPasa;
  final bool otraAcepto;
  final bool orgAcepto;
  final bool orgRechazo;
  final bool otraRechazo;
  final bool cancelada;

  /// Las dos partes aceptaron, pero quien divide ya no lleva esos números: no se pudo aplicar.
  final bool sinAplicar;

  DivisionDeNumero copia({
    bool? otraAcepto,
    bool? orgAcepto,
    bool? orgRechazo,
    bool? otraRechazo,
    bool? cancelada,
    bool? sinAplicar,
    int? pagoMonto,
    int? pagoCuotas,
    bool? pagoComprobante,
    int? desdeEntrega,
    EstadoPagoDivision? pagoEstado,
    DateTime? cuandoConfirmo,
  }) =>
      DivisionDeNumero(
        id: id,
        contexto: contexto,
        nombre: nombre,
        celular: celular,
        mitadesPasa: mitadesPasa,
        otraAcepto: otraAcepto ?? this.otraAcepto,
        orgAcepto: orgAcepto ?? this.orgAcepto,
        orgRechazo: orgRechazo ?? this.orgRechazo,
        otraRechazo: otraRechazo ?? this.otraRechazo,
        cancelada: cancelada ?? this.cancelada,
        sinAplicar: sinAplicar ?? this.sinAplicar,
        paraTi: paraTi,
        pagoMonto: pagoMonto ?? this.pagoMonto,
        pagoCuotas: pagoCuotas ?? this.pagoCuotas,
        pagoComprobante: pagoComprobante ?? this.pagoComprobante,
        desdeEntrega: desdeEntrega ?? this.desdeEntrega,
        pagoEstado: pagoEstado ?? this.pagoEstado,
        cuandoConfirmo: cuandoConfirmo ?? this.cuandoConfirmo,
      );

  EstadoDivision get fase {
    if (cancelada) return EstadoDivision.cancelada;
    if (sinAplicar) return EstadoDivision.noAplicada;
    if (orgRechazo) return EstadoDivision.orgNoAcepto;
    if (otraRechazo) return EstadoDivision.otraNoAcepto;
    if (otraAcepto && orgAcepto) {
      return contexto.empezo && pagoEstado != EstadoPagoDivision.confirmado
          ? EstadoDivision.esperaPago
          : EstadoDivision.aceptada;
    }
    return otraAcepto ? EstadoDivision.aceptoOtra : EstadoDivision.espera;
  }

  /// Todavía se puede aceptar, cancelar o rechazar.
  bool get abierta =>
      fase == EstadoDivision.espera ||
      fase == EstadoDivision.aceptoOtra ||
      fase == EstadoDivision.esperaPago;

  int get mitadesTuyas => contexto.mitades - mitadesPasa;

  int cuotaDe(int mitades) => mitades * contexto.cuotaNumero ~/ 2;
  int cobroDe(int mitades) => mitades * contexto.cobroNumero ~/ 2;

  /// Lo que le llega a quien lleva [mitades] el día que cobra: lo que cobra menos su cuota
  /// (igual que [DesgloseCobro.neto] cuando no hay ganancia).
  int netoDe(int mitades) =>
      cobroDe(mitades) -
      cuotaDe(mitades) -
      (contexto.de == contexto.organiza ? 0 : cobroDe(mitades) * contexto.gananciaPct ~/ 100);

  /// «Tú: medio número · pagas RD$1,000 por fecha · te llegan RD$9,000».
  String get lineaTuya =>
      tr('Tú: {cantidadTexto} · pagas {dinero} por fecha · '
      'te llegan {dinero2}', {'cantidadTexto': cantidadTexto(mitadesTuyas, 2), 'dinero': contexto.dinero(cuotaDe(mitadesTuyas)), 'dinero2': contexto.dinero(netoDe(mitadesTuyas))});

  /// Lo mismo, con el nombre de quien divide (lo que ve quien organiza): «Franklin T.: 1 número
  /// · paga RD$1,000 por fecha · le llegan RD$9,000».
  String get lineaDeQuienDivide =>
      tr('{corto}: {cantidadTexto} · paga {dinero} por fecha · '
      'le llegan {dinero2}', {'corto': contexto.de.corto, 'cantidadTexto': cantidadTexto(mitadesTuyas, 2), 'dinero': contexto.dinero(cuotaDe(mitadesTuyas)), 'dinero2': contexto.dinero(netoDe(mitadesTuyas))});

  /// «Nena R.: medio número · paga RD$1,000 por fecha · le llegan RD$9,000».
  String get lineaDeLaOtra =>
      tr('{nombre}: {cantidadTexto} · paga {dinero} por fecha · '
      'le llegan {dinero2}', {'nombre': nombre, 'cantidadTexto': cantidadTexto(mitadesPasa, 2), 'dinero': contexto.dinero(cuotaDe(mitadesPasa)), 'dinero2': contexto.dinero(netoDe(mitadesPasa))});

  /// «la mitad de su número», «medio número», «2 números».
  String get queLleva {
    if (mitadesPasa == 1 && contexto.mitades == 2) return tr('la mitad de su número');
    return cantidadTexto(mitadesPasa, 2);
  }

  /// Lo que ve en lo alto quien recibe la invitación: «Yokasta R. te invita a llevar la mitad de
  /// su número en «San familiar».».
  String get lineaInvitacion =>
      tr('{corto} te invita a llevar {queLleva} en «{sanNombre}».', {'corto': contexto.de.corto, 'queLleva': queLleva, 'sanNombre': contexto.sanNombre});

  /// Lo que ve quien organiza con el san ya andando: «Nena R. le paga a Rafael R. RD$3,000: la
  /// mitad de las 3 cuotas que Rafael R. ya pagó.»
  String get textoDelPago {
    final String parte = mitadesPasa * 2 == contexto.mitades
        ? tr('la mitad')
        : tr('{cantidadTexto} de {cantidadTexto2}', {'cantidadTexto': cantidadTexto(mitadesPasa, 2), 'cantidadTexto2': cantidadTexto(contexto.mitades, 2)});
    final String cuotas = pagoCuotas == 1 ? tr('la cuota') : tr('las {pagoCuotas} cuotas', {'pagoCuotas': pagoCuotas});
    return tr('{nombre} le paga a {corto} {dinero}: {parte} de {cuotas} que '
        '{corto} ya pagó.', {'nombre': nombre, 'corto': contexto.de.corto, 'dinero': contexto.dinero(pagoMonto), 'parte': parte, 'cuotas': cuotas});
  }

  /// Para quien lee desde fuera: «Franklin T. con Nena R.».
  String get quienes => tr('{corto} con {nombre}', {'corto': contexto.de.corto, 'nombre': nombre});

  /// Lo que ven los tres cuando la división no se pudo aplicar.
  String get textoNoAplicada =>
      tr('No se pudo aplicar la división: {corto} ya no lleva esos números.', {'corto': contexto.de.corto});

  /// Lo que dice el estado a quien pidió la división.
  String get textoEstado {
    switch (fase) {
      case EstadoDivision.espera:
        return tr('Esperando a {nombre}', {'nombre': nombre});
      case EstadoDivision.aceptoOtra:
        return tr('{nombre} aceptó. Falta quien organiza.', {'nombre': nombre});
      case EstadoDivision.esperaPago:
        return pagoEstado == EstadoPagoDivision.enviado
            ? tr('{nombre} dice que te pagó {dinero}. Confirma que te llegó.', {'nombre': nombre, 'dinero': contexto.dinero(pagoMonto)})
            : tr('{nombre} te paga {dinero} por lo que ya pagaste. Falta que te llegue.', {'nombre': nombre, 'dinero': contexto.dinero(pagoMonto)});
      case EstadoDivision.aceptada:
        return tr('Listo: {nombre} y tú llevan su parte en la misma fecha.', {'nombre': nombre});
      case EstadoDivision.orgNoAcepto:
        return tr('Quien organiza no aceptó la división. Tu número sigue completo.');
      case EstadoDivision.otraNoAcepto:
        return tr('{nombre} no aceptó. Tu número sigue completo.', {'nombre': nombre});
      case EstadoDivision.cancelada:
        return tr('Cancelaste la división. Tu número sigue completo.');
      case EstadoDivision.noAplicada:
        return textoNoAplicada;
    }
  }
}

Map<String, Object?> _contextoAJson(ContextoDivision c) => <String, Object?>{
      'clave': c.clave,
      'sanId': c.sanId,
      'sanNombre': c.sanNombre,
      'mitades': c.mitades,
      'cuota': c.cuotaNumero,
      'cobro': c.cobroNumero,
      'fecha': c.fecha,
      'empezo': c.empezo,
      'organiza': miembroAJson(c.organiza),
      'enlace': c.enlace,
      'de': miembroAJson(c.de),
      'ganancia': c.gananciaPct,
      'medios': c.medios,
      'moneda': c.moneda.codigo,
    };

ContextoDivision _contextoDeJson(Map<String, Object?> j) {
  Map<String, Object?> m(Object? o) => Map<String, Object?>.from(o! as Map<Object?, Object?>);
  return ContextoDivision(
    clave: j['clave']! as String,
    sanId: j['sanId'] as String?,
    sanNombre: j['sanNombre']! as String,
    mitades: j['mitades']! as int,
    cuotaNumero: j['cuota']! as int,
    cobroNumero: j['cobro']! as int,
    fecha: j['fecha'] as String?,
    empezo: j['empezo'] == true,
    organiza: miembroDeJson(m(j['organiza'])),
    enlace: j['enlace']! as String,
    de: miembroDeJson(m(j['de'])),
    gananciaPct: (j['ganancia'] as int?) ?? 0,
    medios: j['medios'] != false,
    moneda: Moneda.deCodigo(j['moneda'] as String?),
  );
}

/// Una división para guardarla. Su pago no va aquí: vive en el libro.
Map<String, Object?> divisionAJson(DivisionDeNumero d) => <String, Object?>{
      'id': d.id,
      'contexto': _contextoAJson(d.contexto),
      'nombre': d.nombre,
      'celular': d.celular,
      'pasa': d.mitadesPasa,
      'otraAcepto': d.otraAcepto,
      'orgAcepto': d.orgAcepto,
      'orgRechazo': d.orgRechazo,
      'otraRechazo': d.otraRechazo,
      'cancelada': d.cancelada,
      'sinAplicar': d.sinAplicar,
      'paraTi': d.paraTi,
      'monto': d.pagoMonto,
      'cuotas': d.pagoCuotas,
      'adjunto': d.pagoComprobante,
      'desde': d.desdeEntrega,
      'pago': d.pagoEstado.name,
    };

DivisionDeNumero divisionDeJson(Map<String, Object?> j) => DivisionDeNumero(
      id: j['id']! as String,
      contexto: _contextoDeJson(Map<String, Object?>.from(j['contexto']! as Map<Object?, Object?>)),
      nombre: j['nombre']! as String,
      celular: j['celular']! as String,
      mitadesPasa: j['pasa']! as int,
      otraAcepto: j['otraAcepto'] == true,
      orgAcepto: j['orgAcepto'] == true,
      orgRechazo: j['orgRechazo'] == true,
      otraRechazo: j['otraRechazo'] == true,
      cancelada: j['cancelada'] == true,
      sinAplicar: j['sinAplicar'] == true,
      paraTi: j['paraTi'] == true,
      pagoMonto: (j['monto'] as int?) ?? 0,
      pagoCuotas: (j['cuotas'] as int?) ?? 0,
      pagoComprobante: j['adjunto'] == true,
      desdeEntrega: (j['desde'] as int?) ?? 0,
      pagoEstado: EstadoPagoDivision.values
              .where((EstadoPagoDivision e) => e.name == j['pago'])
              .firstOrNull ??
          EstadoPagoDivision.ninguno,
    );

/// El contexto de dividir lo de [san] (por números o que se rifa) para [de], o nulo si no es
/// de esos sanes o [de] no lleva números. En un san «igual» no hay división.
ContextoDivision? contextoDeSan(San san, {Miembro? de}) {
  de ??= yo;
  // En el san que se rifa no se divide ni se lleva medio número.
  if (!san.porNumeros) return null;
  // En un san que organizas no divides tu número: ahí repartes en Armar.
  if (de == yo && puedeOrganizar(san)) return null;
  // [san] ya trae las divisiones aceptadas (véase [sanConDivisiones]): no se restan otra vez.
  final int mitades = san.numerosDe(de) * 2 ~/ san.escala;
  if (mitades <= 0) return null;
  // 0.33.0 (PASO 1): quien cobra en más de una fecha todavía no divide (el servidor lo rechaza con
  // «Todavía no se puede dividir si llevas más de un turno.»): no se ofrece la entrada.
  if (<int>[
        for (int i = 0; i < san.cobros.length; i++)
          if (san.cobros[i].any((Cobro c) => c.miembro == de)) i,
      ].length > 1) {
    return null;
  }
  String? fecha;
  if (san.porNumeros) {
    final List<DateTime> fechas = san.fechasCobro;
    final List<List<Cobro>> cobros = san.cobros;
    for (int i = 0; i < cobros.length && i < fechas.length; i++) {
      if (cobros[i].any((Cobro c) => c.miembro == de)) {
        fecha = '${fechaCorta(fechas[i])} ${fechas[i].year}';
        break;
      }
    }
  }
  return ContextoDivision(
    clave: san.id,
    sanId: san.id,
    sanNombre: san.nombre,
    mitades: mitades,
    cuotaNumero: san.valorNumero,
    cobroNumero: san.cobroPorNumero,
    fecha: fecha,
    empezo: san.proximo > 0,
    organiza: san.organizadora,
    enlace: 'misan.do/u/${(san.clave ?? san.id).replaceAll('-', '')}',
    de: de,
    gananciaPct: san.gananciaPct,
    medios: san.escala == 2,
    moneda: san.moneda,
  );
}

/// El contexto de dividir lo que pidió [de] (tú, si no se dice) al recibir la invitación a
/// [san], todavía en formación. Nulo si el san no es por números. Lleva el `sanId` para que
/// quien organiza lo vea y lo pueda aceptar.
ContextoDivision? contextoDeInvitacion(SanNuevo san, PedidoPropio pedido,
    {Miembro? de}) {
  de ??= yo;
  if (!san.porNumeros) return null;
  final int? f = pedido.puesto?.fecha ?? pedido.fecha;
  final List<DateTime> fechas = san.fechas;
  return ContextoDivision(
    clave: san.codigo,
    sanId: san.codigo,
    de: de,
    medios: san.medios,
    moneda: san.moneda,
    sanNombre: san.nombre,
    mitades: pedido.unidades * 2 ~/ san.escala - estado.mitadesCedidas(san.codigo),
    cuotaNumero: san.cuota,
    cobroNumero: san.cobroPorNumero,
    fecha: f == null || f < 0 || f >= fechas.length
        ? null
        : '${fechaCorta(fechas[f])} ${fechas[f].year}',
    empezo: false,
    organiza: san.organiza,
    enlace: san.enlace,
    gananciaPct: san.gananciaPct,
  );
}
