import 'dart:typed_data';

import 'datos.dart';
import 'salidas.dart';
import 'sin_terminar.dart' show sinTerminar;
import 'xlsx/escribir_xlsx.dart';

/// El LIBRO DE MOVIMIENTOS: la única fuente del dinero de un san.
///
/// MiSan no mueve dinero: calcula, anota y pide comprobante. Cada vez que alguien paga, cobra o
/// cubre una cuota queda un [Movimiento]. Todas las cuentas (el cuadre, el .xlsx, y después las
/// salidas y las divisiones) salen de [movimientosDe]; ninguna pantalla suma por su cuenta.
///
/// ## Cómo se llena
/// Hoy, con datos de demostración: las entregas ya vencidas se generan como pagadas y
/// confirmadas (salvo los atrasos de la demostración, [_atrasosDeDemostracion]); la entrega en
/// curso sale de lo que se ha confirmado en pantalla; y cada confirmación se sella en el libro
/// (`EstadoApp.sellosDelLibro`, guardado en el almacén) para no perderse al pasar de fecha.
/// Con la base real, `movimientosDe` leerá la tabla de pagos y nada más cambia.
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

enum EstadoMovimiento { enviado, confirmado, noLlego }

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

/// Los atrasos de la demostración: «san|entrega|nombre» de quien no pagó una entrega ya vencida.
const Set<String> _atrasosDeDemostracion = <String>{
  'oficina|4|Darío Santana',
  'demo-deuda|4|Ramón Peña',
  'demo-deuda|5|Ramón Peña',
};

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

/// Cómo está el pago de [m] en la entrega [k] de [san]: lo sellado, si hay; si no, la entrega en
/// curso sale de lo que se ha confirmado en pantalla. Lo que no tiene pago confirmado está
/// pendiente y, si su fecha ya pasó, atrasado: nunca se da por pagado. La única excepción es la
/// historia de los sanes de muestra, que ya venía pagada antes de que la maqueta empezara.
/// Nulo si no hay pago.
(EstadoMovimiento, DateTime)? _estadoDelPago(San san, int k, Miembro m, DateTime fechaEntrega) {
  final SelloLibro? sello = estado.sellosDelLibro['${san.id}|$k|${m.clave}'];
  if (sello != null) return (sello.estado, sello.cuando);
  if (k == fechaActualDe(san)) {
    final EstadoMovimiento? vivo = estado.estadoVivoDe(san, m);
    return vivo == null ? null : (vivo, _dia(sinTerminar.hoy));
  }
  if (_sanesDeMuestra.contains(san.id) &&
      !_dia(fechaEntrega).isAfter(_inicioDeLaMaqueta) &&
      !_atrasosDeDemostracion.contains('${san.id}|$k|${m.nombre}')) {
    return (EstadoMovimiento.confirmado, fechaEntrega);
  }
  return null;
}

/// El libro de [san]: todos sus movimientos, de la primera entrega a la última.
List<Movimiento> movimientosDe(San san) {
  final List<Movimiento> r = <Movimiento>[];
  final Miembro org = san.organizadora;
  final List<Traspaso> traspasos = estado.traspasosDe(san);
  final List<Cubierta> cubiertas = estado.cubiertasDe(san.id);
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
      final Cubierta? cubierta = _cubiertaDe(cubiertas, e.indice, t.$1);
      if (cubierta != null) {
        // Quien organiza la cubrió: a quien cobra ya le llegó.
        algo[t.$2] = true;
        cubiertoPor['${e.indice}|${t.$1.clave}'] = (cubiertoPor['${e.indice}|${t.$1.clave}'] ?? 0) + t.$3;
        deEntrega.add(Movimiento(
          id: '${san.id}-${e.indice}-${n++}',
          sanId: san.id,
          tipo: TipoMovimiento.cuotaCubierta,
          fecha: e.indice,
          de: cubierta.cubrio,
          para: t.$2,
          monto: t.$3,
          estado: EstadoMovimiento.confirmado,
          cuando: cubierta.cuando,
          nota: 'La cubrió ${cubierta.cubrio.corto}.',
        ));
        continue;
      }
      final (EstadoMovimiento, DateTime)? s = _estadoDelPago(san, e.indice, t.$1, e.fecha);
      if (s == null) {
        completo[t.$2] = false;
        continue;
      }
      algo[t.$2] = true;
      if (s.$1 != EstadoMovimiento.confirmado) completo[t.$2] = false;
      deEntrega.add(Movimiento(
        id: '${san.id}-${e.indice}-${n++}',
        sanId: san.id,
        tipo: TipoMovimiento.cuota,
        fecha: e.indice,
        de: t.$1,
        para: t.$2,
        monto: t.$3,
        comprobante: s.$1 != EstadoMovimiento.noLlego,
        estado: s.$1,
        cuando: s.$2,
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
          nota: 'Su cuota se descuenta de lo que cobra.',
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
          nota: 'Cobra su turno.',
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
            nota: 'Ganancia de quien organiza.',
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
  for (final Cubierta c in cubiertas) {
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
      nota: 'Pagó la cuota que ${c.cubrio.corto} cubrió.',
    ));
  }
  return r;
}

Cubierta? _cubiertaDe(List<Cubierta> cubiertas, int entrega, Miembro deudor) {
  for (final Cubierta c in cubiertas) {
    if (c.entrega == entrega && c.deudor == deudor) return c;
  }
  return null;
}

/// Las cuotas atrasadas de [m]: las vencidas que no pagó (con a quién se le debe y de qué fecha)
/// y las que quien organiza cubrió y todavía no le paga.
List<DeudaDeCuota> deudasDe(San san, Miembro m, {DateTime? hoy}) {
  final List<EntregaDelSan> entregas = entregasDe(san);
  final int hasta = entregaVencida(entregas, hoy ?? sinTerminar.hoy);
  final List<Traspaso> traspasos = estado.traspasosDe(san);
  final List<Cubierta> cubiertas = estado.cubiertasDe(san.id);
  final List<DeudaDeCuota> r = <DeudaDeCuota>[];
  for (final EntregaDelSan e in entregas) {
    if (e.indice > hasta) break;
    final Cubierta? c = _cubiertaDe(cubiertas, e.indice, m);
    final int monto = transferenciasDeEntrega(san, e, traspasos)
        .where(((Miembro, Miembro, int) t) => t.$1 == m)
        .fold(0, (int a, (Miembro, Miembro, int) t) => a + t.$3);
    if (c != null) {
      if (!c.pagada && monto > 0) {
        r.add(DeudaDeCuota(
            entrega: e.indice,
            fecha: e.fecha,
            para: c.cubrio,
            monto: monto,
            cubiertaPor: c.cubrio,
            cubierta: c));
      }
      continue;
    }
    for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasos)) {
      if (t.$1 != m) continue;
      final (EstadoMovimiento, DateTime)? s = _estadoDelPago(san, e.indice, m, e.fecha);
      if (s != null && s.$1 != EstadoMovimiento.noLlego) continue;
      r.add(DeudaDeCuota(entrega: e.indice, fecha: e.fecha, para: t.$2, monto: t.$3));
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
    this.nota = '',
    this.deudas = const <DeudaDeCuota>[],
  });

  /// «Salió el 12 dic · su número lo tomó Nena R.», o vacío.
  final String nota;

  /// Sus cuotas atrasadas, con a quién se le deben y de qué fecha.
  final List<DeudaDeCuota> deudas;

  final Miembro miembro;
  final String numeros;
  final int pagado;
  final int cobrado;

  /// Véase la fórmula en [TipoMovimiento]: > 0 debe, < 0 se le debe.
  final int saldo;
  final List<Movimiento> movimientos;

  String get textoSaldo => saldo == 0
      ? 'Al día'
      : (saldo > 0 ? 'Debe ${rd(saldo)}' : 'Se le debe ${rd(-saldo)}');
}

class Cuadre {
  const Cuadre(this.san, this.filas, this.movimientos, this.hastaEntrega);

  final San san;
  final List<FilaCuadre> filas;
  final List<Movimiento> movimientos;

  /// La última entrega vencida que cuenta en los saldos (−1 si ninguna).
  final int hastaEntrega;

  /// Lo que falta por cuadrar: lo que algunas personas deben (es lo mismo que se les debe a otras).
  int get porCuadrar => filas.fold(0, (int a, FilaCuadre f) => f.saldo > 0 ? a + f.saldo : a);

  String get linea => porCuadrar == 0 ? 'Todo cuadra.' : 'Faltan ${rd(porCuadrar)} por cuadrar.';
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
    gente.add((t.de, 'Salió', t.nota));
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
    final List<Movimiento> suyos = <Movimiento>[];
    for (final Movimiento x in libro) {
      if (x.de != m && x.para != m) continue;
      suyos.add(x);
      if (!x.esDinero || !x.confirmado || x.fecha > hasta) continue;
      if (x.de == m) pagado += x.monto;
      if (x.para == m) cobrado += x.monto;
    }
    filas.add(FilaCuadre(
      miembro: m,
      numeros: numeros,
      pagado: pagado,
      cobrado: cobrado,
      saldo: (cobrado - pagado) - (cobradoDebido - pagadoDebido),
      movimientos: suyos,
      nota: nota,
      deudas: deudasDe(san, m, hoy: dia),
    ));
  }
  return Cuadre(san, filas, libro, hasta);
}

String _fecha(DateTime d) => fechaCorta(d);

/// Qué dice un movimiento desde el punto de vista de [m].
String textoDeMovimiento(Movimiento x, Miembro m) {
  final String suf = switch (x.estado) {
    EstadoMovimiento.confirmado => 'confirmado',
    EstadoMovimiento.enviado => 'enviado, falta confirmar',
    EstadoMovimiento.noLlego => 'marcado «No me llegó»',
  };
  switch (x.tipo) {
    case TipoMovimiento.cobro:
      return 'Cobró su turno de ${rd(x.monto)} · $suf';
    case TipoMovimiento.ganancia:
      return x.de == m
          ? 'Ganancia de quien organiza: ${rd(x.monto)} · $suf'
          : 'Recibió ${rd(x.monto)} de ganancia por organizar · $suf';
    case TipoMovimiento.cuota:
    case TipoMovimiento.pagoEntrePersonas:
    case TipoMovimiento.cuotaCubierta:
      if (x.de == x.para) return 'Su cuota de ${rd(x.monto)} se descuenta de lo que cobra';
      return x.de == m
          ? 'Pagó ${rd(x.monto)} a ${x.para!.corto} · $suf'
          : 'Recibió ${rd(x.monto)} de ${x.de!.corto} · $suf';
  }
}

String _quien(Movimiento x) => switch (x.tipo) {
      TipoMovimiento.cobro => 'Cobra ${x.para!.nombre}',
      _ => x.de == x.para
          ? '${x.de!.nombre} (su propia cuota)'
          : '${x.de!.nombre} → ${x.para!.nombre}',
    };

String _queFue(Movimiento x) {
  final String tipo = switch (x.tipo) {
    TipoMovimiento.cuota => 'Cuota',
    TipoMovimiento.cobro => 'Cobro',
    TipoMovimiento.ganancia => 'Ganancia',
    TipoMovimiento.pagoEntrePersonas => 'Pago entre personas',
    TipoMovimiento.cuotaCubierta => 'Cuota cubierta',
  };
  return tipo;
}

/// La hoja «Cuadre»: persona, números, pagado, cobrado y lo que debe o se le debe. Los montos van
/// como números (la fila final suma lo que se puede sumar).
List<List<String>> filasDelCuadre(Cuadre c) {
  int suma(int Function(FilaCuadre) f) => c.filas.fold(0, (int a, FilaCuadre x) => a + f(x));
  return <List<String>>[
    <String>['Persona', 'Números', 'Pagado', 'Cobrado', 'Debe', 'Se le debe'],
    for (final FilaCuadre f in c.filas)
      <String>[
        f.miembro.nombre,
        f.numeros,
        celdaNumerica(f.pagado),
        celdaNumerica(f.cobrado),
        celdaNumerica(f.saldo > 0 ? f.saldo : 0),
        celdaNumerica(f.saldo < 0 ? -f.saldo : 0),
      ],
    <String>[
      'Total',
      '',
      celdaNumerica(suma((FilaCuadre f) => f.pagado)),
      celdaNumerica(suma((FilaCuadre f) => f.cobrado)),
      celdaNumerica(suma((FilaCuadre f) => f.saldo > 0 ? f.saldo : 0)),
      celdaNumerica(suma((FilaCuadre f) => f.saldo < 0 ? -f.saldo : 0)),
    ],
  ];
}

/// La hoja «Movimientos»: fecha, entrega, quién, qué, monto, estado y comprobante sí/no. Las cuotas
/// vencidas sin pago salen con el estado «atrasado».
List<List<String>> filasDeMovimientos(Cuadre c) => <List<String>>[
      <String>['Fecha', 'Entrega', 'Quién', 'Qué', 'Monto', 'Estado', 'Comprobante'],
      for (final Movimiento x in c.movimientos)
        <String>[
          _fecha(x.cuando),
          celdaNumerica(x.fecha + 1),
          _quien(x),
          _queFue(x),
          celdaNumerica(x.monto),
          switch (x.estado) {
            EstadoMovimiento.confirmado => 'confirmado',
            EstadoMovimiento.enviado => 'enviado',
            EstadoMovimiento.noLlego => 'no llegó',
          },
          x.comprobante ? 'sí' : 'no',
        ],
      for (final FilaCuadre f in c.filas)
        for (final DeudaDeCuota d in f.deudas)
          if (d.cubierta == null)
            <String>[
              _fecha(d.fecha),
              celdaNumerica(d.entrega + 1),
              '${f.miembro.nombre} → ${d.para.nombre}',
              'Cuota · atrasada',
              celdaNumerica(d.monto),
              'atrasado',
              'no',
            ],
    ];

/// El cuadre para auditar: .xlsx con las hojas «Cuadre» y «Movimientos».
Uint8List cuadreXlsx(Cuadre c) => escribirXlsxHojas(<String, List<List<String>>>{
      'Cuadre': filasDelCuadre(c),
      'Movimientos': filasDeMovimientos(c),
    });
