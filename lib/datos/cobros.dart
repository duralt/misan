part of '../datos.dart';

/* tr() llega por las importaciones de ../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../idioma.dart';
*/

/// Las cuentas de lo que una persona cobra en su turno: lo que cobra, menos su propia cuota
/// de esa fecha (y la ganancia de quien organiza, si el san la tiene), igual a lo que le llega.
class DesgloseCobro {
  const DesgloseCobro({
    required this.turno,
    required this.cuotaPropia,
    required this.ganancia,
    required this.cobraUnidades,
    required this.totalUnidades,
    required this.escala,
    required this.viaOrganizadora,
    required this.organiza,
    required this.moneda,
  });

  final Moneda moneda;

  /// Lo que cobra en esa fecha (solo los números que cobra ese día).
  final int turno;

  /// Su cuota de esa fecha, por TODOS sus números.
  final int cuotaPropia;

  /// La ganancia de quien organiza (0 si no hay, o si quien cobra es quien organiza).
  final int ganancia;

  /// Cuántos números cobra ese día y cuántos lleva en total (en unidades de [escala]).
  final int cobraUnidades;
  final int totalUnidades;
  final int escala;

  /// Si el dinero le llega por quien organiza.
  final bool viaOrganizadora;

  /// Cómo se llama quien organiza (para «Te lo pasa …»).
  final String organiza;

  int get neto => turno - cuotaPropia - ganancia;

  bool get cobraParte => cobraUnidades < totalUnidades;

  String get etiquetaTurno => cobraParte
      ? tr('Tu cobro ({cantidadSola} de tus {cantidadSola2} números)', {'cantidadSola': cantidadSola(cobraUnidades, escala), 'cantidadSola2': cantidadSola(totalUnidades, escala)})
      : tr('Tu cobro');

  String? get notaVia =>
      viaOrganizadora ? tr('Te lo pasa {organiza}{v1}', {'organiza': organiza, 'v1': organiza.endsWith('.') ? '' : '.'}) : null;

  /// Una sola frase para el lector de pantalla.
  String get paraLector {
    final String g =
        ganancia > 0 ? tr('; de ahí, {sinRD} son la comisión de quien organiza', {'sinRD': _sinRD(ganancia)}) : '';
    return tr('Te llegan {sinRD} {palabra}. Los demás te pagan {sinRD2}{g}. '
        '{notaCuotaPropia}{v1}', {'sinRD': _sinRD(neto), 'palabra': moneda.palabra, 'sinRD2': _sinRD(turno - cuotaPropia), 'g': g, 'notaCuotaPropia': notaCuotaPropia, 'v1': ganancia > 0 ? ' $notaGanancia' : ''});
  }

  /// Cómo llega la ganancia a quien organiza (MiSan no mueve dinero).
  static String get notaGanancia => tr('Quien cobra le pasa la comisión a quien organiza.');

  static String _sinRD(int v) => miles(v);
}

/// El desglose de lo que [persona] cobra en la fecha número [fecha] (posición, desde 0), o
/// nulo si ese día no cobra.
DesgloseCobro? desgloseDeCobro(San san, Miembro persona, int fecha) {
  final int cuota = san.cuotaDe(persona);
  final int turno;
  final int cobra;
  if (san.porNumeros) {
    final List<List<Cobro>> todos = san.cobros;
    if (fecha < 0 || fecha >= todos.length) return null;
    Cobro? suyo;
    for (final Cobro c in todos[fecha]) {
      if (c.miembro == persona) suyo = c;
    }
    if (suyo == null) return null;
    cobra = suyo.numeros;
    turno = san.cobroDeUnidades(cobra);
  } else {
    if (fecha < 0 || fecha >= san.turnos.length) return null;
    if (san.turnos[fecha].miembro != persona) return null;
    cobra = 1;
    turno = san.entrega;
  }
  final bool organiza = persona == san.organizadora;
  return DesgloseCobro(
    turno: turno,
    cuotaPropia: san.porNumeros ? cuota : san.cuota,
    ganancia: organiza ? 0 : san.gananciaDe(turno),
    cobraUnidades: cobra,
    totalUnidades: san.porNumeros ? san.numerosDe(persona) : 1,
    escala: san.escala,
    viaOrganizadora: !organiza && san.recibeViaDe(persona) == PagoVia.organizadora,
    organiza: san.organizadora.corto,
    moneda: san.moneda,
  );
}

/// Las cuentas de la próxima fecha de un san de turnos: una sola fuente para Cuotas, Confirmar
/// pagos, Inicio y Pagos. Quien cobra no se paga a sí misma: su fila no cuenta, sea quien sea.
class CuentaDeFecha {
  const CuentaDeFecha({
    required this.bruto,
    required this.cuotaPropia,
    required this.ganancia,
    required this.pagos,
    required this.total,
    required this.confirmado,
    required this.porConfirmar,
    required this.faltan,
  });

  /// Lo que cobra esa fecha quien cobra.
  final int bruto;

  /// La cuota que no se paga a sí misma.
  final int cuotaPropia;

  /// La ganancia de quien organiza (0 si cobra quien organiza).
  final int ganancia;

  /// Cuántos pagos le llegan.
  final int pagos;

  /// Lo que le pagan los demás en total, y de eso lo confirmado, lo por confirmar y lo que falta.
  final int total;
  final int confirmado;
  final int porConfirmar;
  final int faltan;

  /// Lo que le llega a quien cobra, ya sin la ganancia.
  int get neto => bruto - cuotaPropia - ganancia;

  /// Lo confirmado que ya cuenta para [neto]: la ganancia se descuenta de lo primero que llega.
  int get confirmadoNeto => confirmado > ganancia ? confirmado - ganancia : 0;
}

/// Las cuentas de la próxima fecha de [san] a partir de las [cuotas] de cada persona.
CuentaDeFecha cuentaDeFecha(San san, List<CuotaMiembro> cuotas) {
  final Miembro cobra = san.turnoProximo.miembro;
  final List<CuotaMiembro> otros = <CuotaMiembro>[
    for (final CuotaMiembro c in cuotas)
      if (c.miembro != cobra) c,
  ];
  int n(bool Function(EstadoCuota e) f) => otros.where((CuotaMiembro c) => f(c.estado)).length;
  // La cuota propia de quien mira (si no cobra) cuenta como pagada.
  final int conf = n((EstadoCuota e) => e == EstadoCuota.confirmado || e == EstadoCuota.propia);
  final int porConf = n((EstadoCuota e) => e == EstadoCuota.porConfirmar);
  final int total = otros.length * san.cuota;
  final int confirmado = conf * san.cuota;
  final int enCamino = porConf * san.cuota;
  return CuentaDeFecha(
    bruto: san.entrega,
    cuotaPropia: san.cuota,
    ganancia: cobra == san.organizadora ? 0 : san.gananciaDe(san.entrega),
    pagos: otros.length,
    total: total,
    confirmado: confirmado,
    porConfirmar: enCamino,
    faltan: total - confirmado - enCamino,
  );
}

/// El desglose de TU turno en un san «igual» (el de [San.tuNumero]); nulo si no es de turnos.
DesgloseCobro? desgloseTuyo(San san) {
  if (san.porNumeros) return null;
  final int i = san.turnos.indexWhere((Turno t) => t.numero == san.tuNumero);
  return i < 0 ? null : desgloseDeCobro(san, san.turnos[i].miembro, i);
}

/// Una persona y los números que lleva. [recibeVia] es nulo si usa la forma del san.
class Participacion {
  const Participacion(this.miembro, this.numeros, {this.recibeVia});
  final Miembro miembro;
  final int numeros;
  final PagoVia? recibeVia;
}

/// Lo que cobra una persona en una fecha (en números).
class Cobro {
  const Cobro(this.miembro, this.numeros);
  final Miembro miembro;
  final int numeros;
}

/// Cómo está un pago en «Confirmar pagos».
enum EstadoRevision { porRevisar, noLlego, confirmado, propia }

/// La marca provisional de quien revisa: vale solo hasta que confirma al final.
enum MarcaPago { llego, noLlego }

/// Un pago que quien recibe revisa en «Confirmar pagos» (igual para los tres tipos de san).
class PagoRevisable {
  const PagoRevisable({
    required this.de,
    required this.monto,
    required this.estado,
    this.tieneComprobante = true,
    this.cuando = '',
    this.referencia = '',
    this.repetido = false,
    this.usadaEn = '',
    this.pidioOtro = false,
    this.entrega,
    this.etiqueta = '',
  });

  /// La entrega de una cuota atrasada (nula: la en curso) y cómo se nombra
  /// («Cuota del 15 nov · atrasada»).
  final int? entrega;
  final String etiqueta;

  final Miembro de;
  final int monto;
  final EstadoRevision estado;

  /// Si mandó el comprobante de la transferencia.
  final bool tieneComprobante;

  /// «14 dic, 9:41 a. m.».
  final String cuando;

  /// «Ref. 4417».
  final String referencia;

  /// El comprobante ya se había usado en otro pago.
  final bool repetido;

  /// La fecha de la cuota («30 nov») en la que ya se había usado ese comprobante; vacío si no
  /// se sabe.
  final String usadaEn;

  /// Quien recibe ya pidió otro comprobante: el pago sigue por revisar.
  final bool pidioOtro;

  bool get propia => estado == EstadoRevision.propia;

  /// Se puede marcar «llegó» o «no llegó» (todo menos lo ya confirmado y la propia cuota).
  bool get revisable => estado == EstadoRevision.porRevisar || estado == EstadoRevision.noLlego;

  /// Falta revisarlo: no se ha marcado nunca.
  bool get porRevisar => estado == EstadoRevision.porRevisar;
}

/// Cuántas personas distintas le pagan a quien cobra en un san (sin la persona de la sesión,
/// que no se paga a sí misma): no es «números menos uno» cuando alguien lleva varios números.
int pagadoresDe(San san) =>
    <Miembro>{for (final Participacion p in san.participaciones) p.miembro}
        .where((Miembro m) => m != yo)
        .length;

/// Cuánto de lo que te llega en una fecha ya está confirmado.
class AvanceDeCobro {
  const AvanceDeCobro({required this.total, required this.confirmado, required this.moneda});
  final Moneda moneda;
  final int total;
  final int confirmado;

  /// Lo que falta, con lo marcado «No me llegó» incluido.
  int get faltan => total - confirmado;
  bool get completo => faltan <= 0;

  /// «Confirmados RD$8,000 · Faltan RD$10,000».
  String get texto => tr('Confirmados {dinero} · Faltan {dinero2}', {'dinero': moneda.escribe(confirmado), 'dinero2': moneda.escribe(faltan < 0 ? 0 : faltan)});
}

/// Las cuentas de arriba de «Confirmar pagos»: cuántos y cuánto en cada grupo.
class ResumenRevision {
  const ResumenRevision({
    required this.pagos,
    required this.monto,
    required this.confirmados,
    required this.llegaron,
    required this.llegaronMonto,
    required this.noLlegaron,
    required this.nombresNoLlegaron,
    required this.sinRevisar,
  });

  /// Pagos que llegan a quien recibe (sin su propia cuota) y su suma.
  final int pagos;
  final int monto;

  /// Ya confirmados antes (guardados).
  final int confirmados;

  /// Marcados «llegó» y «no llegó» sin confirmar todavía.
  final int llegaron;
  final int llegaronMonto;
  final int noLlegaron;
  final List<String> nombresNoLlegaron;

  /// Los que nunca se han revisado ni marcado.
  final int sinRevisar;

  int get marcados => llegaron + noLlegaron;
}

/// Resumen puro de la lista de [pagos] con las [marcas] provisionales (por [Miembro.clave]).
ResumenRevision resumenDeRevision(List<PagoRevisable> pagos, Map<String, MarcaPago> marcas) {
  int n = 0, monto = 0, conf = 0, llego = 0, llegoMonto = 0, no = 0, sin = 0;
  final List<String> nombres = <String>[];
  for (final PagoRevisable p in pagos) {
    if (p.propia) continue;
    n++;
    monto += p.monto;
    if (p.estado == EstadoRevision.confirmado) {
      conf++;
      continue;
    }
    final MarcaPago? m = marcas[p.de.clave];
    if (m == MarcaPago.llego) {
      llego++;
      llegoMonto += p.monto;
    } else if (m == MarcaPago.noLlego) {
      no++;
      nombres.add(p.de.corto);
    } else if (p.porRevisar) {
      sin++;
    }
  }
  return ResumenRevision(
    pagos: n,
    monto: monto,
    confirmados: conf,
    llegaron: llego,
    llegaronMonto: llegoMonto,
    noLlegaron: no,
    nombresNoLlegaron: nombres,
    sinRevisar: sin,
  );
}

/// Datos de demostración del comprobante de un pago: el [indice]-ésimo de [total] en el san [sanId].
/// Siempre hay al menos uno sin comprobante (el cuarto de cada cuatro, o el último si son pocos).
({bool tiene, String cuando, String referencia}) datosDePagoDemo(
    String sanId, Miembro m, int indice, int total) {
  final int h = m.nombre.codeUnits.fold(0, (int a, int c) => (a * 31 + c) % 100003) + sanId.length;
  final bool sin = total < 4 ? indice == total - 1 : indice % 4 == 3;
  final int dia = 2 + h % 3;
  final int hora = 8 + h % 11;
  final String minutos = (h % 60).toString().padLeft(2, '0');
  final String h12 = '${hora > 12 ? hora - 12 : hora}';
  return (
    tiene: !sin,
    cuando: '$dia ${mesCorto(12)}, $h12:$minutos ${hora >= 12 ? tr('p. m.') : tr('a. m.')}',
    referencia: 'Ref. ${4000 + h % 900}', // idiomas: no
  );
}

/// Una transferencia: [de] le manda [monto] a [para].
class Transferencia {
  const Transferencia(this.de, this.para, this.monto);
  final Miembro de;
  final Miembro para;
  final int monto;
}

/// Null si [total] números se reparten exacto en fechas de [porFecha]; si no, el motivo.
String? errorDeCupo(int total, int porFecha) {
  if (porFecha <= 0 || total % porFecha != 0) {
    return tr('El cupo ({total}) debe repartirse exacto entre {porFecha} números por fecha', {'total': total, 'porFecha': porFecha});
  }
  return null;
}

final Map<String, List<List<Cobro>>> _cacheCobros = <String, List<List<Cobro>>>{};

List<List<Cobro>> _cobrosDe(San san) {
  // La clave incluye todo lo que cambia el reparto.
  final String gente = san.participaciones
      .map((Participacion p) => '${p.miembro.nombre}:${p.numeros}')
      .join(',');
  final String llave =
      '${san.id}|${san.clave}|${san.numerosPorFecha}|${san.valorNumero}|$gente';
  return _cacheCobros.putIfAbsent(
    llave,
    () => repartirCobros(
      gente: san.participaciones,
      fechas: san.nFechas,
      porFecha: san.numerosPorFecha,
      clave: san.clave ?? san.id,
    ),
  );
}

/// Reparte quién cobra en cada fecha. Misma clave, mismo resultado, en cualquier plataforma.
///
/// 1. Se ordenan por nombre y se barajan (Fisher–Yates con xorshift32 de la clave).
/// 2. Se ordenan de forma estable por números, de mayor a menor.
/// 3. Cada persona entra completa en la primera fecha con espacio.
/// 4. Quien no cabe completo no se parte: se queda fuera (véase [quienNoCabe]).
/// 5. Se baraja el orden de las fechas con la misma semilla.
/// Quienes [repartirCobros] deja fuera porque no caben completos en ninguna fecha.
List<Miembro> quienNoCabe({
  required List<Participacion> gente,
  required int fechas,
  required int porFecha,
  required String clave,
}) {
  final Set<Miembro> dentro = <Miembro>{
    for (final List<Cobro> f
        in repartirCobros(gente: gente, fechas: fechas, porFecha: porFecha, clave: clave))
      for (final Cobro c in f) c.miembro,
  };
  return <Miembro>[
    for (final Participacion p in gente)
      if (p.numeros > 0 && !dentro.contains(p.miembro)) p.miembro,
  ];
}

List<List<Cobro>> repartirCobros({
  required List<Participacion> gente,
  required int fechas,
  required int porFecha,
  required String clave,
}) {
  if (fechas <= 0 || porFecha <= 0) return <List<Cobro>>[];
  final _Xorshift32 r = _Xorshift32(semillaDeClave(clave));
  final List<Participacion> lista = List<Participacion>.of(gente)
    ..sort((Participacion a, Participacion b) => a.miembro.nombre.compareTo(b.miembro.nombre));
  for (int i = lista.length - 1; i > 0; i--) {
    final int j = r.siguiente() % (i + 1);
    final Participacion t = lista[i];
    lista[i] = lista[j];
    lista[j] = t;
  }
  // Orden estable por números: el índice desempata (el azar ya decidió entre iguales).
  final List<int> idx = <int>[for (int i = 0; i < lista.length; i++) i]
    ..sort((int a, int b) {
      final int c = lista[b].numeros.compareTo(lista[a].numeros);
      return c != 0 ? c : a.compareTo(b);
    });
  final List<List<Cobro>> bins = <List<Cobro>>[for (int i = 0; i < fechas; i++) <Cobro>[]];
  final List<int> libre = List<int>.filled(fechas, porFecha);
  for (final int i in idx) {
    final Participacion p = lista[i];
    int destino = -1;
    for (int b = 0; b < fechas; b++) {
      if (libre[b] >= p.numeros) {
        destino = b;
        break;
      }
    }
    if (destino >= 0) {
      bins[destino].add(Cobro(p.miembro, p.numeros));
      libre[destino] -= p.numeros;
      continue;
    }
    // No cabe completo en ninguna fecha: no se reparte ni se parte (cada persona cobra en una
    // sola fecha). Quien se queda fuera sale en [quienNoCabe].
  }
  for (int i = bins.length - 1; i > 0; i--) {
    final int j = r.siguiente() % (i + 1);
    final List<Cobro> t = bins[i];
    bins[i] = bins[j];
    bins[j] = t;
  }
  return bins;
}

/// Cómo está un pago de Yokasta.
enum EstadoPagoYo { porPagar, enviado, confirmado, propiaCuentaPagada, propiaLaRecoges }

/// Una cuota de una fecha ya pasada que la persona de la sesión debe (o ya envió y espera que
/// confirmen). Sale del libro: nada se guarda aparte.
class CuotaAtrasadaYo {
  const CuotaAtrasadaYo({
    required this.san,
    required this.entrega,
    required this.fecha,
    required this.para,
    required this.monto,
    required this.enviada,
  });

  final San san;
  final int entrega;
  final DateTime fecha;
  final Miembro para;
  final int monto;

  /// Ya la envió: falta que [para] confirme.
  final bool enviada;

  /// «Cuota del 15 nov · atrasada».
  String get titulo => tr('Cuota del {fechaSinDia} · atrasada', {'fechaSinDia': fechaSinDia(fecha)});
}

/// Un pago de Yokasta en un san: cuándo, cuánto, a quién y cómo va.
class PagoDeYokasta {
  const PagoDeYokasta({
    required this.san,
    required this.fecha,
    required this.monto,
    required this.para,
    required this.estado,
    this.pagoEl,
  });

  final San san;
  final DateTime fecha;
  final int monto;

  /// A quién se le paga (vacío en una cuota propia).
  final String para;
  final EstadoPagoYo estado;

  /// Día en que se pagó, para los ya confirmados («25 nov»).
  final String? pagoEl;
}

/// El desempate de quienes deben o reciben lo mismo: por nombre y, si se llaman igual, por id.
int _porNombreEId(Miembro a, Miembro b) {
  final int c = a.nombre.compareTo(b.nombre);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Quién le paga a quién en una fecha. Todos pagan su cuota; quien cobra se queda la suya.
/// Directo: cada pagador le paga todo a un solo cobrador siempre que se puede ([repartoUnPago]).
/// Quien cobra por la organizadora recibe solo de ella: sus pagadores le pagan a ella.
///
/// [todosVia] fuerza la forma de pago de todos los cobradores (vista previa «a la organizadora»,
/// o «directo» para saber qué le toca pagar a una persona); nulo usa la de cada quien.
List<Transferencia> planDePagos({
  required San san,
  required List<Cobro> cobranEsaFecha,
  PagoVia? todosVia,
}) {
  if (san.errorDeNumeros != null) return <Transferencia>[];
  final Map<Miembro, int> neto = <Miembro, int>{};
  for (final Participacion p in san.participaciones) {
    neto[p.miembro] = -san.cuotaDe(p.miembro);
  }
  for (final Cobro c in cobranEsaFecha) {
    neto[c.miembro] = (neto[c.miembro] ?? 0) + san.cobroDeUnidades(c.numeros);
  }
  final List<MapEntry<Miembro, int>> pagan = neto.entries
      .where((MapEntry<Miembro, int> e) => e.value < 0)
      .map((MapEntry<Miembro, int> e) => MapEntry<Miembro, int>(e.key, -e.value))
      .toList()
    ..sort((MapEntry<Miembro, int> a, MapEntry<Miembro, int> b) {
      final int c = b.value.compareTo(a.value);
      return c != 0 ? c : _porNombreEId(a.key, b.key);
    });
  final List<MapEntry<Miembro, int>> reciben = neto.entries
      .where((MapEntry<Miembro, int> e) => e.value > 0)
      .toList()
    ..sort((MapEntry<Miembro, int> a, MapEntry<Miembro, int> b) {
      final int c = b.value.compareTo(a.value);
      return c != 0 ? c : _porNombreEId(a.key, b.key);
    });
  // Plan directo: cada pagador, un solo pago siempre que cuadre exacto (`repartoUnPago`).
  final List<List<ParteDeReparto>> partes = repartoUnPago(
    <int>[for (final MapEntry<Miembro, int> e in pagan) e.value],
    <int>[for (final MapEntry<Miembro, int> e in reciben) e.value],
  );
  final List<Transferencia> directo = <Transferencia>[
    for (int i = 0; i < pagan.length; i++)
      for (final ParteDeReparto t in partes[i]) Transferencia(pagan[i].key, reciben[t.cobrador].key, t.monto),
  ];

  // Quien cobra por la organizadora: sus pagos pasan por ella.
  final Miembro org = san.organizadora;
  final Set<Miembro> porOrg = <Miembro>{
    for (final MapEntry<Miembro, int> e in reciben)
      if (e.key != org && (todosVia ?? san.recibeViaDe(e.key)) == PagoVia.organizadora) e.key,
  };
  if (porOrg.isEmpty) return directo;
  final List<Transferencia> sale = <Transferencia>[];
  final Map<Miembro, int> haciaOrg = <Miembro, int>{};
  final Map<Miembro, int> deOrg = <Miembro, int>{};
  for (final Transferencia t in directo) {
    if (!porOrg.contains(t.para)) {
      sale.add(t);
      continue;
    }
    // La parte de la propia organizadora va dentro de su transferencia final.
    if (t.de != org) haciaOrg[t.de] = (haciaOrg[t.de] ?? 0) + t.monto;
    deOrg[t.para] = (deOrg[t.para] ?? 0) + t.monto;
  }
  haciaOrg.forEach((Miembro de, int m) => sale.add(Transferencia(de, org, m)));
  deOrg.forEach((Miembro para, int m) => sale.add(Transferencia(org, para, m)));
  return sale;
}

/// El reparto directo de la fecha [indice] (desde 0), en el orden en que se enseña: quien más cobra primero y,
/// dentro, quien más paga. Es lo que sale en la hoja «Quién le paga a quién» y en su pantalla.
List<Transferencia> repartoDeFecha(San san, int indice) {
  if (indice < 0 || indice >= san.cobros.length) return <Transferencia>[];
  final List<Transferencia> plan =
      planDePagos(san: san, cobranEsaFecha: san.cobros[indice], todosVia: PagoVia.directo);
  final Map<Miembro, int> llega = <Miembro, int>{};
  for (final Transferencia t in plan) {
    llega[t.para] = (llega[t.para] ?? 0) + t.monto;
  }
  return plan
    ..sort((Transferencia a, Transferencia b) {
      int c = llega[b.para]!.compareTo(llega[a.para]!);
      if (c == 0) c = _porNombreEId(a.para, b.para);
      if (c == 0) c = b.monto.compareTo(a.monto);
      return c != 0 ? c : _porNombreEId(a.de, b.de);
    });
}

/// Quiénes cobran por la organizadora en [plan]: solo a quienes ella les transfiere y cuyo
/// modo de cobro efectivo es la organizadora (no a quien cobra directo, aunque ella le pague su cuota).
List<Miembro> cobranPorLaOrganizadora(San san, List<Transferencia> plan, {PagoVia? todosVia}) {
  final Miembro org = san.organizadora;
  final List<Miembro> r = <Miembro>[];
  for (final Transferencia x in plan) {
    if (x.de == org &&
        x.para != org &&
        (todosVia ?? san.recibeViaDe(x.para)) == PagoVia.organizadora &&
        !r.contains(x.para)) {
      r.add(x.para);
    }
  }
  return r;
}

/// Lo que pasa por la organizadora: lo que les falta a quienes cobran por ella, menos lo que
/// la propia organizadora aporta a ellos (su cuota, si no la paga a otro directamente).
int pasaPorLaOrganizadora(
  San san,
  List<Transferencia> plan,
  List<Cobro> cobranEsaFecha, {
  PagoVia? todosVia,
}) {
  final Miembro org = san.organizadora;
  final Set<Miembro> por = cobranPorLaOrganizadora(san, plan, todosVia: todosVia).toSet();
  int reenvia = 0;
  int directo = 0;
  for (final Transferencia x in plan) {
    if (x.de != org) continue;
    if (por.contains(x.para)) {
      reenvia += x.monto;
    } else {
      directo += x.monto;
    }
  }
  final int cobroOrg = cobranEsaFecha
      .where((Cobro c) => c.miembro == org)
      .fold(0, (int a, Cobro c) => a + san.cobroDeUnidades(c.numeros));
  final int debe = san.cuotaDe(org) - cobroOrg;
  if (debe <= 0) return reenvia;
  final int aporte = debe - directo;
  return aporte <= 0 ? reenvia : (aporte >= reenvia ? 0 : reenvia - aporte);
}
