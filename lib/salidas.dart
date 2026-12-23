import 'datos.dart';
import 'idioma.dart';
import 'libro.dart';
import 'sin_terminar.dart' show miembroAJson, miembroDeJson, sinTerminar;

/// Salir de un san que ya anda, sacar a alguien y cubrir una cuota: todo sobre el libro de
/// movimientos ([movimientosDe]); aquí están las solicitudes, las cuentas de cada caso y los textos.
///
/// Las reglas (decididas por Alexis, 5 dic):
/// - Antes de cobrar: se sale solo si alguien toma el número (otra persona o quien organiza). Quien
///   lo toma le devuelve a quien sale lo que ya había pagado, por el circuito de siempre (comprobante
///   y «me llegó» de quien sale). Hasta esa confirmación, quien sale sigue en el san.
/// - Después de cobrar: no sale; queda debiendo sus cuotas.
/// - Solo quien organiza decide y saca; quien participa pide.
enum EstadoSalida { pedida, aceptada, pagoEnviado, completada, rechazada, cancelada }

/// Una solicitud de salida: de quien pide salir (o de quien organiza, que la inicia).
class SalidaDeSan {
  const SalidaDeSan({
    required this.id,
    required this.sanId,
    required this.sanNombre,
    required this.quien,
    required this.inicia,
    this.estado = EstadoSalida.pedida,
    this.tomador,
    this.monto = 0,
    this.cuotas = 0,
    this.unidades = 0,
    this.desdeEntrega = 0,
    this.cuandoSalio,
    this.comprobante = false,
  });

  final String id;
  final String sanId;
  final String sanNombre;

  /// Quien sale.
  final Miembro quien;

  /// Quien la inició: la persona que pide salir, o quien organiza («Sacar del san»).
  final Miembro inicia;
  final EstadoSalida estado;

  /// Quien toma el número (otra persona nueva o quien organiza), una vez que se decide.
  final Miembro? tomador;

  /// Lo que ya había pagado quien sale y se le devuelve, y en cuántas cuotas.
  final int monto;
  final int cuotas;

  /// Los números que lleva quien sale (en unidades del san) y desde qué entrega los paga quien
  /// los toma (la primera que quien sale no pagó).
  final int unidades;
  final int desdeEntrega;
  final DateTime? cuandoSalio;

  /// Quien toma el número ya adjuntó el comprobante de su pago.
  final bool comprobante;

  bool get abierta =>
      estado == EstadoSalida.pedida ||
      estado == EstadoSalida.aceptada ||
      estado == EstadoSalida.pagoEnviado;

  bool get completada => estado == EstadoSalida.completada;

  SalidaDeSan copia({
    EstadoSalida? estado,
    Miembro? tomador,
    int? monto,
    int? cuotas,
    int? unidades,
    int? desdeEntrega,
    DateTime? cuandoSalio,
    bool? comprobante,
  }) =>
      SalidaDeSan(
        id: id,
        sanId: sanId,
        sanNombre: sanNombre,
        quien: quien,
        inicia: inicia,
        estado: estado ?? this.estado,
        tomador: tomador ?? this.tomador,
        monto: monto ?? this.monto,
        cuotas: cuotas ?? this.cuotas,
        unidades: unidades ?? this.unidades,
        desdeEntrega: desdeEntrega ?? this.desdeEntrega,
        cuandoSalio: cuandoSalio ?? this.cuandoSalio,
        comprobante: comprobante ?? this.comprobante,
      );

  /// Lo que dice el estado a quien pidió salir.
  String textoEstado({required Moneda moneda}) {
    switch (estado) {
      case EstadoSalida.pedida:
        return tr('Pediste salir. Falta quien organiza.');
      case EstadoSalida.aceptada:
        return tr('{corto} toma tu número. Falta que te pague {dinero}.', {'corto': tomador!.corto, 'dinero': moneda.escribe(monto)});
      case EstadoSalida.pagoEnviado:
        return tr('{corto} dice que te pagó {dinero}. Confirma que te llegó.', {'corto': tomador!.corto, 'dinero': moneda.escribe(monto)});
      case EstadoSalida.completada:
        return conPunto(tr('Saliste del san. Tu número lo tomó {corto}', {'corto': tomador!.corto}));
      case EstadoSalida.rechazada:
        return tr('Quien organiza no aceptó tu salida.');
      case EstadoSalida.cancelada:
        return tr('Cancelaste tu salida.');
    }
  }

  /// La nota que queda en el cuadre de quien salió: «Salió el 12 dic · su número lo tomó Nena R.».
  String get notaDeSalida {
    final DateTime d = cuandoSalio ?? DateTime(2026, 12, 3);
    return tr('Salió el {fechaSinDia} · su número lo tomó {corto}', {'fechaSinDia': fechaSinDia(d), 'corto': tomador!.corto});
  }
}

Map<String, Object?> salidaAJson(SalidaDeSan s) => <String, Object?>{
      'id': s.id,
      'sanId': s.sanId,
      'sanNombre': s.sanNombre,
      'quien': miembroAJson(s.quien),
      'inicia': miembroAJson(s.inicia),
      'estado': s.estado.name,
      'tomador': s.tomador == null ? null : miembroAJson(s.tomador!),
      'monto': s.monto,
      'cuotas': s.cuotas,
      'unidades': s.unidades,
      'desde': s.desdeEntrega,
      'cuando': s.cuandoSalio?.toIso8601String(),
      'comprobante': s.comprobante,
    };

SalidaDeSan salidaDeJson(Map<String, Object?> j) {
  Map<String, Object?> m(Object? o) => Map<String, Object?>.from(o! as Map<Object?, Object?>);
  return SalidaDeSan(
    id: j['id']! as String,
    sanId: j['sanId']! as String,
    sanNombre: j['sanNombre']! as String,
    quien: miembroDeJson(m(j['quien'])),
    inicia: miembroDeJson(m(j['inicia'])),
    estado: EstadoSalida.values.byName(j['estado']! as String),
    tomador: j['tomador'] == null ? null : miembroDeJson(m(j['tomador'])),
    monto: j['monto']! as int,
    cuotas: j['cuotas']! as int,
    unidades: j['unidades']! as int,
    desdeEntrega: j['desde']! as int,
    cuandoSalio: j['cuando'] == null ? null : DateTime.tryParse(j['cuando']! as String),
    comprobante: j['comprobante'] == true,
  );
}

/// Números que pasan de una persona a otra a partir de una entrega, y lo que la segunda le paga
/// a la primera por lo ya pagado. Es lo mismo en una salida y en una división con el san andando.
class Traspaso {
  const Traspaso({
    required this.id,
    required this.de,
    required this.a,
    required this.unidades,
    required this.desde,
    required this.monto,
    required this.cuando,
    this.nota = '',
    this.comprobante = false,
  });

  final String id;

  /// Si quien pagó adjuntó el comprobante.
  final bool comprobante;

  /// Quien tenía los números y quien los toma.
  final Miembro de;
  final Miembro a;
  final int unidades;

  /// La primera entrega que paga [a] (antes de esa, los números eran de [de]).
  final int desde;

  /// Lo que [a] le paga a [de] por lo que [de] ya había pagado.
  final int monto;
  final DateTime cuando;
  final String nota;
}

/// Una cuota atrasada que quien organiza cubrió: a quien cobra ya le llegó, y quien debía le
/// debe esa cuota a quien organiza hasta que se la pague.
class Cubierta {
  const Cubierta({
    required this.id,
    required this.sanId,
    required this.entrega,
    required this.deudor,
    required this.cubrio,
    required this.cuando,
    this.pagada = false,
    this.enviada = false,
  });

  /// Quien debía dice que ya le pagó a quien cubrió; falta que lo confirme.
  final bool enviada;

  final String id;
  final String sanId;
  final int entrega;
  final Miembro deudor;
  final Miembro cubrio;
  final DateTime cuando;

  /// Quien debía ya le pagó a quien cubrió.
  final bool pagada;

  Cubierta copia({bool? pagada}) => Cubierta(
        id: id,
        sanId: sanId,
        entrega: entrega,
        deudor: deudor,
        cubrio: cubrio,
        cuando: cuando,
        pagada: pagada ?? this.pagada,
        enviada: enviada,
      );
}

Map<String, Object?> cubiertaAJson(Cubierta c) => <String, Object?>{
      'id': c.id,
      'sanId': c.sanId,
      'entrega': c.entrega,
      'deudor': miembroAJson(c.deudor),
      'cubrio': miembroAJson(c.cubrio),
      'cuando': c.cuando.toIso8601String(),
      'pagada': c.pagada,
    };

Cubierta cubiertaDeJson(Map<String, Object?> j) {
  Map<String, Object?> m(Object? o) => Map<String, Object?>.from(o! as Map<Object?, Object?>);
  return Cubierta(
    id: j['id']! as String,
    sanId: j['sanId']! as String,
    entrega: j['entrega']! as int,
    deudor: miembroDeJson(m(j['deudor'])),
    cubrio: miembroDeJson(m(j['cubrio'])),
    cuando: DateTime.tryParse(j['cuando']! as String) ?? DateTime(2026, 12, 3),
    pagada: (j['pagada'] as bool?) ?? false,
  );
}

/// Una cuota atrasada de una persona: a quién se la debe y de qué fecha.
class DeudaDeCuota {
  const DeudaDeCuota({
    required this.entrega,
    required this.fecha,
    required this.para,
    required this.monto,
    required this.moneda,
    this.cubiertaPor,
    this.cubierta,
  });

  final Moneda moneda;

  final int entrega;
  final DateTime fecha;
  final Miembro para;
  final int monto;

  /// Quien organiza la cubrió y ahora se le debe a esa persona.
  final Miembro? cubiertaPor;
  final Cubierta? cubierta;

  /// «Debe RD$2,000 a Junior M. · 30 dic» o «Debe RD$2,000 a Yokasta R., que cubrió su cuota del 30 dic».
  String get texto {
    final String dia = fechaSinDia(fecha);
    return cubiertaPor == null
        ? tr('Debe {dinero} a {corto} · {dia}', {'dinero': moneda.escribe(monto), 'corto': para.corto, 'dia': dia})
        : tr('Debe {dinero} a {corto}, que cubrió su cuota del {dia}', {'dinero': moneda.escribe(monto), 'corto': para.corto, 'dia': dia});
  }
}

String _cuotasTexto(int n) => n == 1 ? tr('1 cuota') : tr('{n} cuotas', {'n': n});

/// Las cuentas de quien podría salir, ya calculadas desde el libro.
class CuentaDeSalida {
  const CuentaDeSalida({
    required this.quien,
    required this.pagado,
    required this.cuotas,
    required this.yaCobro,
    required this.faltan,
    required this.deuda,
    required this.atrasadas,
    required this.deudaAtrasada,
    required this.desdeEntrega,
    required this.unidades,
    required this.moneda,
  });

  final Moneda moneda;
  final Miembro quien;

  /// Lo que ha pagado (confirmado) y en cuántas cuotas.
  final int pagado;
  final int cuotas;
  final bool yaCobro;

  /// Cuotas que le faltan y lo que son en pesos (solo si ya cobró).
  final int faltan;
  final int deuda;

  /// Cuotas vencidas sin pagar, y lo que son.
  final int atrasadas;
  final int deudaAtrasada;

  /// La primera entrega que quien sale no pagó: desde ahí paga quien toma el número.
  final int desdeEntrega;
  final int unidades;

  bool get puedeSalir => !yaCobro && atrasadas == 0;

  /// Lo que se le dice a quien pide salir, ya calculado.
  String get textoDelCaso {
    if (yaCobro) {
      return tr('Ya cobraste tu turno. Te faltan {cuotasTexto} ({dinero}). '
          'No puedes salir hasta pagarlas.', {'cuotasTexto': _cuotasTexto(faltan), 'dinero': moneda.escribe(deuda)});
    }
    if (atrasadas > 0) {
      return atrasadas == 1
          ? tr('Tienes 1 cuota atrasada ({dinero}). Págala antes de salir.', {'dinero': moneda.escribe(deudaAtrasada)})
          : tr('Tienes {atrasadas} cuotas atrasadas ({dinero}). Págalas antes de salir.', {'atrasadas': atrasadas, 'dinero': moneda.escribe(deudaAtrasada)});
    }
    if (pagado == 0) {
      return tr('Todavía no has pagado nada. Para salir, alguien tiene que tomar tu número.');
    }
    return tr('Has pagado {dinero} ({cuotasTexto}). '
        'Para salir, alguien tiene que tomar tu número y devolverte ese dinero.', {'dinero': moneda.escribe(pagado), 'cuotasTexto': _cuotasTexto(cuotas)});
  }

  /// Lo que ve quien organiza: «Rafael R. ha pagado RD$6,000 en 3 cuotas. No ha cobrado.»
  String get textoParaQuienOrganiza {
    final String nombre = quien.corto;
    if (yaCobro) {
      return tr('{nombre} ya cobró. Le faltan {cuotasTexto} ({dinero}). '
          'No se puede sacar: queda debiendo.', {'nombre': nombre, 'cuotasTexto': _cuotasTexto(faltan), 'dinero': moneda.escribe(deuda)});
    }
    return tr('{nombre} ha pagado {dinero} en {cuotasTexto}. No ha cobrado.', {'nombre': nombre, 'dinero': moneda.escribe(pagado), 'cuotasTexto': _cuotasTexto(cuotas)});
  }
}

/// Las cuentas de [m] en [san]: lo pagado, si ya cobró, lo que le falta y desde dónde paga
/// quien tome su número.
CuentaDeSalida cuentaDeSalida(San san, Miembro m) {
  final List<EntregaDelSan> entregas = entregasDe(san);
  final List<Movimiento> libro = movimientosDe(san);
  final int hasta = entregaVencida(entregas, sinTerminar.hoy);
  // Lo que de verdad pagó: sus cuotas confirmadas en el libro hasta hoy (la suya del día que ya
  // cobró se descontó de lo que cobró). Su propia cuota de una fecha que todavía no cobra no es un
  // pago, y la que cubrió quien organiza tampoco es suya (la puso quien organiza). Es lo que se le
  // devuelve al salir, ni un peso más.
  final Set<int> pagadas = <int>{};
  // Todas las cuotas que ya tiene cubiertas (también la suya del día que cobra), para lo que falta.
  final Set<int> cubiertasYa = <int>{};
  int pagado = 0;
  for (final Movimiento x in libro) {
    if (x.tipo != TipoMovimiento.cuota || x.de != m || !x.confirmado) continue;
    cubiertasYa.add(x.fecha);
    if (x.fecha > hasta) continue;
    pagadas.add(x.fecha);
    pagado += x.monto;
  }
  final Set<int> cubiertas = <int>{
    for (final Cubierta c in estado.cubiertasDe(san.id))
      if (c.deudor == m) c.entrega,
  };
  // Un pago enviado que espera confirmación no cuenta como atrasado.
  final Set<int> enviadas = <int>{
    for (final Movimiento x in libro)
      if (x.tipo == TipoMovimiento.cuota && x.de == m && x.estado == EstadoMovimiento.enviado)
        x.fecha,
  };
  bool yaCobro;
  if (san.seRifa) {
    yaCobro = estado.rifasDe(san).any((Rifa r) => r.salieron.any((Boleto b) => b.miembro == m));
  } else {
    yaCobro = false;
    for (final EntregaDelSan e in entregas) {
      if (e.indice > hasta) break;
      if (e.cobran.any(((Miembro, int) c) => c.$1 == m)) yaCobro = true;
    }
  }
  int atrasadas = 0;
  for (final EntregaDelSan e in entregas) {
    if (e.indice > hasta) break;
    if (!pagadas.contains(e.indice) &&
        !cubiertas.contains(e.indice) &&
        !enviadas.contains(e.indice)) {
      atrasadas++;
    }
  }
  int desde = 0;
  while (desde < entregas.length && pagadas.contains(desde)) {
    desde++;
  }
  final int cuota = san.cuotaDe(m);
  final int faltan = entregas.length - cubiertasYa.length - cubiertas.length;
  // Quien ya cobró no sale: no hay nada que devolverle (aunque quien llama no mire [puedeSalir]).
  return CuentaDeSalida(
    moneda: san.moneda,
    quien: m,
    pagado: yaCobro ? 0 : pagado,
    cuotas: yaCobro ? 0 : pagadas.length,
    yaCobro: yaCobro,
    faltan: faltan < 0 ? 0 : faltan,
    deuda: (faltan < 0 ? 0 : faltan) * cuota,
    atrasadas: atrasadas,
    deudaAtrasada: atrasadas * cuota,
    desdeEntrega: desde,
    unidades: san.numerosDe(m),
  );
}

/// La invitación a tomar el número de quien sale, para mandar por WhatsApp.
String invitacionDeSalida(San san, SalidaDeSan s, String enlace) {
  final int cuota = san.cuotaDeUnidades(s.unidades);
  String cobro = tr('entras a las rifas que faltan');
  for (final EntregaDelSan e in entregasDe(san)) {
    if (e.indice < s.desdeEntrega || san.seRifa) continue;
    for (final (Miembro, int) c in e.cobran) {
      if (c.$1 != s.quien && c.$1 != s.tomador) continue;
      final int neto = c.$2 - cuota - (c.$1 == san.organizadora ? 0 : san.gananciaDe(c.$2));
      cobro = tr('cobras {dinero} el {fechaSinDia}', {'dinero': san.dinero(neto), 'fechaSinDia': fechaSinDia(e.fecha)});
    }
    if (cobro.startsWith('cobras')) break;
  }
  return tr('Tomas el número de {corto} en «{nombre}»: le pagas {dinero} por lo que '
      'ya puso, sigues pagando {dinero2} por fecha y {cobro}. Entra aquí: {enlace}', {'corto': s.quien.corto, 'nombre': san.nombre, 'dinero': san.dinero(s.monto), 'dinero2': san.dinero(cuota), 'cobro': cobro, 'enlace': enlace});
}

/// Lo que vale una salida o una división si se confirma [hoy]: desde qué entrega paga quien toma
/// el número (la primera con fecha posterior a [hoy] que quien sale no pagó), y lo que ya había
/// pagado quien sale. Las fechas que vencen antes siguen siendo de quien sale.
({int desde, int monto, int cuotas}) cierreDeSalida(San san, Miembro quien, DateTime hoy) {
  final CuentaDeSalida c = cuentaDeSalida(san, quien);
  final int despues = entregaVencida(entregasDe(san), hoy) + 1;
  return (
    desde: c.desdeEntrega > despues ? c.desdeEntrega : despues,
    monto: c.pagado,
    cuotas: c.cuotas,
  );
}

/// Si [tomador] puede quedarse con el número de [quien]: quien ya lleva números en el san solo
/// los suma si cobra en la misma fecha. Nulo si puede; si no, lo que se le dice.
String? noPuedeTomarElNumero(San san, Miembro tomador, Miembro quien) {
  if (san.seRifa || san.numerosDe(tomador) <= 0) return null;
  // Única excepción a «una sola fecha»: quien organiza el san puede tomarlo (es la responsable).
  if (tomador == san.organizadora) return null;
  Set<int> cobra(Miembro m) => <int>{
        for (final EntregaDelSan e in entregasDe(san))
          if (e.cobran.any(((Miembro, int) c) => c.$1 == m)) e.indice,
      };
  final Set<int> a = cobra(tomador);
  final Set<int> b = cobra(quien);
  if (a.length == b.length && a.containsAll(b)) return null;
  return tr('Ya cobras en otra fecha de este san: busca a otra persona.');
}

/// El aviso de antes de que quien organiza tome el número de [quien] si eso la deja cobrando en dos
/// fechas; nulo si no es el caso.
String? avisoDeDosFechas(San san, Miembro tomador, Miembro quien) {
  if (san.seRifa || tomador != san.organizadora || san.numerosDe(tomador) <= 0) return null;
  DateTime? primera(Miembro m) {
    for (final EntregaDelSan e in entregasDe(san)) {
      if (e.cobran.any(((Miembro, int) c) => c.$1 == m)) return e.fecha;
    }
    return null;
  }

  final DateTime? propia = primera(tomador);
  final DateTime? deQuien = primera(quien);
  if (propia == null || deQuien == null || propia == deQuien) return null;
  String f(DateTime d) => fechaSinDia(d);
  return tr('Vas a cobrar en dos fechas: la tuya ({f}) y la de {corto} ({f2}). '
      'También te toca pagar las dos cuotas en cada fecha.', {'f': f(propia), 'corto': quien.corto, 'f2': f(deQuien)});
}
