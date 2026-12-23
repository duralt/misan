import 'dart:typed_data';

import 'datos.dart';
import 'idioma.dart';
import 'salidas.dart';
import 'servidor/modo.dart' show modoReal;
import 'sin_terminar.dart' show sinTerminar;
import 'xlsx/escribir_xlsx.dart';

/// El LIBRO DE MOVIMIENTOS: la única fuente del dinero de un san.
///
/// MiSan no mueve dinero: calcula, anota y pide comprobante. Cada vez que alguien paga, cobra o
/// cubre una cuota queda un [Movimiento]. Todas las cuentas (el cuadre, el .xlsx, y después las
/// salidas y las divisiones) salen de [movimientosDe]; ninguna pantalla suma por su cuenta.
///
/// ## Cómo se llena
/// El libro es lo único que se guarda del dinero: `EstadoApp` escribe cada pago como un
/// [RegistroPago] (san, entrega, quien paga y quien recibe, por identificador), en el almacén. Lo
/// que no está escrito sale de la historia de muestra ([semillaDelLibro]): lo vencido antes de
/// empezar la maqueta ya estaba pagado (salvo los atrasos de la demostración) y la entrega en curso
/// trae lo que la demostración ya tenía enviado o confirmado. Cuotas, Confirmar pagos, Inicio,
/// Pagos y el estado de cuenta son vistas de este libro. Con la base real, los registros vendrán
/// de la tabla de pagos y nada más cambia.
///
/// ## La fórmula del saldo
/// Para cada persona, a una fecha dada (las entregas con fecha hasta «hoy»):
///
/// ```
/// pagado   = Σ de los movimientos confirmados que ella puso      (cuotas, ganancia que pasa…)
/// cobrado  = Σ de los movimientos confirmados que ella recibió
/// debido   = lo que le toca a esa fecha según el calendario:
///            pagadoDebido  = Σ de sus cuotas de esas entregas + la ganancia que paga
///            cobradoDebido = Σ de lo que cobra en esas entregas + la ganancia que recibe
/// saldo    = (cobrado − pagado) − (cobradoDebido − pagadoDebido)
/// ```
///
/// saldo > 0: tiene de más → «Debe». saldo < 0: le falta recibir → «Se le debe». saldo = 0: «Al día».
/// Cada movimiento confirmado suma lo mismo a «pagado» de quien lo puso y a «cobrado» de quien lo
/// recibió, y el calendario reparte lo debido entre las mismas dos puntas: por eso la suma de los
/// saldos de un san da siempre cero.
///
/// La cuota de quien cobra en una entrega se descuenta de lo que cobra: queda anotada como un
/// movimiento consigo misma (de = para) que suma igual a «pagado» y a «cobrado» de esa persona.
enum TipoMovimiento { cuota, cobro, ganancia, pagoEntrePersonas, cuotaCubierta }

/// Cómo está un pago: enviado (falta confirmar), confirmado, «No me llegó», o enviado con un
/// comprobante que quien recibe no aceptó (le pidió otro).
enum EstadoMovimiento { enviado, confirmado, noLlego, pideOtro }

/// Un renglón del LIBRO, lo único que se guarda del dinero: cómo está el pago de [de] a [para]
/// (sus identificadores) en la entrega [entrega] de un san. Una cuota que quien organiza cubrió
/// lleva [cubrio] (y [devuelta] cuando quien debía ya le pagó). Un pago de salida o de división
/// lleva el id de su trámite en [tramite].
///
/// Lo que no está escrito sale de la historia de muestra ([semillaDelLibro]): son los datos con
/// que empieza la maqueta, como los que traería la base. Escribir siempre es escribir aquí.
class RegistroPago {
  const RegistroPago({
    required this.sanId,
    required this.entrega,
    required this.de,
    required this.para,
    required this.estado,
    required this.cuando,
    this.comprobante = false,
    this.hora = '',
    this.referencia = '',
    this.repetido = false,
    this.nota = '',
    this.cubrio = '',
    this.devuelta = false,
    this.devueltaCuando,
    this.devueltaEnviada = false,
    this.tramite = '',
    this.monto = 0,
    this.semilla = false,
    this.anotadoPor = '',
  });

  /// [para] cuando vale para cualquiera a quien [de] le pague en esa entrega.
  static const String todos = '*';

  final String sanId;
  final int entrega;
  final String de;
  final String para;
  final EstadoMovimiento estado;

  /// El día en que se envió, se confirmó o se marcó.
  final DateTime cuando;
  final bool comprobante;

  /// Cuándo lo mandó, como se le muestra a quien recibe («3 dic, 9:40 a. m.»).
  final String hora;
  final String referencia;

  /// El comprobante ya se había usado en otro pago.
  final bool repetido;

  /// El texto de la historia de muestra («Confirmado el 1 dic»), si lo hay.
  final String nota;

  /// Identificador de quien cubrió la cuota (vacío si nadie la cubrió).
  final String cubrio;
  final bool devuelta;
  final DateTime? devueltaCuando;

  /// Quien debía dice que ya le pagó a quien cubrió (falta que lo confirme).
  final bool devueltaEnviada;

  /// El id de la salida o la división de este pago (vacío en una cuota).
  final String tramite;

  /// Lo que se paga en un trámite (en una cuota, el monto sale del calendario).
  final int monto;

  /// De la historia de muestra, no escrito en la app.
  final bool semilla;

  /// Identificador de quien organiza si anotó este pago por una persona sin la app (vacío si no).
  final String anotadoPor;

  bool get cubierta => cubrio.isNotEmpty;

  String get clave =>
      tramite.isEmpty ? claveDe(sanId, entrega, de, para) : claveDeTramite(sanId, tramite);

  static String claveDe(String sanId, int entrega, String de, String para) =>
      '$sanId|$entrega|$de|$para';

  static String claveDeTramite(String sanId, String tramite) => '$sanId|t|$tramite';

  RegistroPago copia({
    EstadoMovimiento? estado,
    DateTime? cuando,
    bool? comprobante,
    String? cubrio,
    bool? devuelta,
    DateTime? devueltaCuando,
    bool? devueltaEnviada,
    int? monto,
    int? entrega,
  }) =>
      RegistroPago(
        sanId: sanId,
        entrega: entrega ?? this.entrega,
        de: de,
        para: para,
        estado: estado ?? this.estado,
        cuando: cuando ?? this.cuando,
        comprobante: comprobante ?? this.comprobante,
        hora: hora,
        referencia: referencia,
        repetido: repetido,
        nota: nota,
        cubrio: cubrio ?? this.cubrio,
        devuelta: devuelta ?? this.devuelta,
        devueltaCuando: devueltaCuando ?? this.devueltaCuando,
        devueltaEnviada: devueltaEnviada ?? this.devueltaEnviada,
        tramite: tramite,
        monto: monto ?? this.monto,
        anotadoPor: anotadoPor,
      );

  Map<String, Object?> aJson() => <String, Object?>{
        's': sanId,
        'k': entrega,
        'de': de,
        'para': para,
        'e': estado.name,
        'c': _diaIso(cuando),
        if (comprobante) 'comp': true,
        if (hora.isNotEmpty) 'h': hora,
        if (referencia.isNotEmpty) 'ref': referencia,
        if (repetido) 'rep': true,
        if (nota.isNotEmpty) 'nota': nota,
        if (cubrio.isNotEmpty) 'cubrio': cubrio,
        if (devuelta) 'dev': true,
        if (devueltaCuando != null) 'devc': _diaIso(devueltaCuando!),
        if (devueltaEnviada) 'deve': true,
        if (tramite.isNotEmpty) 't': tramite,
        if (monto != 0) 'm': monto,
        if (anotadoPor.isNotEmpty) 'ap': anotadoPor,
      };

  /// Nulo si el renglón guardado no se entiende.
  static RegistroPago? deJson(Object? j) {
    if (j is! Map) return null;
    final Object? s = j['s'], k = j['k'], de = j['de'], para = j['para'], e = j['e'], c = j['c'];
    if (s is! String || k is! int || de is! String || para is! String || e is! String || c is! String) {
      return null;
    }
    final EstadoMovimiento? estado =
        EstadoMovimiento.values.where((EstadoMovimiento x) => x.name == e).firstOrNull;
    final DateTime? cuando = DateTime.tryParse(c);
    if (estado == null || cuando == null) return null;
    String texto(String clave) => j[clave] is String ? j[clave]! as String : '';
    return RegistroPago(
      sanId: s,
      entrega: k,
      de: de,
      para: para,
      estado: estado,
      cuando: cuando,
      comprobante: j['comp'] == true,
      hora: texto('h'),
      referencia: texto('ref'),
      repetido: j['rep'] == true,
      nota: texto('nota'),
      cubrio: texto('cubrio'),
      devuelta: j['dev'] == true,
      devueltaCuando: j['devc'] is String ? DateTime.tryParse(j['devc']! as String) : null,
      devueltaEnviada: j['deve'] == true,
      tramite: texto('t'),
      monto: j['m'] is int ? j['m']! as int : 0,
      anotadoPor: texto('ap'),
    );
  }
}

String _diaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Un movimiento de dinero. Sin lógica de pantalla: una fila de la tabla de pagos.
class Movimiento {
  const Movimiento({
    required this.id,
    required this.sanId,
    required this.tipo,
    required this.fecha,
    this.de,
    this.para,
    required this.monto,
    this.comprobante = false,
    required this.estado,
    required this.cuando,
    this.nota = '',
  });

  final String id;
  final String sanId;
  final TipoMovimiento tipo;

  /// La entrega del san a la que pertenece (0 es la primera).
  final int fecha;

  /// Quién pone el dinero (nulo en el cobro, que es lo que reúne el san) y quién lo recibe.
  final Miembro? de;
  final Miembro? para;
  final int monto;
  final bool comprobante;
  final EstadoMovimiento estado;

  /// El día en que se envió, confirmó o marcó.
  final DateTime cuando;
  final String nota;

  /// Cuenta en «pagado» y «cobrado» (el cobro es solo el espejo de lo que llegó).
  bool get esDinero => tipo != TipoMovimiento.cobro;

  bool get confirmado => estado == EstadoMovimiento.confirmado;
}

/// Una entrega del san: quién cobra y cuánto (en bruto) en esa fecha.
class EntregaDelSan {
  const EntregaDelSan(this.indice, this.fecha, this.cobran);

  final int indice;
  final DateTime fecha;
  final List<(Miembro, int)> cobran;
}

/// Los atrasos de la demostración: «san|entrega|persona» de quien no pagó una entrega ya vencida.
const Set<String> _atrasosDeDemostracion = <String>{
  'oficina|4|g-dario',
  'demo-deuda|4|g-ramon',
  'demo-deuda|5|g-ramon',
};

/// Las rifas que ya se habían hecho en «San del barrio» cuando empezó la maqueta.
const int _rifasDeMuestra = 3;

/// Los sanes de muestra y el día en que empieza la maqueta: lo que venció antes ya estaba pagado.
const Set<String> _sanesDeMuestra = <String>{
  'oficina',
  'familiar',
  'contabilidad',
  'barrio',
  'cooperativa',
  'demo-deuda',
};
final DateTime _inicioDeLaMaqueta = DateTime(2026, 12, 3);

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

/// Las entregas del san, de la primera a la última. Vacío si las cuentas del san no cuadran.
List<EntregaDelSan> entregasDe(San san) {
  if (san.seRifa) {
    final List<Rifa> hechas = estado.rifasDe(san);
    final List<DateTime> fechas = san.fechasCobro;
    return <EntregaDelSan>[
      for (int k = 0; k < fechas.length; k++)
        EntregaDelSan(k, fechas[k], <(Miembro, int)>[
          if (k < hechas.length)
            for (final Miembro m in <Miembro>{for (final Boleto b in hechas[k].salieron) b.miembro})
              (
                m,
                san.cobroPorNumero *
                    hechas[k].salieron.where((Boleto b) => b.miembro == m).length
              )
          else
            // Todavía no se rifa: lo que se junta lo tiene quien organiza.
            (san.organizadora, san.cobroPorNumero * san.numerosPorFecha),
        ]),
    ];
  }
  if (san.porNumeros) {
    if (san.errorDeNumeros != null) return <EntregaDelSan>[];
    final List<List<Cobro>> cobros = san.cobros;
    final List<DateTime> fechas = san.fechasCobro;
    return <EntregaDelSan>[
      for (int k = 0; k < cobros.length && k < fechas.length; k++)
        EntregaDelSan(k, fechas[k], <(Miembro, int)>[
          for (final Cobro c in cobros[k]) (c.miembro, san.cobroDeUnidades(c.numeros)),
        ]),
    ];
  }
  final List<Turno> turnos = <Turno>[...san.turnos]
    ..sort((Turno a, Turno b) => a.numero.compareTo(b.numero));
  return <EntregaDelSan>[
    for (int k = 0; k < turnos.length; k++)
      EntregaDelSan(k, fechaDe(turnos[k].fecha), <(Miembro, int)>[
        (turnos[k].miembro, san.cobroPorNumero),
      ]),
  ];
}

/// La entrega que está en curso (la que se está pagando ahora).
int fechaActualDe(San san) {
  if (san.seRifa) {
    final int n = estado.rifasDe(san).length;
    return n >= san.nFechas ? san.nFechas - 1 : n;
  }
  if (san.porNumeros) return san.proximaFecha;
  final int ultimo = san.turnos.length - 1;
  return (san.proximo - 1).clamp(0, ultimo < 0 ? 0 : ultimo).toInt();
}

/// Reparte lo que cada quien debe poner entre quienes reciben (voraz, de mayor a menor).
List<(Miembro, Miembro, int)> _transferencias(Map<Miembro, int> neto) {
  int porNombre(MapEntry<Miembro, int> a, MapEntry<Miembro, int> b) {
    final int c = b.value.compareTo(a.value);
    return c != 0 ? c : a.key.nombre.compareTo(b.key.nombre);
  }

  final List<MapEntry<Miembro, int>> pagan = <MapEntry<Miembro, int>>[
    for (final MapEntry<Miembro, int> e in neto.entries)
      if (e.value < 0) MapEntry<Miembro, int>(e.key, -e.value),
  ]..sort(porNombre);
  final List<MapEntry<Miembro, int>> reciben = <MapEntry<Miembro, int>>[
    for (final MapEntry<Miembro, int> e in neto.entries)
      if (e.value > 0) e,
  ]..sort(porNombre);
  final List<int> falta = <int>[for (final MapEntry<Miembro, int> e in reciben) e.value];
  final List<(Miembro, Miembro, int)> r = <(Miembro, Miembro, int)>[];
  int k = 0;
  for (final MapEntry<Miembro, int> p in pagan) {
    int resto = p.value;
    while (resto > 0 && k < reciben.length) {
      final int t = resto < falta[k] ? resto : falta[k];
      r.add((p.key, reciben[k].key, t));
      resto -= t;
      falta[k] -= t;
      if (falta[k] == 0) k++;
    }
  }
  return r;
}

/// Los números de cada persona en la entrega [k]: los de ahora, deshaciendo los traspasos que
/// empiezan después (quien tenía el número antes de pasarlo sigue siendo quien pagaba antes).
Map<Miembro, int> unidadesEn(San san, int k, List<Traspaso> traspasos) {
  final Map<Miembro, int> r = <Miembro, int>{
    for (final Participacion p in san.participaciones)
      if (p.numeros > 0) p.miembro: p.numeros,
  };
  for (final Traspaso t in traspasos.reversed) {
    if (k >= t.desde) continue;
    final int quedan = (r[t.a] ?? 0) - t.unidades;
    if (quedan > 0) {
      r[t.a] = quedan;
    } else {
      r.remove(t.a);
    }
    r[t.de] = (r[t.de] ?? 0) + t.unidades;
  }
  return r;
}

/// Quién le paga a quién en la entrega [e], con lo que cada quien tiene en ella.
List<(Miembro, Miembro, int)> transferenciasDeEntrega(San san, EntregaDelSan e, List<Traspaso> traspasos) {
  final Map<Miembro, int> numeros = unidadesEn(san, e.indice, traspasos);
  final Map<Miembro, int> cuota = <Miembro, int>{
    for (final MapEntry<Miembro, int> p in numeros.entries) p.key: san.cuotaDeUnidades(p.value),
  };
  final Map<Miembro, int> neto = <Miembro, int>{
    for (final MapEntry<Miembro, int> c in cuota.entries) c.key: -c.value,
  };
  for (final (Miembro, int) c in e.cobran) {
    neto[c.$1] = (neto[c.$1] ?? 0) + c.$2;
  }
  return _transferencias(neto);
}

/// La historia de muestra del libro: cómo estaba el pago de [de] a [para] en la entrega [k]
/// cuando empezó la maqueta (nulo si no había pago). Lo vencido antes de empezar ya estaba pagado
/// (salvo [_atrasosDeDemostracion]); en la entrega en curso, lo que la demostración trae enviado
/// o confirmado. Es lo que traería la base; lo que se escribe en la app va encima.
RegistroPago? semillaDelLibro(San san, int k, Miembro de, Miembro para, DateTime fechaEntrega) {
  // En el modo real no hay historia de muestra: los pagos llegarán del servidor.
  if (modoReal) return null;
  RegistroPago reg(
    EstadoMovimiento e,
    DateTime cuando, {
    bool comprobante = true,
    String hora = '',
    String referencia = '',
    bool repetido = false,
    String nota = '',
  }) =>
      RegistroPago(
        sanId: san.id,
        entrega: k,
        de: de.clave,
        para: para.clave,
        estado: e,
        cuando: cuando,
        comprobante: comprobante,
        hora: hora,
        referencia: referencia,
        repetido: repetido,
        nota: nota,
        semilla: true,
      );
  if (_sanesDeMuestra.contains(san.id) &&
      !_dia(fechaEntrega).isAfter(_inicioDeLaMaqueta) &&
      !_atrasosDeDemostracion.contains('${san.id}|$k|${de.clave}')) {
    return reg(EstadoMovimiento.confirmado, fechaEntrega);
  }
  if (san.seRifa) {
    // Al empezar, todos habían pagado la entrega que sigue. Tras cada rifa, la app escribe los
    // pagos de la siguiente como enviados (véase `EstadoApp._guardarRifa`).
    final int base = san.id == 'barrio' ? _rifasDeMuestra : 0;
    if (k < base || de == san.organizadora) return null;
    final List<Miembro> otros = <Miembro>[
      for (final Participacion p in san.participaciones)
        if (p.miembro != san.organizadora) p.miembro,
    ];
    final int i = otros.indexOf(de);
    if (i < 0) return null;
    final datos = datosDePagoDemo(san.id, de, i, otros.length);
    return reg(
      EstadoMovimiento.confirmado,
      k == base ? _inicioDeLaMaqueta : fechaEntrega,
      comprobante: datos.tiene,
      hora: datos.cuando,
      referencia: datos.referencia,
    );
  }
  if (k != fechaActualDe(san)) return null;
  if (san.porNumeros) {
    // Lo que le mandaron a la persona de la sesión para la próxima fecha, por confirmar.
    final List<Transferencia> mias = estado.transferenciasQueRecibe(san);
    final int i = mias.indexWhere((Transferencia t) => t.de == de);
    if (i < 0) return null;
    final datos = datosDePagoDemo(san.id, de, i, mias.length);
    return reg(EstadoMovimiento.enviado, _inicioDeLaMaqueta,
        comprobante: datos.tiene, hora: datos.cuando, referencia: datos.referencia);
  }
  if (san.id != oficina.id) return null;
  // San de la oficina: las cuotas de la quincena que ya estaban confirmadas o enviadas.
  for (final CuotaMiembro c in oficina.cuotas) {
    if (c.miembro.clave != de.clave) continue;
    if (c.estado == EstadoCuota.confirmado && c.detalle.startsWith('Confirmado el ')) {
      return reg(EstadoMovimiento.confirmado, fechaDe(c.detalle.substring(14)), nota: c.detalle);
    }
    if (c.estado == EstadoCuota.porConfirmar) {
      // Wanda mandó la transferencia pero no subió comprobante; el de Junior ya se usó en otro pago.
      final bool sin = c.miembro == Gente.wanda;
      return reg(
        EstadoMovimiento.enviado,
        sin ? DateTime(2026, 12, 3) : DateTime(2026, 12, 2),
        comprobante: !sin,
        hora: sin ? '3 dic, 9:40 a. m.' : '2 dic, 6:15 p. m.',
        referencia: sin ? 'Ref. 8841' : 'Ref. 8837',
        repetido: c.capturaRepetida,
        nota: c.detalle,
      );
    }
  }
  return null;
}

/// El libro de [san]: todos sus movimientos, de la primera entrega a la última.
List<Movimiento> movimientosDe(San san) {
  final List<Movimiento> r = <Movimiento>[];
  final Miembro org = san.organizadora;
  final List<Traspaso> traspasos = estado.traspasosDe(san);
  int n = 0;
  // Lo que cada deudor debe por las cuotas que otra persona cubrió, por «entrega|persona».
  final Map<String, int> cubiertoPor = <String, int>{};
  for (final EntregaDelSan e in entregasDe(san)) {
    final Map<Miembro, int> cuota = <Miembro, int>{
      for (final MapEntry<Miembro, int> p in unidadesEn(san, e.indice, traspasos).entries)
        p.key: san.cuotaDeUnidades(p.value),
    };
    final Map<Miembro, int> bruto = <Miembro, int>{for (final (Miembro, int) c in e.cobran) c.$1: c.$2};
    // Lo que cada cobrador recibe de los demás, para saber si su cobro está completo.
    final Map<Miembro, bool> completo = <Miembro, bool>{for (final Miembro c in bruto.keys) c: true};
    final Map<Miembro, bool> algo = <Miembro, bool>{for (final Miembro c in bruto.keys) c: false};
    final List<Movimiento> deEntrega = <Movimiento>[];
    for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasos)) {
      final RegistroPago? s = estado.pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
      if (s != null && s.cubierta) {
        // Quien organiza la cubrió: a quien cobra ya le llegó.
        final Miembro cubrio = estado.miembroDelLibro(san, s.cubrio) ?? org;
        algo[t.$2] = true;
        cubiertoPor['${e.indice}|${t.$1.clave}'] = (cubiertoPor['${e.indice}|${t.$1.clave}'] ?? 0) + t.$3;
        deEntrega.add(Movimiento(
          id: '${san.id}-${e.indice}-${n++}',
          sanId: san.id,
          tipo: TipoMovimiento.cuotaCubierta,
          fecha: e.indice,
          de: cubrio,
          para: t.$2,
          monto: t.$3,
          estado: EstadoMovimiento.confirmado,
          cuando: s.cuando,
          nota: conPunto(tr('La cubrió {corto}', {'corto': cubrio.corto})),
        ));
        continue;
      }
      if (s == null) {
        completo[t.$2] = false;
        continue;
      }
      algo[t.$2] = true;
      if (s.estado != EstadoMovimiento.confirmado) completo[t.$2] = false;
      deEntrega.add(Movimiento(
        id: '${san.id}-${e.indice}-${n++}',
        sanId: san.id,
        tipo: TipoMovimiento.cuota,
        fecha: e.indice,
        de: t.$1,
        para: t.$2,
        monto: t.$3,
        comprobante: s.comprobante,
        estado: s.estado,
        cuando: s.cuando,
      ));
    }
    for (final MapEntry<Miembro, int> c in bruto.entries) {
      final int propia = cuota.containsKey(c.key)
          ? (cuota[c.key]! < c.value ? cuota[c.key]! : c.value)
          : 0;
      if (propia > 0) {
        deEntrega.add(Movimiento(
          id: '${san.id}-${e.indice}-${n++}',
          sanId: san.id,
          tipo: TipoMovimiento.cuota,
          fecha: e.indice,
          de: c.key,
          para: c.key,
          monto: propia,
          estado: EstadoMovimiento.confirmado,
          cuando: e.fecha,
          nota: tr('Su cuota se descuenta de lo que cobra.'),
        ));
      }
      final EstadoMovimiento? estadoCobro = completo[c.key]!
          ? EstadoMovimiento.confirmado
          : (algo[c.key]! ? EstadoMovimiento.enviado : null);
      if (estadoCobro != null) {
        deEntrega.add(Movimiento(
          id: '${san.id}-${e.indice}-${n++}',
          sanId: san.id,
          tipo: TipoMovimiento.cobro,
          fecha: e.indice,
          para: c.key,
          monto: c.value,
          estado: estadoCobro,
          cuando: e.fecha,
          nota: tr('Cobra su turno.'),
        ));
        if (san.gananciaPct > 0 && c.key != org) {
          deEntrega.add(Movimiento(
            id: '${san.id}-${e.indice}-${n++}',
            sanId: san.id,
            tipo: TipoMovimiento.ganancia,
            fecha: e.indice,
            de: c.key,
            para: org,
            monto: san.gananciaDe(c.value),
            estado: estadoCobro,
            cuando: e.fecha,
            nota: tr('Comisión de quien organiza.'),
          ));
        }
      }
    }
    r.addAll(deEntrega);
  }
  // Lo que se paga entre personas: quien toma un número le devuelve a quien lo dejó lo ya pagado,
  // y quien debía una cuota cubierta le paga a quien la cubrió.
  for (final Traspaso t in traspasos) {
    if (t.monto <= 0) continue;
    r.add(Movimiento(
      id: '${san.id}-${t.id}',
      sanId: san.id,
      tipo: TipoMovimiento.pagoEntrePersonas,
      fecha: t.desde > 0 ? t.desde - 1 : 0,
      de: t.a,
      para: t.de,
      monto: t.monto,
      comprobante: t.comprobante,
      estado: EstadoMovimiento.confirmado,
      cuando: t.cuando,
      nota: t.nota,
    ));
  }
  for (final Cubierta c in estado.cubiertasDe(san.id, san: san)) {
    if (!c.pagada) continue;
    final int monto = cubiertoPor['${c.entrega}|${c.deudor.clave}'] ?? 0;
    if (monto <= 0) continue;
    r.add(Movimiento(
      id: '${san.id}-pago-${c.id}',
      sanId: san.id,
      tipo: TipoMovimiento.pagoEntrePersonas,
      fecha: c.entrega,
      de: c.deudor,
      para: c.cubrio,
      monto: monto,
      estado: EstadoMovimiento.confirmado,
      cuando: c.cuando,
      nota: tr('Pagó la cuota que {corto} cubrió.', {'corto': c.cubrio.corto}),
    ));
  }
  return r;
}

/// Las cuotas atrasadas de [m]: las vencidas que no pagó (con a quién se le debe y de qué fecha)
/// y las que quien organiza cubrió y todavía no le paga. Un pago enviado que espera confirmación
/// no es un atraso; uno que no llegó o al que se le pidió otro comprobante, sí.
List<DeudaDeCuota> deudasDe(San san, Miembro m, {DateTime? hoy}) {
  final List<EntregaDelSan> entregas = entregasDe(san);
  final int hasta = entregaVencida(entregas, hoy ?? sinTerminar.hoy);
  final List<Traspaso> traspasos = estado.traspasosDe(san);
  final List<Cubierta> cubiertas = estado.cubiertasDe(san.id, san: san);
  final List<DeudaDeCuota> r = <DeudaDeCuota>[];
  for (final EntregaDelSan e in entregas) {
    // Lo vencido sin pagar es deuda; una cuota cubierta se le debe a quien la cubrió desde que
    // la cubrió, aunque su fecha no haya llegado.
    final bool vencida = e.indice <= hasta;
    if (!vencida && !cubiertas.any((Cubierta x) => x.entrega == e.indice && x.deudor.clave == m.clave)) {
      continue;
    }
    final List<(Miembro, Miembro, int)> suyas = <(Miembro, Miembro, int)>[
      for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasos))
        if (t.$1 == m) t,
    ];
    Cubierta? c;
    for (final Cubierta x in cubiertas) {
      if (x.entrega == e.indice && x.deudor.clave == m.clave) c = x;
    }
    if (c != null) {
      final int monto = suyas.fold(0, (int a, (Miembro, Miembro, int) t) => a + t.$3);
      if (!c.pagada && monto > 0) {
        r.add(DeudaDeCuota(
            entrega: e.indice,
            fecha: e.fecha,
            para: c.cubrio,
            monto: monto,
            moneda: san.moneda,
            cubiertaPor: c.cubrio,
            cubierta: c));
      }
      continue;
    }
    for (final (Miembro, Miembro, int) t in suyas) {
      final RegistroPago? s = estado.pagoEn(san, e.indice, m, t.$2, fecha: e.fecha);
      if (s != null &&
          (s.estado == EstadoMovimiento.confirmado || s.estado == EstadoMovimiento.enviado)) {
        continue;
      }
      r.add(DeudaDeCuota(entrega: e.indice, fecha: e.fecha, para: t.$2, monto: t.$3, moneda: san.moneda));
    }
  }
  return r;
}

/// La última entrega con fecha hasta [hoy], o −1 si todavía no vence ninguna.
int entregaVencida(List<EntregaDelSan> entregas, DateTime hoy) {
  int k = -1;
  for (final EntregaDelSan e in entregas) {
    if (!_dia(e.fecha).isAfter(_dia(hoy))) k = e.indice;
  }
  return k;
}

/// La fila del cuadre de una persona.
class FilaCuadre {
  const FilaCuadre({
    required this.miembro,
    required this.numeros,
    required this.pagado,
    required this.cobrado,
    required this.saldo,
    required this.movimientos,
    required this.moneda,
    this.nota = '',
    this.deudas = const <DeudaDeCuota>[],
    this.porConfirmar = 0,
  });

  /// Lo que mandó y espera confirmación: no es deuda ni atraso.
  final int porConfirmar;

  /// Lo que de verdad debe: lo que le falta poner, sin lo que ya mandó y falta confirmar.
  int get debe {
    final int d = saldo - porConfirmar;
    return saldo <= 0 || d <= 0 ? 0 : d;
  }

  /// «Salió el 12 dic · su número lo tomó Nena R.», o vacío.
  final String nota;

  /// Sus cuotas atrasadas, con a quién se le deben y de qué fecha.
  final List<DeudaDeCuota> deudas;

  final Moneda moneda;
  final Miembro miembro;
  final String numeros;
  final int pagado;
  final int cobrado;

  /// Véase la fórmula en [TipoMovimiento]: > 0 debe, < 0 se le debe.
  final int saldo;
  final List<Movimiento> movimientos;

  String get textoSaldo {
    if (saldo == 0) return tr('Al día');
    if (saldo < 0) return tr('Se le debe {dinero}', {'dinero': moneda.escribe(-saldo)});
    if (debe == 0) return tr('Enviado, falta confirmar');
    return porConfirmar > 0
        ? tr('Debe {dinero} · enviado {dinero2}, falta confirmar', {'dinero': moneda.escribe(debe), 'dinero2': moneda.escribe(porConfirmar)})
        : tr('Debe {dinero}', {'dinero': moneda.escribe(saldo)});
  }
}

class Cuadre {
  const Cuadre(this.san, this.filas, this.movimientos, this.hastaEntrega);

  final San san;
  final List<FilaCuadre> filas;
  final List<Movimiento> movimientos;

  /// La última entrega vencida que cuenta en los saldos (−1 si ninguna).
  final int hastaEntrega;

  /// Lo que falta por cuadrar: lo que algunas personas deben, sin lo enviado que falta confirmar.
  int get porCuadrar => filas.fold(0, (int a, FilaCuadre f) => a + f.debe);

  /// Lo enviado que espera confirmación.
  int get porConfirmar => filas.fold(
      0, (int a, FilaCuadre f) => f.saldo > 0 ? a + (f.porConfirmar < f.saldo ? f.porConfirmar : f.saldo) : a);

  String get linea {
    if (porCuadrar > 0) return tr('Faltan {dinero} por cuadrar.', {'dinero': san.dinero(porCuadrar)});
    return porConfirmar > 0 ? tr('Falta confirmar {dinero}.', {'dinero': san.dinero(porConfirmar)}) : tr('Todo cuadra.');
  }
}

/// El cuadre de [san] a [hoy] (el «hoy» de la app si no se dice).
Cuadre cuadreDe(San san, {DateTime? hoy}) {
  final List<EntregaDelSan> entregas = entregasDe(san);
  final DateTime dia = hoy ?? sinTerminar.hoy;
  final int hasta = entregaVencida(entregas, dia);
  final List<Movimiento> libro = movimientosDe(san);
  final Miembro org = san.organizadora;
  final List<Traspaso> traspasos = estado.traspasosDe(san);
  // Quienes cuentan: los de ahora y quienes ya salieron (con su fila al día y su nota).
  final List<(Miembro, String, String)> gente = <(Miembro, String, String)>[
    for (final Participacion p in san.participaciones)
      if (p.numeros > 0) (p.miembro, cantidadTexto(p.numeros, san.escala), ''),
  ];
  for (final Traspaso t in traspasos) {
    if (t.nota.isEmpty || gente.any(((Miembro, String, String) g) => g.$1 == t.de)) continue;
    gente.add((t.de, tr('Salió'), t.nota));
  }
  final List<FilaCuadre> filas = <FilaCuadre>[];
  for (final (Miembro m, String numeros, String nota) in gente) {
    int pagadoDebido = 0;
    int cobradoDebido = 0;
    for (final EntregaDelSan e in entregas) {
      if (e.indice > hasta) break;
      pagadoDebido += san.cuotaDeUnidades(unidadesEn(san, e.indice, traspasos)[m] ?? 0);
      for (final (Miembro, int) c in e.cobran) {
        if (c.$1 == m) {
          cobradoDebido += c.$2;
          if (san.gananciaPct > 0 && m != org) pagadoDebido += san.gananciaDe(c.$2);
        } else if (san.gananciaPct > 0 && m == org) {
          cobradoDebido += san.gananciaDe(c.$2);
        }
      }
    }
    // Lo que se debe entre personas: lo del traspaso de un número y lo de una cuota cubierta.
    for (final Traspaso t in traspasos) {
      if (t.monto <= 0 || (t.desde > 0 ? t.desde - 1 : 0) > hasta) continue;
      if (m == t.a) pagadoDebido += t.monto;
      if (m == t.de) cobradoDebido += t.monto;
    }
    // Una cuota cubierta no cambia lo que se debe: la puso quien cubrió (cuenta como su pago) y
    // quien la debía la devuelve con un pago entre personas.
    int pagado = 0;
    int cobrado = 0;
    int enviado = 0;
    final List<Movimiento> suyos = <Movimiento>[];
    for (final Movimiento x in libro) {
      if (x.de != m && x.para != m) continue;
      suyos.add(x);
      if (!x.esDinero || x.fecha > hasta) continue;
      if (x.tipo == TipoMovimiento.cuota &&
          x.estado == EstadoMovimiento.enviado &&
          x.de == m &&
          x.para != m) {
        enviado += x.monto;
      }
      if (!x.confirmado) continue;
      if (x.de == m) pagado += x.monto;
      if (x.para == m) cobrado += x.monto;
    }
    filas.add(FilaCuadre(
      moneda: san.moneda,
      miembro: m,
      numeros: numeros,
      pagado: pagado,
      cobrado: cobrado,
      saldo: (cobrado - pagado) - (cobradoDebido - pagadoDebido),
      movimientos: suyos,
      nota: nota,
      deudas: deudasDe(san, m, hoy: dia),
      porConfirmar: enviado,
    ));
  }
  return Cuadre(san, filas, libro, hasta);
}

String _fecha(DateTime d) => fechaCorta(d);

/// Qué dice un movimiento desde el punto de vista de [m].
String textoDeMovimiento(Movimiento x, Miembro m, {required Moneda moneda}) {
  final String suf = switch (x.estado) {
    EstadoMovimiento.confirmado => tr('confirmado'),
    EstadoMovimiento.enviado => tr('enviado, falta confirmar'),
    EstadoMovimiento.noLlego => tr('marcado «No me llegó»'),
    EstadoMovimiento.pideOtro => tr('falta otro comprobante'),
  };
  switch (x.tipo) {
    case TipoMovimiento.cobro:
      return tr('Cobró su turno de {dinero} · {suf}', {'dinero': moneda.escribe(x.monto), 'suf': suf});
    case TipoMovimiento.ganancia:
      return x.de == m
          ? tr('Comisión de quien organiza: {dinero} · {suf}', {'dinero': moneda.escribe(x.monto), 'suf': suf})
          : tr('Recibió {dinero} de comisión por organizar · {suf}', {'dinero': moneda.escribe(x.monto), 'suf': suf});
    case TipoMovimiento.cuota:
    case TipoMovimiento.pagoEntrePersonas:
    case TipoMovimiento.cuotaCubierta:
      if (x.de == x.para) return tr('Su cuota de {dinero} se descuenta de lo que cobra', {'dinero': moneda.escribe(x.monto)});
      return x.de == m
          ? tr('Pagó {dinero} a {corto} · {suf}', {'dinero': moneda.escribe(x.monto), 'corto': x.para!.corto, 'suf': suf})
          : tr('Recibió {dinero} de {corto} · {suf}', {'dinero': moneda.escribe(x.monto), 'corto': x.de!.corto, 'suf': suf});
  }
}

String _quien(Movimiento x) => switch (x.tipo) {
      TipoMovimiento.cobro => tr('Cobra {nombre}', {'nombre': x.para!.nombre}),
      _ => x.de == x.para
          ? tr('{nombre} (su propia cuota)', {'nombre': x.de!.nombre})
          : '${x.de!.nombre} → ${x.para!.nombre}',
    };

String _queFue(Movimiento x) {
  final String tipo = switch (x.tipo) {
    TipoMovimiento.cuota => tr('Cuota'),
    TipoMovimiento.cobro => tr('Cobro'),
    TipoMovimiento.ganancia => tr('Comisión'),
    TipoMovimiento.pagoEntrePersonas => tr('Pago entre personas'),
    TipoMovimiento.cuotaCubierta => tr('Cuota cubierta'),
  };
  return tipo;
}

/// La hoja «Cuadre»: persona, números, pagado, cobrado y lo que debe o se le debe. Los montos van
/// como números (la fila final suma lo que se puede sumar).
List<List<String>> filasDelCuadre(Cuadre c) {
  int suma(int Function(FilaCuadre) f) => c.filas.fold(0, (int a, FilaCuadre x) => a + f(x));
  return <List<String>>[
    <String>[
      tr('Persona'),
      tr('Números'),
      for (final String t in <String>[tr('Pagado'), tr('Cobrado'), tr('Debe'), tr('Se le debe')]) conMoneda(t, c.san.moneda),
    ],
    for (final FilaCuadre f in c.filas)
      <String>[
        f.miembro.nombre,
        f.numeros,
        celdaNumerica(f.pagado),
        celdaNumerica(f.cobrado),
        celdaNumerica(f.debe),
        celdaNumerica(f.saldo < 0 ? -f.saldo : 0),
      ],
    <String>[
      tr('Total'),
      '',
      celdaNumerica(suma((FilaCuadre f) => f.pagado)),
      celdaNumerica(suma((FilaCuadre f) => f.cobrado)),
      celdaNumerica(suma((FilaCuadre f) => f.debe)),
      celdaNumerica(suma((FilaCuadre f) => f.saldo < 0 ? -f.saldo : 0)),
    ],
  ];
}

/// La hoja «Movimientos»: fecha, entrega, quién, qué, monto, estado y comprobante sí/no. Las cuotas
/// vencidas sin pago salen con el estado «atrasado».
List<List<String>> filasDeMovimientos(Cuadre c) => <List<String>>[
      <String>[tr('Fecha'), tr('Entrega'), tr('¿Quién?'), tr('¿Qué?'), conMoneda(tr('Monto'), c.san.moneda), tr('Estado'), tr('Comprobante')],
      for (final Movimiento x in c.movimientos)
        <String>[
          _fecha(x.cuando),
          celdaNumerica(x.fecha + 1),
          _quien(x),
          _queFue(x),
          celdaNumerica(x.monto),
          switch (x.estado) {
            EstadoMovimiento.confirmado => tr('confirmado'),
            EstadoMovimiento.enviado => tr('enviado'),
            EstadoMovimiento.noLlego => tr('no llegó'),
            EstadoMovimiento.pideOtro => tr('falta otro comprobante'),
          },
          x.comprobante ? tr('sí') : tr('no'),
        ],
      for (final FilaCuadre f in c.filas)
        for (final DeudaDeCuota d in f.deudas)
          if (d.cubierta == null)
            <String>[
              _fecha(d.fecha),
              celdaNumerica(d.entrega + 1),
              '${f.miembro.nombre} → ${d.para.nombre}',
              tr('Cuota · atrasada'),
              celdaNumerica(d.monto),
              tr('atrasado'),
              tr('no'),
            ],
    ];

/// El cuadre para auditar: .xlsx con las hojas «Cuadre» y «Movimientos».
Uint8List cuadreXlsx(Cuadre c) => escribirXlsxHojas(<String, List<List<String>>>{
      tr('Cuadre'): filasDelCuadre(c),
      tr('Movimientos'): filasDeMovimientos(c),
    });
