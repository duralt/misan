import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

import 'almacen/almacen_base.dart';
import 'excel.dart' show miembroImportado;
import 'idioma.dart';
import 'moneda.dart';
import 'libro.dart'
    show
        EntregaDelSan,
        EstadoMovimiento,
        RegistroPago,
        deudasDe,
        entregasDe,
        fechaActualDe,
        semillaDelLibro,
        transferenciasDeEntrega;
import 'paises.dart';
import 'servidor/modo.dart' show modoReal;
import 'salidas.dart';
import 'sin_terminar.dart' show armadoAJson, armadoDeJson, miembroAJson, miembroDeJson, sinTerminar;

export 'moneda.dart';

enum Rol { administras, participas }

enum EstadoTurno { recibio, proximo, futuro }

enum EstadoCuota { confirmado, porConfirmar, pendiente, atrasado, noLlego, propia }

enum OrdenSan { sorteo, papelitos, acuerdo, rifaCadaEntrega }

/// Cuándo se rifa en «se rifa en cada entrega»: al reunir el dinero (todos le pagan a la
/// organizadora) o unos días antes (cada quien le paga directo al que salió).
enum CuandoRifa { alReunir, diasAntes }

enum PagoFamiliar { pendiente, enviado, confirmado }

enum TipoDocumento { cedula, pasaporte }

/// Cómo se reparten los turnos: una cuota igual para todos, o por números.
enum ModalidadSan { igual, porNumeros }

/// En «por números»: quién decide cuántos números lleva cada quien.
enum AsignaNumeros { organizadora, cadaQuien }

/// A quién se le paga: directo a quien cobra o a la organizadora, que recoge y reparte.
enum PagoVia { directo, organizadora }

enum EstadoCambio { pendiente, aprobado, rechazado }

/// 0.34.1: el día de la semana va COMPLETO («mar» se leía «marzo»). Índice: `weekday % 7` (0 = domingo).
// idiomas: claves
const List<String> _diasSemana = <String>['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
const List<String> _mesesCortos = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];
// idiomas: dentro

/// Los meses cortos que se han escrito, en cualquier idioma, con su número: [fechaDe] los vuelve a leer aunque
/// después se haya cambiado de idioma.
final Map<String, int> _mesesEscritos = <String, int>{
  for (int i = 0; i < _mesesCortos.length; i++) _mesesCortos[i]: i + 1,
};

/// El mes corto (1 a 12) en el idioma en uso: «dic».
String mesCorto(int mes) {
  final String t = tr(_mesesCortos[mes - 1]);
  _mesesEscritos[t] = mes;
  return t;
}

/// Hoy en la maqueta: jueves 3 de diciembre de 2026.
final DateTime hoyMaqueta = DateTime(2026, 12, 3);

/// Hoy para la app: en la maqueta, [hoyMaqueta]; en el modo real, el día de hoy (sin hora).
DateTime get hoy {
  if (!modoReal) return hoyMaqueta;
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

// ---------- La costura entre la maqueta y el modo real ----------

/// En el modo real: si [m] no usa la app en el san [sanId] (lo pone `lib/real/sanes_reales.dart`).
bool Function(String sanId, Miembro m)? sinAppDelServidor;

/// Si [m] no usa la app en [san] («La llevo yo»): en el modo real lo dice el servidor.
/// Mientras [estado] se crea (los sanes de muestra se arman ahí) solo vale la muestra: mirar
/// [estado] en ese momento se llamaría a sí mismo.
bool esSinApp(San san, Miembro m) {
  if (modoReal) return sinAppDelServidor?.call(san.id, m) ?? false;
  if (!_estadoCreado) return EstadoApp._sinAppDeMuestra.contains('${san.id}|${m.clave}');
  return estado.esSinApp(san.id, m);
}

/// La persona de la sesión en el modo real (la pone `lib/real/sanes_reales.dart`).
Miembro? yoDelServidor;

/// Los sanes leídos del servidor, ya armados con el modelo de la maqueta (modo real).
List<San> sanesDelServidor = const <San>[];

/// Mientras no se sabe quién es (antes de leer la persona) en el modo real.
const Miembro _nadie = Miembro('', '', '',
    cuenta: CuentaCobro(banco: '', tipo: '', numero: '', titular: '', documento: ''));

/// Una cuenta vacía: en el modo real las cuentas de cobro no se leen todavía.
const CuentaCobro cuentaVacia = CuentaCobro(banco: '', tipo: '', numero: '', titular: '', documento: '');

/// La persona de la sesión: Yokasta en la maqueta; en el modo real, mi persona.
Miembro get yo => modoReal ? (yoDelServidor ?? _nadie) : Gente.yokasta;

/// DateTime(2026, 12, 5) -> «sábado 5 dic» (el día completo, en minúsculas; el mes sigue abreviado).
String fechaCorta(DateTime d) =>
    '${tr(_diasSemana[d.weekday % 7])} ${d.day} ${mesCorto(d.month)}';

/// Lo mismo con la inicial en mayúscula, para el principio de una línea o de un título: «Sábado 5 dic».
String fechaCortaInicial(DateTime d) {
  final String t = fechaCorta(d);
  return '${t[0].toUpperCase()}${t.substring(1)}';
}

/// DateTime(2026, 12, 5) -> «5 dic» (sin el día de la semana).
String fechaSinDia(DateTime d) => '${d.day} ${mesCorto(d.month)}';

/// «5 dic» -> DateTime. De julio a diciembre es 2026; de enero a junio, 2027.
DateTime fechaDe(String corta) {
  final List<String> partes = corta.trim().split(' ');
  final int dia = int.parse(partes[0]);
  final int mes = _mesesEscritos[partes[1]] ?? 0;
  return DateTime(mes >= 7 ? 2026 : 2027, mes, dia);
}

/// «5 dic» -> «sábado 5 dic».
String fechaConDia(String corta) => fechaCorta(fechaDe(corta));

enum Frecuencia { quincenal, semanal, mensual }

// idiomas: claves
const List<String> _diasLargos = <String>[
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
];
const List<String> _losDias = <String>[
  'los lunes', 'los martes', 'los miércoles', 'los jueves', 'los viernes', 'los sábados', 'los domingos',
];
// idiomas: dentro

/// Cada semana ese día (1 = lunes ... 7 = domingo): «los sábados».
String losDiasDeSemana(int dia) => tr(_losDias[(dia - 1) % 7]);

/// Nombre del día de la semana (1 = lunes ... 7 = domingo): «sábado».
String nombreDiaSemana(int dia) => tr(_diasLargos[(dia - 1) % 7]);

// idiomas: claves
const List<String> _mesesLargos = <String>[
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
  'octubre', 'noviembre', 'diciembre',
];
// idiomas: dentro

/// El mes completo (1 a 12) en el idioma en uso: «diciembre».
String mesLargo(int mes) => tr(_mesesLargos[mes - 1]);

/// DateTime(2026, 12, 3) -> «Jueves 3 de diciembre» (con la inicial en mayúscula).
String fechaLarga(DateTime d) {
  final String dia = nombreDiaSemana(d.weekday);
  final String conInicial = '${dia[0].toUpperCase()}${dia.substring(1)}';
  return tr('{dia} {numero} de {mes}', {'dia': conInicial, 'numero': d.day, 'mes': mesLargo(d.month)});
}

/// «12 de enero» (0.42.0).
String diaDelMesLargo(DateTime d) => tr('{dia} de {mes}', {'dia': d.day, 'mes': mesLargo(d.month)});

// ---------- 0.34.0: fechas a la medida ----------

/// El valor de `frecuencia` de un san con fechas a la medida (las trae la lista, no siguen un calendario).
const String frecuenciaAMedida = 'a_medida';

/// «En 10 fechas a la medida».
String textoEnFechasAMedida(int n) => tr('En {n} fechas a la medida', {'n': n});

/// «10 fechas a la medida».
String textoFechasAMedida(int n) => tr('{n} fechas a la medida', {'n': n});

/// «17 de diciembre».
String diaDeMes(DateTime d) => tr('{dia} de {mes}', {'dia': d.day, 'mes': mesLargo(d.month)});

/// «en cada una de las 10 fechas (la primera, el 17 de diciembre)»: lo que va tras «pagas RD$5,000».
String cadaFechaAMedida(List<DateTime> fechas) => fechas.isEmpty
    ? tr('en cada fecha')
    : tr('en cada una de las {fechas} fechas (la primera, el {diaDeMes})', {'fechas': fechas.length, 'diaDeMes': diaDeMes(fechas.first)});

/// Un pago extra: un día más de pago en un mes (por ejemplo, diciembre con la regalía).
/// Cada extra es una cuota más del mismo monto y un turno más.
class PagoExtra {
  const PagoExtra({required this.mes, required this.dia, this.nombre = ''});

  /// 1 a 12.
  final int mes;

  /// 1 a 31 (si el mes no tiene ese día, se paga el último día del mes).
  final int dia;

  /// Opcional: «Regalía», «Bono», «Doble sueldo».
  final String nombre;
}

/// Días de pago de un san. Quincenal: dos días del mes (por defecto 15 y 30).
/// Semanal: un día de la semana (1 = lunes ... 7 = domingo). Mensual: un día del mes.
class Calendario {
  const Calendario(this.frecuencia, this.dias, {this.extras = const <PagoExtra>[]});

  final Frecuencia frecuencia;
  final List<int> dias;

  /// Meses con pagos extra (se repiten cada año que dure el san).
  final List<PagoExtra> extras;

  /// «12 y 27», «los sábados», «el día 30».
  String get descripcion {
    switch (frecuencia) {
      case Frecuencia.quincenal:
        final List<int> d = List<int>.of(dias)..sort();
        return d.join(tr(' y '));
      case Frecuencia.semanal:
        return losDiasDeSemana(dias.first);
      case Frecuencia.mensual:
        return tr('el día {dias}', {'dias': dias.first});
    }
  }

  /// «quincenal (12 y 27)».
  String get frecuenciaTexto {
    final String f = frecuencia == Frecuencia.quincenal
        ? tr('quincenal')
        : (frecuencia == Frecuencia.semanal ? tr('semanal') : tr('mensual'));
    return '$f ($descripcion)';
  }
}

/// La primera fecha de pago de verdad: la primera que cae en los días del calendario desde [desde]. Es la misma
/// cuenta que usan Armar y el mensaje de la invitación: la tarjeta de invitación la usa para no decir otro día.
DateTime primeraFechaDelCalendario(Calendario c, DateTime desde) => fechasDePago(c, desde, 1).first;

/// «Se paga cada lunes · la primera cuota es el lun 4 ene 2027» (y su forma quincenal y mensual).
String frasePagoDelCalendario(Calendario c, DateTime desde) {
  final (String cuando, DateTime primera) p = partesPagoDelCalendario(c, desde);
  return tr('Se paga {v1} · la primera cuota es el {fechaCorta} {year}', {'v1': p.$1, 'fechaCorta': fechaCorta(p.$2), 'year': p.$2.year});
}

/// Las dos partes de [frasePagoDelCalendario]: «cada mes, el día 17» y la primera fecha de pago.
(String, DateTime) partesPagoDelCalendario(Calendario c, DateTime desde) {
  final DateTime primera = primeraFechaDelCalendario(c, desde);
  final String cuando;
  switch (c.frecuencia) {
    case Frecuencia.semanal:
      cuando = tr('cada {nombreDiaSemana}', {'nombreDiaSemana': nombreDiaSemana(primera.weekday)});
    case Frecuencia.quincenal:
      cuando = tr('cada quincena, el {dias} y el {dias2}', {'dias': c.dias[0], 'dias2': c.dias[1]});
    case Frecuencia.mensual:
      cuando = tr('cada mes, el día {dias}', {'dias': c.dias.first});
  }
  return (cuando, primera);
}

/// La frase de frecuencia con el día sacado de las FECHAS reales del san (no de los días guardados): «semanal (los
/// jueves)» si todas caen el mismo día de la semana; si las fechas no cuadran con los días guardados, solo la
/// frecuencia («semanal»). Sin fechas todavía, como siempre.
String frecuenciaTextoDeFechas(Calendario c, List<DateTime> fechas) {
  if (fechas.isEmpty) return c.frecuenciaTexto;
  final String solo = c.frecuencia == Frecuencia.quincenal
      ? tr('quincenal')
      : (c.frecuencia == Frecuencia.semanal ? tr('semanal') : tr('mensual'));
  bool coincide(DateTime f) {
    final int ultimo = DateTime(f.year, f.month + 1, 0).day;
    bool esDia(int d) => f.day == d || (d > ultimo && f.day == ultimo);
    switch (c.frecuencia) {
      case Frecuencia.semanal:
        return f.weekday == c.dias.first;
      case Frecuencia.quincenal:
        return c.dias.any(esDia);
      case Frecuencia.mensual:
        return esDia(c.dias.first);
    }
  }

  if (c.frecuencia == Frecuencia.semanal) {
    final int d = fechas.first.weekday;
    if (fechas.every((DateTime f) => f.weekday == d)) {
      return '$solo (${losDiasDeSemana(d)})';
    }
    return solo;
  }
  return fechas.every(coincide) ? c.frecuenciaTexto : solo;
}

/// Las próximas [cuantas] fechas de pago desde [desde] (incluido). Si el mes no tiene
/// ese día, se paga el último día del mes.
List<DateTime> fechasDePago(Calendario c, DateTime desde, int cuantas) {
  final List<DateTime> normales = _fechasNormales(c, desde, cuantas);
  if (c.extras.isEmpty || normales.isEmpty) return normales;
  final DateTime ini = DateTime(desde.year, desde.month, desde.day);
  final DateTime fin = normales.last;
  final List<DateTime> todas = List<DateTime>.of(normales);
  for (int y = ini.year; y <= fin.year; y++) {
    for (final PagoExtra e in c.extras) {
      final int ultimo = DateTime(y, e.mes + 1, 0).day;
      final DateTime f = DateTime(y, e.mes, e.dia > ultimo ? ultimo : e.dia);
      if (f.isBefore(ini) || f.isAfter(fin) || todas.contains(f)) continue;
      todas.add(f);
    }
  }
  todas.sort((DateTime a, DateTime b) => a.compareTo(b));
  return todas.take(cuantas).toList();
}

/// Si [d] es un pago extra del calendario: «extra · Regalía» (o solo «extra»).
String? etiquetaExtra(Calendario c, DateTime d) {
  if (c.frecuencia == Frecuencia.semanal) {
    for (final PagoExtra e in c.extras) {
      if (e.mes == d.month && d.day == _diaReal(d.year, e.mes, e.dia)) {
        return e.nombre.isEmpty ? tr('extra') : tr('extra · {nombre}', {'nombre': e.nombre});
      }
    }
    return null;
  }
  // Si coincide con un pago normal, no es extra.
  for (final int n in c.dias) {
    if (d.day == _diaReal(d.year, d.month, n)) return null;
  }
  for (final PagoExtra e in c.extras) {
    if (e.mes == d.month && d.day == _diaReal(d.year, e.mes, e.dia)) {
      return e.nombre.isEmpty ? tr('extra') : tr('extra · {nombre}', {'nombre': e.nombre});
    }
  }
  return null;
}

int _diaReal(int anio, int mes, int dia) {
  final int ultimo = DateTime(anio, mes + 1, 0).day;
  return dia > ultimo ? ultimo : dia;
}

/// Error de validación del calendario, o nulo si está bien.
/// Un extra no puede caer en un día que ya es de pago.
String? validarCalendario(Calendario c) {
  final Set<int> vistos = <int>{};
  for (final PagoExtra e in c.extras) {
    // Se compara en un año que no es bisiesto; el 29 de febrero no importa aquí.
    final int dia = _diaReal(2027, e.mes, e.dia);
    if (c.frecuencia != Frecuencia.semanal) {
      for (final int n in c.dias) {
        if (_diaReal(2027, e.mes, n) == dia) return tr('Ese día ya es de pago');
      }
    }
    if (!vistos.add(e.mes * 100 + dia)) return tr('Ese día ya es de pago');
  }
  return null;
}

List<DateTime> _fechasNormales(Calendario c, DateTime desde, int cuantas) {
  final DateTime ini = DateTime(desde.year, desde.month, desde.day);
  final List<DateTime> r = <DateTime>[];
  if (cuantas <= 0 || c.dias.isEmpty) return r;
  if (c.frecuencia == Frecuencia.semanal) {
    DateTime d = ini;
    while (d.weekday != c.dias.first) {
      d = DateTime(d.year, d.month, d.day + 1);
    }
    while (r.length < cuantas) {
      r.add(d);
      d = DateTime(d.year, d.month, d.day + 7);
    }
    return r;
  }
  final List<int> dias = List<int>.of(c.dias)..sort();
  int y = ini.year;
  int m = ini.month;
  while (r.length < cuantas) {
    final int ultimo = DateTime(y, m + 1, 0).day;
    DateTime? previo;
    for (final int d in dias) {
      final DateTime f = DateTime(y, m, d > ultimo ? ultimo : d);
      if (previo != null && f == previo) continue;
      previo = f;
      if (!f.isBefore(ini) && r.length < cuantas) r.add(f);
    }
    m++;
    if (m > 12) {
      m = 1;
      y++;
    }
  }
  return r;
}

/// «5 meses», «3 meses y medio», «10 semanas».
String duracionDe(Frecuencia f, int participantes) {
  switch (f) {
    case Frecuencia.quincenal:
      final int k = participantes ~/ 2;
      if (participantes.isEven) return tr('{k} meses', {'k': k});
      return k == 1 ? tr('1 mes y medio') : tr('{k} meses y medio', {'k': k});
    case Frecuencia.semanal:
      return tr('{participantes} semanas', {'participantes': participantes});
    case Frecuencia.mensual:
      return tr('{participantes} meses', {'participantes': participantes});
  }
}

/// La regla de la ganancia: solo se pone o cambia mientras no haya nadie dentro (más que quien
/// organiza). La usan [SanNuevo] y la pantalla de Nuevo.
bool puedeCambiarGananciaCon(int dentro) => dentro <= 1;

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
/// La primera letra en mayúscula, para empezar una línea: «cobra el 17 dic» -> «Cobra el 17 dic».
String enMayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// La primera letra en minúscula, para seguir una frase: «De antes de MiSan» -> «de antes de MiSan».
String enMinuscula(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// Agrega el punto final solo si el texto no termina ya en «.» (por ejemplo, «Yokasta R.»).
String conPunto(String s) => s.endsWith('.') ? s : '$s.';

/// «1 día» / «7 días» (singular con uno).
String contarDias(int n) => n == 1 ? tr('1 día') : tr('{n} días', {'n': n});

/// «Atrasada 7 días» (o «Atrasada 1 día»); vacío si la fecha no ha pasado.
String textoAtraso(DateTime fecha, DateTime hoy) {
  final int d = DateTime(hoy.year, hoy.month, hoy.day).difference(DateTime(fecha.year, fecha.month, fecha.day)).inDays;
  return d <= 0 ? '' : tr('Atrasada {contarDias}', {'contarDias': contarDias(d)});
}

// idiomas: fuera
/// Tratamientos y parentescos que no son el nombre: «Doña Tita» no se acorta a «Doña T.».
const Set<String> _tratamientos = <String>{
  'don', 'dona', 'sr', 'sra', 'srta', 'senor', 'senora', 'dr', 'dra', 'lic', 'ing', 'prof', 'tio', 'tia',
  'abuela', 'abuelo', 'mama', 'papa', 'primo', 'prima', 'compadre', 'comadre', //
};

// idiomas: dentro
/// ¿[palabra] es un tratamiento? Sin punto, sin tildes (la ñ cuenta como n) y sin importar mayúsculas.
bool esTratamiento(String palabra) {
  const String con = 'áéíóúüñÁÉÍÓÚÜÑ';
  const String sin = 'aeiouunAEIOUUN';
  final StringBuffer b = StringBuffer();
  for (final int r in palabra.runes) {
    final String c = String.fromCharCode(r);
    final int i = con.indexOf(c);
    b.write(i >= 0 ? sin[i] : c);
  }
  return _tratamientos.contains(b.toString().toLowerCase().replaceAll('.', ''));
}

/// «Alex Duran Alberto» -> «Alex D.» (primer nombre + inicial de la segunda palabra: la misma regla de
/// [inicialesDe]). Con tratamiento: «Doña Tita Pérez» -> «Doña Tita P.»; «Doña Tita» se queda igual.
String nombreCortoDe(String nombre) {
  final List<String> p = nombre.trim().split(RegExp(r'\s+')).where((String x) => x.isNotEmpty).toList();
  if (p.isEmpty) return '';
  if (p.length == 1) return p.first;
  if (esTratamiento(p.first)) {
    if (p.length == 2) return '${p[0]} ${p[1]}';
    return '${p[0]} ${p[1]} ${p[2].substring(0, 1).toUpperCase()}.';
  }
  // 0.34.1: «Luis R. Montero» y «Luis R. Calderon» no pueden quedar los dos como «Luis R.»: con una inicial de
  // segunda palabra, se añade la inicial de la tercera («Luis R. M.», «Luis R. C.»).
  final String segunda = p[1].replaceAll('.', '');
  if (segunda.length == 1 && p.length > 2) {
    return '${p[0]} ${segunda.toUpperCase()}. ${p[2].substring(0, 1).toUpperCase()}.';
  }
  return '${p[0]} ${p[1].substring(0, 1).toUpperCase()}.';
}

/// Espacio duro entre una palabra y su monto: «te llegan RD$925» no se parte entre «llegan» y «RD$925».
String montoPegado(String texto) {
  String r = texto;
  for (final Moneda m in Moneda.values) {
    r = r.replaceAll(' ${m.simbolo}', '\u00A0${m.simbolo}');
  }
  return r;
}

/// Línea 1 de MI cobro en Cobros, según la fecha: «Te toca cobrar el 15 dic», «Hoy cobras» o
/// «Te tocaba cobrar el 3 dic». El monto va aparte, a la derecha. [parte] es «(1 de tus 2 números)»
/// cuando cobra en fechas distintas.
String textoMiTurno({required DateTime fecha, required DateTime hoy, String parte = ''}) {
  final DateTime d = DateTime(fecha.year, fecha.month, fecha.day);
  final DateTime h = DateTime(hoy.year, hoy.month, hoy.day);
  final String p = parte.isEmpty ? '' : ' $parte';
  final String dia = fechaSinDia(d);
  if (d.isAfter(h)) return tr('Te toca cobrar el {dia}{p}', {'dia': dia, 'p': p});
  if (d == h) return tr('Hoy cobras{p}', {'p': p});
  return tr('Te tocaba cobrar el {dia}{p}', {'dia': dia, 'p': p});
}

/// La aclaración tenue de MI cobro: una sola vez, al final.
String get notaCuotaPropia => tr('Tu propia cuota no te la pagas a ti.');

/// Línea 2 de MI cobro: de dónde sale lo que te llega, en positivo. [neto] es lo que te llega y [ganancia]
/// la de quien organiza (0 si no hay). Con [personasQuePagan] y [cuotaCadaUna] exactos: «4 personas te pagan
/// RD$1,000 cada una»; si no: «Los demás te pagan RD$2,000». Con ganancia, una segunda frase.
List<String> textosDeDondeSale({
  required int neto,
  int ganancia = 0,
  int? personasQuePagan,
  int? cuotaCadaUna,
  required Moneda moneda,
}) {
  final int otros = neto + ganancia;
  final bool exacto = personasQuePagan != null &&
      cuotaCadaUna != null &&
      personasQuePagan >= 1 &&
      personasQuePagan * cuotaCadaUna == otros;
  final String uno = exacto
      ? (personasQuePagan == 1
          ? tr('1 persona te paga {dinero}', {'dinero': dinero(cuotaCadaUna, moneda)})
          : tr('{personasQuePagan} personas te pagan {dinero} cada una', {'personasQuePagan': personasQuePagan, 'dinero': dinero(cuotaCadaUna, moneda)}))
      : tr('Los demás te pagan {dinero}', {'dinero': dinero(otros, moneda)});
  return <String>[
    montoPegado(uno),
    if (ganancia > 0) montoPegado(tr('De ahí, {dinero} son la comisión de quien organiza', {'dinero': dinero(ganancia, moneda)})),
  ];
}

/// Línea 3 de MI cobro: cómo va. Todo nulo si todavía no hay nada que decir (fecha futura sin nada, o no se
/// sabe lo recibido).
typedef AvanceDeMiCobro = ({String? principal, String? faltan, String? porConfirmar, double? barra});

AvanceDeMiCobro textosAvanceMiCobro({
  required DateTime fecha,
  required DateTime hoy,
  required int neto,
  int? recibido,
  int? porConfirmar,
  List<(String, int)> faltan = const <(String, int)>[],
  required Moneda moneda,
}) {
  const AvanceDeMiCobro nada = (principal: null, faltan: null, porConfirmar: null, barra: null);
  if (recibido == null) return nada;
  final DateTime d = DateTime(fecha.year, fecha.month, fecha.day);
  final DateTime h = DateTime(hoy.year, hoy.month, hoy.day);
  final int pc = porConfirmar ?? 0;
  if (d.isAfter(h) && recibido == 0 && pc == 0) return nada;
  if (neto > 0 && recibido >= neto) {
    return (principal: montoPegado(tr('Ya te llegó todo: {dinero}', {'dinero': dinero(neto, moneda)})), faltan: null, porConfirmar: null, barra: null);
  }
  String? f;
  if (faltan.isNotEmpty) {
    final List<String> n = <String>[for (final (String, int) x in faltan.take(3)) montoPegado('${x.$1} (${dinero(x.$2, moneda)})')];
    final int mas = faltan.length - n.length;
    f = mas > 0
        ? tr('Faltan: {n} y {mas} más', {'n': n.join(', '), 'mas': mas})
        : (n.length == 1 ? tr('Falta: {n}', {'n': n.first}) : tr('Faltan: {n} y {n2}', {'n': n.sublist(0, n.length - 1).join(', '), 'n2': n.last}));
  }
  return (
    principal: montoPegado(tr('Te han llegado {dinero} de {dinero2}', {'dinero': dinero(recibido, moneda), 'dinero2': dinero(neto, moneda)})),
    faltan: f,
    porConfirmar: pc > 0 ? montoPegado(tr('{dinero} esperan que los confirmes', {'dinero': dinero(pc, moneda)})) : null,
    barra: neto > 0 ? (recibido / neto).clamp(0.0, 1.0) : null,
  );
}

/// «Ana Lucía Féliz» -> «AF».
String inicialesDe(String nombre) {
  final List<String> partes =
      nombre.trim().split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  if (partes.length == 1) return partes.first.substring(0, 1).toUpperCase();
  // Con tratamiento y más de dos palabras, las iniciales son las dos que siguen al tratamiento.
  if (esTratamiento(partes.first) && partes.length >= 3) {
    return (partes[1].substring(0, 1) + partes[2].substring(0, 1)).toUpperCase();
  }
  return (partes[0].substring(0, 1) + partes[1].substring(0, 1)).toUpperCase();
}

/// 00112345673 -> «001-1234567-3».
String cedulaConGuiones(String digitos) {
  if (digitos.length <= 3) return digitos;
  if (digitos.length <= 10) return '${digitos.substring(0, 3)}-${digitos.substring(3)}';
  return '${digitos.substring(0, 3)}-${digitos.substring(3, 10)}-${digitos.substring(10)}';
}

/// Valida la cédula dominicana: 11 dígitos, sin «000» al inicio y dígito verificador.
bool cedulaValida(String texto) {
  final String d = texto.replaceAll('-', '').replaceAll(' ', '');
  if (d.length != 11) return false;
  for (int i = 0; i < d.length; i++) {
    final int u = d.codeUnitAt(i);
    if (u < 48 || u > 57) return false;
  }
  if (d.startsWith('000')) return false;
  int suma = 0;
  for (int i = 0; i < 10; i++) {
    int p = (d.codeUnitAt(i) - 48) * (i % 2 == 0 ? 1 : 2);
    if (p > 9) p -= 9;
    suma += p;
  }
  final int verificador = (10 - suma % 10) % 10;
  return verificador == d.codeUnitAt(10) - 48;
}

/// Cuenta donde cada persona quiere recibir.
class CuentaCobro {
  const CuentaCobro({
    required this.banco,
    required this.tipo,
    required this.numero,
    required this.titular,
    this.tipoDocumento = TipoDocumento.cedula,
    required this.documento,
    this.paisPasaporte,
  });

  final String banco;
  final String tipo;
  final String numero;
  final String titular;
  final TipoDocumento tipoDocumento;

  /// Solo dígitos si es cédula; letras y números en mayúsculas si es pasaporte.
  final String documento;
  final String? paisPasaporte;

  /// «•••• 4417».
  String get enmascarada {
    final String fin = numero.length >= 4 ? numero.substring(numero.length - 4) : numero;
    return '•••• $fin';
  }

  /// «012-345-678-9».
  String get numeroFormateado {
    final StringBuffer b = StringBuffer();
    for (int i = 0; i < numero.length; i++) {
      if (i > 0 && i % 3 == 0) b.write('-');
      b.write(numero[i]);
    }
    return b.toString();
  }

  /// Cédula «001-1234567-3» o el pasaporte tal cual.
  String get documentoFormateado =>
      tipoDocumento == TipoDocumento.cedula ? cedulaConGuiones(documento) : documento;

  /// Cédula «001-•••••••-3» o pasaporte «Pasaporte •••• 4821».
  String get documentoEnmascarado {
    if (tipoDocumento == TipoDocumento.cedula) {
      if (documento.length != 11) return documento;
      return '${documento.substring(0, 3)}-•••••••-${documento.substring(10)}';
    }
    final String fin =
        documento.length >= 4 ? documento.substring(documento.length - 4) : documento;
    return tr('Pasaporte •••• {fin}', {'fin': fin});
  }
}

class Miembro {
  const Miembro(
    this.nombre,
    this.corto,
    this.iniciales, {
    this.aceptoWhatsApp = true,
    this.avatar,
    this.telefono = '',
    required this.cuenta,
    this.id = '',
  });

  /// El identificador propio de la persona en MiSan: no cambia con el nombre ni con el celular.
  /// Vacío solo en personas de antes de 0.16.4, que se reconocen como antes (véase [clave]).
  final String id;
  final String nombre;
  final String corto;
  final String iniciales;
  final bool aceptoWhatsApp;

  /// Internacional, «+18095550141». Los de muestra llevan uno ficticio.
  final String telefono;

  /// Índice (0 a 7) del avatar elegido; null si usa iniciales.
  final int? avatar;
  final CuentaCobro cuenta;

  /// Con qué se reconoce a la persona en el libro: su identificador. Una persona de antes sin
  /// identificador se reconoce por su celular y, si no tiene, por su nombre.
  String get clave => id.isNotEmpty ? id : (telefono.isNotEmpty ? telefono : nombre);
}

class Turno {
  const Turno(this.numero, this.miembro, this.fecha);
  final int numero;
  final Miembro miembro;
  final String fecha;
}

class CuotaMiembro {
  const CuotaMiembro(this.miembro, this.estado, this.detalle, {this.capturaRepetida = false});
  final Miembro miembro;
  final EstadoCuota estado;
  final String detalle;

  /// La captura que envió ya se había usado en otro pago.
  final bool capturaRepetida;
}

class San {
  const San({
    required this.id,
    required this.nombre,
    required this.rol,
    required this.cuota,
    required this.frecuencia,
    required this.numeros,
    required this.ganancia,
    this.gananciaPct = 0,
    required this.entrega,
    required this.fechaCuota,
    required this.proximo,
    required this.tuNumero,
    required this.administradora,
    required this.turnos,
    required this.cuotas,
    required this.gracia,
    required this.orden,
    required this.ordenFecha,
    required this.ordenPor,
    this.clave,
    this.modalidad = ModalidadSan.igual,
    this.pagoVia = PagoVia.directo,
    this.asignaNumeros = AsignaNumeros.organizadora,
    int? valorNumero,
    int? topeNumeros,
    int? numerosPorFecha,
    List<Participacion>? participaciones,
    this.calendario,
    this.primerPago,
    this.cuandoRifa = CuandoRifa.alReunir,
    this.diasAntesRifa = 2,
    this.fechasFijas,
    this.cobrosFijos,
    this.pedidos = const <int, int>{},
    this.escala = 1,
    this.quienOrganiza,
    this.entregadas,
    this.migracion,
    this.migradoHasta,
    this.topePersonas,
    this.sabePersonas = false,
    this.pideFecha = false,
    this.moneda = Moneda.dop,
  })  : _valorNumero = valorNumero,
        _topeNumeros = topeNumeros,
        _numerosPorFecha = numerosPorFecha,
        _participaciones = participaciones;

  /// Dos sanes son el mismo si tienen el mismo id: tras una división aceptada el san cambia de
  /// cifras pero sigue siendo ese san.
  @override
  bool operator ==(Object other) => other is San && other.id == id;

  @override
  int get hashCode => id.hashCode;

  final String id;
  final String nombre;
  final Rol rol;
  final int cuota;

  /// La moneda del san (una sola).
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);
  final String frecuencia;
  final int numeros;

  /// 0 = sin ganancia.
  final int ganancia;

  /// Porcentaje de cada entrega que gana quien organiza (0 a 10). Es lo que vale; [ganancia] ya no
  /// se usa.
  final int gananciaPct;

  /// Tope de personas del san (opcional; solo modo real). Nulo = sin tope.
  final int? topePersonas;

  /// Verdadero si el servidor ya manda `tope_personas` (si no, la app no enseña nada de personas).
  final bool sabePersonas;

  /// Modo real: cada quien puede decir cuándo prefiere cobrar (`sanes.pide_fecha`).
  final bool pideFecha;

  /// La ganancia de quien organiza sobre una entrega de [cobro] pesos (hacia abajo).
  int gananciaDe(int cobro) => cobro * gananciaPct ~/ 100;
  final int entrega;
  final String fechaCuota;
  final int proximo;
  final int tuNumero;
  final String administradora;
  final List<Turno> turnos;
  final List<CuotaMiembro> cuotas;

  /// Días de gracia antes de marcar un atraso.
  final int gracia;
  final OrdenSan orden;
  final String ordenFecha;
  final String ordenPor;

  /// Clave del sorteo en la app (solo si [orden] es sorteo).
  final String? clave;

  // ---------- Modalidad «por números» ----------

  final ModalidadSan modalidad;
  final PagoVia pagoVia;

  /// Quién decidió cuántos números lleva cada quien (no aplica en «igual»).
  final AsignaNumeros asignaNumeros;
  final int? _valorNumero;
  final int? _topeNumeros;
  final int? _numerosPorFecha;
  final List<Participacion>? _participaciones;

  /// Calendario y primer pago (solo «por números»; en «igual» salen de [turnos]).
  final Calendario? calendario;
  final DateTime? primerPago;

  /// Solo si [orden] es `rifaCadaEntrega`.
  final CuandoRifa cuandoRifa;
  final int diasAntesRifa;

  /// Un san traído de Excel con fechas ya puestas: esas fechas y quién cobra en cada una
  /// (sin sorteo). Nulos en los demás.
  final List<DateTime>? fechasFijas;
  final List<List<Cobro>>? cobrosFijos;

  /// Quien pidió «el primero» (0) o «el último» (-1) al traer la lista, por la posición de la
  /// persona en [participaciones] (dos personas con el mismo nombre no se confunden).
  final Map<int, int> pedidos;

  /// Cuántas unidades tiene un número: 1 normalmente; 2 si el san admite medio número (entonces
  /// `numeros`, `numerosPorFecha`, `topeNumeros` y los números de cada quien van en medios).
  final int escala;

  /// Modo real: quién organiza (la misma persona que sale en [participaciones]).
  final Miembro? quienOrganiza;

  /// Modo real: si cada fecha de [fechasFijas] ya se entregó (lo dice el servidor).
  final List<bool>? entregadas;

  /// 0.40.0 (modo real): «pendiente» si el san viene de «Migrar un san» y todavía no empezó; «hecha» si ya se migró; nulo si es un san normal.
  final String? migracion;

  /// 0.41.0 (modo real): hasta qué fecha (n, desde 1) ya se había entregado fuera de MiSan cuando se pasó el san; nulo si no se pasó.
  final int? migradoHasta;

  /// Si es un san por migrar (se empieza con «Migrar san», no con «Empezar el san» de siempre).
  bool get porMigrar => migracion == 'pendiente';

  bool get medios => escala == 2;

  /// Lo que cobran [unidades] en total (exacto: con medios, el valor es par).
  int cobroDeUnidades(int unidades) => unidades * cobroPorNumero ~/ escala;

  /// Lo que le llega a [quien] por un cobro de [cobro]: menos su cuota y, si no organiza, la ganancia.
  int netoDeCobro(int cobro, Miembro quien) =>
      cobro - cuotaDe(quien) - (quien == organizadora ? 0 : gananciaDe(cobro));

  /// Lo que pagan [unidades] por fecha.
  int cuotaDeUnidades(int unidades) => unidades * valorNumero ~/ escala;

  bool get seRifa => orden == OrdenSan.rifaCadaEntrega;

  /// Clave de una rifa: `{CODIGO}-{AAAA-MM-DD}-{cuántos quedaban}-{XXXX}`, p. ej.
  /// BARRIO-2026-12-05-5-Q7KM. El sufijo se saca al azar al rifar: nadie puede adivinar antes quién sale,
  /// pero con la clave completa cualquiera puede comprobar la rifa después.
  String claveDeRifa(DateTime fecha, int quedaban, String sufijo) =>
      '$clave-${fecha.year}-${_dos(fecha.month)}-${_dos(fecha.day)}-$quedaban-$sufijo';

  bool get porNumeros => modalidad == ModalidadSan.porNumeros;

  /// 0.34.0: el san tiene las fechas a la medida (las de [fechasCobro], sin calendario parejo).
  bool get aMedida => frecuencia == frecuenciaAMedida;

  /// En «igual» es la cuota.
  int get valorNumero => _valorNumero ?? cuota;

  /// En «igual» vale 1.
  int get topeNumeros => _topeNumeros ?? 1;

  /// En «igual» vale 1.
  int get numerosPorFecha => _numerosPorFecha ?? 1;

  /// En «igual», cada persona de los turnos vale 1.
  List<Participacion> get participaciones =>
      _participaciones ??
      <Participacion>[for (final Turno t in turnos) Participacion(t.miembro, 1)];

  /// Quienes aparecen cobrando en más de una fecha (un san guardado antes de 0.15.8). Hoy cada
  /// persona cobra en una sola fecha; al abrirlo en /armar pasan a «Sin turno todavía».
  List<Miembro> get personasEnDosFechas {
    final Map<Miembro, int> veces = <Miembro, int>{};
    for (final List<Cobro> f in cobros) {
      for (final Miembro m in <Miembro>{for (final Cobro c in f) c.miembro}) {
        veces[m] = (veces[m] ?? 0) + 1;
      }
    }
    return <Miembro>[
      for (final MapEntry<Miembro, int> e in veces.entries)
        if (e.value > 1) e.key,
    ];
  }

  /// Quienes llevan una cantidad que no es medio ni entera (1½…): se marcan para corregir.
  List<Miembro> get personasConCantidadMala => <Miembro>[
        for (final Participacion p in participaciones)
          if (!cantidadValida(p.numeros, escala)) p.miembro,
      ];

  /// Suma de los números de todos.
  int get totalNumeros => participaciones.fold(0, (int a, Participacion p) => a + p.numeros);

  /// Total de números ÷ números por fecha. Debe dar exacto ([errorDeNumeros]); con error, 0.
  int get nFechas => errorDeNumeros != null ? 0 : totalNumeros ~/ numerosPorFecha;

  /// Null si las cuentas cuadran; si no, el motivo.
  String? get errorDeNumeros => errorDeCupo(totalNumeros, numerosPorFecha);

  /// Lo que cobra un número: valor × fechas.
  int get cobroPorNumero => valorNumero * nFechas;

  /// Lo que paga [m] en cada fecha: sus números × valor.
  int cuotaDe(Miembro m) => cuotaDeUnidades(numerosDe(m));

  /// Lo que cobra [m] en total: sus números × lo que cobra cada número.
  int cobroDe(Miembro m) => cobroDeUnidades(numerosDe(m));

  int numerosDe(Miembro m) {
    for (final Participacion p in participaciones) {
      if (p.miembro == m) return p.numeros;
    }
    return 0;
  }

  /// Cómo cobra [m]: lo suyo, o la forma por defecto del san.
  PagoVia recibeViaDe(Miembro m) {
    for (final Participacion p in participaciones) {
      if (p.miembro == m) return p.recibeVia ?? pagoVia;
    }
    return pagoVia;
  }

  /// Quién organiza este san: tú si lo administras; si no, la persona que dice [administradora].
  Miembro get organizadora {
    if (quienOrganiza != null) return quienOrganiza!;
    if (rol == Rol.administras) return yo;
    for (final Participacion p in participaciones) {
      if (p.miembro.corto == administradora) return p.miembro;
    }
    for (final Turno t in turnos) {
      if (t.miembro.corto == administradora) return t.miembro;
    }
    return yo;
  }

  /// Las fechas de cobro (solo «por números»).
  List<DateTime> get fechasCobro => fechasFijas != null
      ? (nFechas == 0 ? <DateTime>[] : fechasFijas!)
      : (nFechas == 0 ? <DateTime>[] : fechasDePago(calendario!, primerPago!, nFechas));

  /// Lo que gana quien organiza en todo el san y lo que ya lleva (las entregas que ya pasaron).
  /// Nulo si el san no tiene ganancia o no tiene entregas fijas (el que se rifa).
  ({int total, int llevas})? get gananciaDeQuienOrganiza {
    if (gananciaPct == 0 || seRifa) return null;
    int total = 0;
    int llevas = 0;
    if (porNumeros) {
      final List<List<Cobro>> f = cobros;
      for (int i = 0; i < f.length; i++) {
        for (final Cobro c in f[i]) {
          if (c.miembro == organizadora) continue;
          final int g = gananciaDe(cobroDeUnidades(c.numeros));
          total += g;
          if (i < proximaFecha) llevas += g;
        }
      }
    } else {
      for (final Turno t in turnos) {
        if (t.miembro == organizadora) continue;
        final int g = gananciaDe(entrega);
        total += g;
        if (t.numero < proximo) llevas += g;
      }
    }
    return (total: total, llevas: llevas);
  }

  /// «Tu ganancia: RD$9,000 en todo el san · llevas RD$4,000»; nulo si no hay.
  String? get lineaTuGanancia {
    final ({int total, int llevas})? g = gananciaDeQuienOrganiza;
    if (g == null || organizadora != yo || !puedeOrganizar(this)) return null;
    return tr('Tu comisión: {dinero} en todo el san · llevas {dinero2}', {'dinero': dinero(g.total), 'dinero2': dinero(g.llevas)});
  }

  /// Posición de la próxima fecha de cobro (la primera que no pasó), o la última.
  int get proximaFecha {
    final List<DateTime> f = fechasCobro;
    if (f.isEmpty) return 0;
    final DateTime h = hoy;
    for (int i = 0; i < f.length; i++) {
      if (!f[i].isBefore(h)) return i;
    }
    return f.length - 1;
  }

  /// Quién cobra en cada fecha (solo «por números»): sale de [repartirCobros] con la clave.
  /// Con un error de cupo ([errorDeNumeros]), una lista vacía.
  List<List<Cobro>> get cobros => errorDeNumeros != null
      ? <List<Cobro>>[]
      : (cobrosFijos ?? _cobrosDe(this));

  Turno get turnoProximo => turnos.firstWhere((Turno t) => t.numero == proximo);
  Turno get tuTurno => turnos.firstWhere((Turno t) => t.numero == tuNumero);

  String get resumen {
    final String g = gananciaPct == 0 ? tr('sin comisión') : tr('comisión {comisionPct} %', {'comisionPct': gananciaPct});
    return tr('{dinero} {tr} · {numeros} números · {g}', {'dinero': dinero(cuota), 'tr': tr(frecuencia), 'numeros': numeros, 'g': g});
  }

  /// «Próximo: tú recibes el 15 dic» o «Próximo: Carolina M. recibe el sáb 5 dic».
  String get proximoTexto {
    final Turno t = turnoProximo;
    final String f = frecuencia == 'semanal' ? tr('el {fechaConDia}', {'fechaConDia': fechaConDia(t.fecha)}) : tr('el {fecha}', {'fecha': t.fecha});
    return proximo == tuNumero
        ? tr('Próximo: tú recibes {f}', {'f': f})
        : tr('Próximo: {corto} recibe {f}', {'corto': t.miembro.corto, 'f': f});
  }

  EstadoTurno estadoDe(Turno t) {
    if (t.numero < proximo) return EstadoTurno.recibio;
    if (t.numero == proximo) return EstadoTurno.proximo;
    return EstadoTurno.futuro;
  }
}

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

/// Quién le paga a quién en una fecha. Todos pagan su cuota; quien cobra se queda la suya.
/// Directo: los pagadores (de mayor a menor cuota) llenan lo que le falta a cada cobrador.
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
      return c != 0 ? c : a.key.nombre.compareTo(b.key.nombre);
    });
  final List<MapEntry<Miembro, int>> reciben = neto.entries
      .where((MapEntry<Miembro, int> e) => e.value > 0)
      .toList()
    ..sort((MapEntry<Miembro, int> a, MapEntry<Miembro, int> b) {
      final int c = b.value.compareTo(a.value);
      return c != 0 ? c : a.key.nombre.compareTo(b.key.nombre);
    });
  final List<int> falta = <int>[for (final MapEntry<Miembro, int> e in reciben) e.value];

  // Plan directo: reparto voraz.
  final List<Transferencia> directo = <Transferencia>[];
  int k = 0;
  for (final MapEntry<Miembro, int> p in pagan) {
    int resto = p.value;
    while (resto > 0 && k < reciben.length) {
      final int t = resto < falta[k] ? resto : falta[k];
      directo.add(Transferencia(p.key, reciben[k].key, t));
      resto -= t;
      falta[k] -= t;
      if (falta[k] == 0) k++;
    }
  }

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

// ---------- Se rifa en cada entrega ----------

String _dos(int n) => n < 10 ? '0$n' : '$n';

/// Sufijo de 4 caracteres para la clave de una rifa, con `Random.secure()` (sin 0, O, 1 ni I).
String generarSufijo() {
  final Random r = Random.secure();
  return String.fromCharCodes(<int>[
    for (int i = 0; i < 4; i++) _letrasClave.codeUnitAt(r.nextInt(_letrasClave.length)),
  ]);
}

/// Un boleto de la bolsa: uno por cada número que lleva la persona (n de 1 a sus números).
class Boleto {
  const Boleto(this.miembro, this.n);
  final Miembro miembro;
  final int n;

  @override
  bool operator ==(Object otro) => otro is Boleto && otro.miembro == miembro && otro.n == n;

  @override
  int get hashCode => Object.hash(miembro.nombre, n);
}

/// Una rifa ya hecha. No se borra ni se repite: no hay deshacer.
class Rifa {
  const Rifa({
    required this.fecha,
    required this.salieron,
    required this.clave,
    this.conPapelito = false,
    this.anotadaPor,
  });

  final DateTime fecha;
  final List<Boleto> salieron;

  /// Clave de la rifa con la app; vacía si fue con papelito.
  final String clave;
  final bool conPapelito;
  final Miembro? anotadaPor;
}

/// Todos los boletos de un san: uno por cada número de cada participante.
List<Boleto> boletosDe(San san) => <Boleto>[
      for (final Participacion p in san.participaciones)
        for (int n = 1; n <= p.numeros; n++) Boleto(p.miembro, n),
    ];

/// Los boletos que todavía no han salido en las [hechas].
List<Boleto> bolsa(San san, List<Rifa> hechas) {
  final Set<Boleto> salidos = <Boleto>{for (final Rifa r in hechas) ...r.salieron};
  return <Boleto>[for (final Boleto b in boletosDe(san)) if (!salidos.contains(b)) b];
}

/// Saca [cuantos] boletos distintos de la [bolsa]. Misma clave y misma bolsa dan el mismo
/// resultado en cualquier plataforma, sin importar el orden en que venga la bolsa:
/// antes de rifar se ordena por nombre y luego por número.
List<Boleto> rifarEntrega({
  required List<Boleto> bolsa,
  required int cuantos,
  required String clave,
}) {
  final List<Boleto> lista = List<Boleto>.of(bolsa)
    ..sort((Boleto a, Boleto b) {
      final int c = a.miembro.nombre.compareTo(b.miembro.nombre);
      return c != 0 ? c : a.n.compareTo(b.n);
    });
  final int k = cuantos < lista.length ? cuantos : lista.length;
  final _Xorshift32 r = _Xorshift32(semillaDeClave(clave));
  for (int i = 0; i < k; i++) {
    final int j = i + r.siguiente() % (lista.length - i);
    final Boleto t = lista[i];
    lista[i] = lista[j];
    lista[j] = t;
  }
  return lista.sublist(0, k < 0 ? 0 : k);
}

/// Los que cobran en una fecha de rifa, como números por persona.
List<Cobro> cobranDe(List<Boleto> salieron) {
  final List<Cobro> r = <Cobro>[];
  for (final Boleto b in salieron) {
    final int i = r.indexWhere((Cobro c) => c.miembro == b.miembro);
    if (i < 0) {
      r.add(Cobro(b.miembro, 1));
    } else {
      r[i] = Cobro(b.miembro, r[i].numeros + 1);
    }
  }
  return r;
}

/// Rifa al reunir el dinero, antes de rifar: cada quien le transfiere su cuota completa a
/// la organizadora (ella no se transfiere a sí misma).
List<Transferencia> pagosAlReunir(San san) => <Transferencia>[
      for (final Participacion p in san.participaciones)
        if (p.miembro != san.organizadora)
          Transferencia(p.miembro, san.organizadora, san.cuotaDe(p.miembro)),
    ];

/// Rifa al reunir el dinero, después de rifar: la organizadora le entrega a cada ganador su
/// cobro completo (el ganador ya pagó su cuota). Si gana ella, no hay entrega.
List<Transferencia> entregasDeRifa(San san, List<Boleto> salieron) => <Transferencia>[
      for (final Cobro c in cobranDe(salieron))
        if (c.miembro != san.organizadora)
          Transferencia(san.organizadora, c.miembro, san.cobroDeUnidades(c.numeros)),
    ];

/// Rifa unos días antes: el plan de siempre, con los ganadores como los que cobran.
List<Transferencia> pagosDiasAntes(San san, List<Boleto> salieron) =>
    planDePagos(san: san, cobranEsaFecha: cobranDe(salieron), todosVia: PagoVia.directo);

// idiomas: fuera
/// Once personas inventadas que completan el San de Contabilidad (28 participantes).
class GenteConta {
  GenteConta._();

  static const Miembro marisol = Miembro(id: 'g-marisol', 'Marisol Cabrera', 'Marisol C.', 'MC', telefono: '+18095550101',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '4400000000',
          titular: 'Marisol Cabrera', documento: '02134000005'));
  static const Miembro eddy = Miembro(id: 'g-eddy', 'Eddy Núñez', 'Eddy N.', 'EN', telefono: '+18295550102',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '4401234567',
          titular: 'Eddy Núñez', documento: '02234811376'));
  static const Miembro yaneris = Miembro(id: 'g-yaneris', 'Yaneris Polanco', 'Yaneris P.', 'YP', telefono: '+18495550103',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '4402469134',
          titular: 'Yaneris Polanco', documento: '02335622748'));
  static const Miembro wilkin = Miembro(id: 'g-wilkin', 'Wilkin Sosa', 'Wilkin S.', 'WS', telefono: '+18095550104',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '4403703701',
          titular: 'Wilkin Sosa', documento: '02436434118'));
  static const Miembro rosaura = Miembro(id: 'g-rosaura', 'Rosaura Guzmán', 'Rosaura G.', 'RG', telefono: '+18295550105',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '4404938268',
          titular: 'Rosaura Guzmán', documento: '02537245488'));
  static const Miembro esmeralda = Miembro(id: 'g-esmeralda', 'Esmeralda Cruz', 'Esmeralda C.', 'EC', telefono: '+18495550106',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '4406172835',
          titular: 'Esmeralda Cruz', documento: '02638056859'));
  static const Miembro anderson = Miembro(id: 'g-anderson', 'Anderson Vólquez', 'Anderson V.', 'AV', telefono: '+18095550107',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '4407407402',
          titular: 'Anderson Vólquez', documento: '02738868229'));
  static const Miembro katherine = Miembro(id: 'g-katherine', 'Katherine Ventura', 'Katherine V.', 'KV', telefono: '+18295550108',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '4408641969',
          titular: 'Katherine Ventura', documento: '02839679590'));
  static const Miembro domingo = Miembro(id: 'g-domingo', 'Domingo Báez', 'Domingo B.', 'DB', telefono: '+18495550109',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '4409876536',
          titular: 'Domingo Báez', documento: '02940490960'));
  static const Miembro lisbeth = Miembro(id: 'g-lisbeth', 'Lisbeth Ortiz', 'Lisbeth O.', 'LO', telefono: '+18095550110',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '4411111103',
          titular: 'Lisbeth Ortiz', documento: '02104130238'));
  static const Miembro johan = Miembro(id: 'g-johan', 'Johan Tejeda', 'Johan T.', 'JT', telefono: '+18295550111',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '4412345670',
          titular: 'Johan Tejeda', documento: '02114211374'));

  static const List<Miembro> todos = <Miembro>[marisol, eddy, yaneris, wilkin, rosaura, esmeralda, anderson, katherine, domingo, lisbeth, johan];
}

class Gente {
  Gente._();

  /// Todas las personas de muestra.
  static const List<Miembro> todos = <Miembro>[
    ana, ramon, massiel, pedro, wanda, junior, yokasta, yudelka, franklin, dario,
    altagracia, rafael, carolina, luis, mildred, nena, kelvin,
  ];

  static const Miembro ana = Miembro(id: 'g-ana', 'Ana Lucía Féliz', 'Ana Lucía F.', 'AF', telefono: '+18495550112',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7701234561',
          titular: 'Ana Lucía Féliz', documento: '00100000017'));
  static const Miembro ramon = Miembro(id: 'g-ramon', 'Ramón Peña', 'Ramón P.', 'RP', telefono: '+18095550113', avatar: 0,
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9602345672',
          titular: 'Ramón Peña', documento: '00200112233'));
  static const Miembro massiel = Miembro(id: 'g-massiel', 'Massiel Ureña', 'Massiel U.', 'MU', telefono: '+18295550114', avatar: 3,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Corriente', numero: '0345678904',
          titular: 'Massiel Ureña', documento: '00300987617'));
  static const Miembro pedro = Miembro(id: 'g-pedro', 'Pedro Almonte', 'Pedro A.', 'PA', telefono: '+18495550115', avatar: 2,
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1045678123',
          titular: 'Pedro Almonte', documento: '00400334421'));
  static const Miembro wanda = Miembro(id: 'g-wanda', 'Wanda Encarnación', 'Wanda E.', 'WE', telefono: '+18095550116',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3301298745',
          titular: 'Wanda Encarnación', documento: '00500110093'));
  static const Miembro junior = Miembro(id: 'g-junior', 'Junior Matos', 'Junior M.', 'JM', telefono: '+18295550117',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5501234098',
          titular: 'Junior Matos', documento: '00600221139'));
  static const Miembro yokasta = Miembro(id: 'g-yokasta', 'Yokasta Rodríguez', 'Yokasta R.', 'YR', telefono: '+18495550118',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '2001234417',
          titular: 'Yokasta Rodríguez', documento: '00112345673'));
  static const Miembro yudelka = Miembro(id: 'g-yudelka', 'Yudelka Batista', 'Yudelka B.', 'YB', telefono: '+18095550119',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7809876540',
          titular: 'Yudelka Batista', documento: '00700445513'));
  static const Miembro franklin = Miembro(id: 'g-franklin', 'Franklin Tavárez', 'Franklin T.', 'FT', telefono: '+18295550120',
      aceptoWhatsApp: false,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0456789012',
          titular: 'Franklin Tavárez', documento: '00800556672'));
  static const Miembro dario = Miembro(id: 'g-dario', 'Darío Santana', 'Darío S.', 'DS', telefono: '+18495550121',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9608765431',
          titular: 'Darío Santana', documento: '00900667783'));

  static const Miembro altagracia = Miembro(id: 'g-altagracia', 'Altagracia Rodríguez', 'Altagracia R.', 'AR', telefono: '+18095550122',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7703456789',
          titular: 'Altagracia Rodríguez', documento: '01000778892'));
  static const Miembro rafael = Miembro(id: 'g-rafael', 'Rafael Rodríguez', 'Rafael R.', 'RR', telefono: '+18295550123',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9604567801',
          titular: 'Rafael Rodríguez', documento: '01100455219'));
  static const Miembro carolina = Miembro(id: 'g-carolina', 'Carolina Mejía', 'Carolina M.', 'CM', telefono: '+18495550124',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0123456789',
          titular: 'Carolina Mejía', documento: '00198765430'));
  static const Miembro luis = Miembro(id: 'g-luis', 'Luis Rodríguez', 'Luis R.', 'LR', telefono: '+18095550125',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1046789012',
          titular: 'Luis Rodríguez', documento: '01200788345'));
  static const Miembro mildred = Miembro(id: 'g-mildred', 'Mildred Peña', 'Mildred P.', 'MP', telefono: '+18295550126',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5502345671',
          titular: 'Mildred Peña', documento: '01300566799'));
  static const Miembro nena = Miembro(id: 'g-nena', 'Nena Rodríguez', 'Nena R.', 'NR', telefono: '+18495550127',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3302987651',
          titular: 'Nena Rodríguez', documento: '01400912455'));
  static const Miembro kelvin = Miembro(id: 'g-kelvin', 'Kelvin Mejía', 'Kelvin M.', 'KM', telefono: '+18095550128',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7805678123',
          titular: 'Kelvin Mejía', documento: '01500337686'));
}

const San oficina = San(
  id: 'oficina',
  nombre: 'San de la oficina',
  rol: Rol.administras,
  cuota: 2000,
  frecuencia: 'quincenal',
  numeros: 10,
  ganancia: 0,
  entrega: 20000,
  fechaCuota: '15 dic',
  proximo: 6,
  tuNumero: 6,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '2 sep',
  ordenPor: 'Yokasta R.',
  clave: 'KLK6-PSJY',
  turnos: <Turno>[
    Turno(1, Gente.ana, '30 sep'),
    Turno(2, Gente.ramon, '15 oct'),
    Turno(3, Gente.massiel, '30 oct'),
    Turno(4, Gente.pedro, '15 nov'),
    Turno(5, Gente.wanda, '30 nov'),
    Turno(6, Gente.yokasta, '15 dic'),
    Turno(7, Gente.junior, '30 dic'),
    Turno(8, Gente.yudelka, '15 ene'),
    Turno(9, Gente.franklin, '30 ene'),
    Turno(10, Gente.dario, '15 feb'),
  ],
  cuotas: <CuotaMiembro>[
    CuotaMiembro(Gente.yokasta, EstadoCuota.propia, 'Tu propia cuota · cuenta como pagada'),
    CuotaMiembro(Gente.ana, EstadoCuota.confirmado, 'Confirmado el 1 dic'),
    CuotaMiembro(Gente.ramon, EstadoCuota.confirmado, 'Confirmado el 2 dic'),
    CuotaMiembro(Gente.massiel, EstadoCuota.confirmado, 'Confirmado el 2 dic'),
    CuotaMiembro(Gente.pedro, EstadoCuota.confirmado, 'Confirmado el 3 dic'),
    CuotaMiembro(Gente.wanda, EstadoCuota.porConfirmar, 'Envió hoy, 9:40 a. m.'),
    CuotaMiembro(Gente.junior, EstadoCuota.porConfirmar, 'Envió el 2 dic', capturaRepetida: true),
    CuotaMiembro(Gente.yudelka, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.franklin, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.dario, EstadoCuota.atrasado, 'Debe la del 30 nov y la del 15 dic'),
  ],
);

const San familiar = San(
  id: 'familiar',
  nombre: 'San familiar',
  rol: Rol.participas,
  cuota: 500,
  frecuencia: 'semanal',
  numeros: 8,
  ganancia: 0,
  entrega: 4000,
  fechaCuota: '5 dic',
  proximo: 3,
  tuNumero: 8,
  administradora: 'Altagracia R.',
  gracia: 0,
  orden: OrdenSan.papelitos,
  ordenFecha: '14 nov',
  ordenPor: 'Altagracia R.',
  turnos: <Turno>[
    Turno(1, Gente.altagracia, '21 nov'),
    Turno(2, Gente.rafael, '28 nov'),
    Turno(3, Gente.carolina, '5 dic'),
    Turno(4, Gente.luis, '12 dic'),
    Turno(5, Gente.mildred, '19 dic'),
    Turno(6, Gente.nena, '26 dic'),
    Turno(7, Gente.kelvin, '2 ene'),
    Turno(8, Gente.yokasta, '9 ene'),
  ],
  cuotas: <CuotaMiembro>[],
);

/// Las 28 personas del San de Contabilidad y los números que lleva cada una (100 en total).
/// Junior M. prefiere cobrar a través de la organizadora.
const List<Participacion> _gentContabilidad = <Participacion>[
  Participacion(Gente.ana, 4),
  Participacion(Gente.ramon, 2),
  Participacion(Gente.altagracia, 1),
  Participacion(Gente.massiel, 5),
  Participacion(Gente.pedro, 4),
  Participacion(Gente.wanda, 1),
  Participacion(Gente.junior, 6, recibeVia: PagoVia.organizadora),
  Participacion(Gente.yudelka, 5),
  Participacion(Gente.franklin, 5),
  Participacion(Gente.yokasta, 4),
  Participacion(Gente.dario, 3),
  Participacion(Gente.rafael, 5),
  Participacion(Gente.carolina, 4),
  Participacion(Gente.luis, 2),
  Participacion(Gente.mildred, 5),
  Participacion(Gente.nena, 6),
  Participacion(Gente.kelvin, 1),
  Participacion(GenteConta.marisol, 3),
  Participacion(GenteConta.eddy, 4),
  Participacion(GenteConta.yaneris, 2),
  Participacion(GenteConta.wilkin, 4),
  Participacion(GenteConta.rosaura, 6),
  Participacion(GenteConta.esmeralda, 2),
  Participacion(GenteConta.anderson, 2),
  Participacion(GenteConta.katherine, 3),
  Participacion(GenteConta.domingo, 3),
  Participacion(GenteConta.lisbeth, 5),
  Participacion(GenteConta.johan, 3),
];

/// San de muestra «por números»: Yokasta lo organiza y lleva 4 números. Quién cobra en cada
/// fecha sale de [Armado.acomodar] con la clave de la demostración; no se escribe a mano.
/// El San de Contabilidad se sortea con el MISMO algoritmo con que se comprueba: su reparto es lo
/// que da [Armado.acomodar] sobre la lista que entró y su clave. Si con la clave de la demostración
/// alguien se queda sin fecha, se toma la primera clave que deja a todos con fecha.
San _sortear(San base) {
  final Armado lista = armadoInicial(base, sinFechas: true);
  for (int i = 0; i < 200; i++) {
    final String clave = i == 0 ? base.clave! : 'CONT-${2026 + i}';
    final Armado re = lista.acomodar(semilla: clave).armado;
    if (re.personasSinFecha == 0) {
      return sanArmado(base, re, fechaCuota: base.fechaCuota, clave: clave);
    }
  }
  return base;
}

final San _contabilidadBase = _sortear(_contabilidadSinSortear);

/// La lista del sorteo del San de Contabilidad, tal como entró (la guarda su sorteo).
final Armado _listaDeContabilidad = armadoInicial(_contabilidadSinSortear, sinFechas: true);

final San _contabilidadSinSortear = San(
  id: 'contabilidad',
  nombre: 'San de Contabilidad',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'mensual',
  numeros: 100,
  ganancia: 0,
  entrega: 100000,
  fechaCuota: '27 dic',
  proximo: 2,
  tuNumero: 0,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '2 nov',
  ordenPor: 'Yokasta R.',
  clave: 'CONTA-2026-1369',
  turnos: <Turno>[],
  cuotas: <CuotaMiembro>[],
  modalidad: ModalidadSan.porNumeros,
  pagoVia: PagoVia.directo,
  valorNumero: 1000,
  topeNumeros: 6,
  numerosPorFecha: 10,
  participaciones: _gentContabilidad,
  calendario: const Calendario(Frecuencia.mensual, <int>[27]),
  primerPago: DateTime(2026, 11, 27),
);

// idiomas: dentro

// ---------- Cuadrar el cupo (sugerencias) ----------

/// Formas de completar lo que queda del cupo: cada una es una lista de grupos
/// (personas, números cada una), de mayor a menor. Hasta 3, sin repetir.
List<List<(int, int)>> sugerenciasCupo(int quedan, int tope, [int escala = 1]) {
  if (quedan <= 0 || tope <= 0) return <List<(int, int)>>[];
  final List<List<(int, int)>> candidatas = <List<(int, int)>>[];
  final int tamano = quedan < tope ? quedan : tope;
  // 1. Uniformes.
  for (int s = tamano; s >= 2; s--) {
    if (quedan % s == 0) candidatas.add(<(int, int)>[(quedan ~/ s, s)]);
  }
  // 2. Voraz: todos con el tope y uno con lo que sobra.
  final int q = quedan ~/ tope;
  final int r = quedan % tope;
  if (q > 0 && r > 0) candidatas.add(<(int, int)>[(q, tope), (1, r)]);
  // 3. Parejo en k personas y 4. en k + 1.
  final int k = (quedan + tope - 1) ~/ tope;
  for (final int personas in <int>[k, k + 1]) {
    if (personas > quedan) continue;
    final int base = quedan ~/ personas;
    final int extra = quedan % personas;
    candidatas.add(<(int, int)>[
      if (extra > 0) (extra, base + 1),
      if (personas - extra > 0) (personas - extra, base),
    ]);
  }
  final List<List<(int, int)>> unicas = <List<(int, int)>>[];
  final Set<String> vistas = <String>{};
  for (final List<(int, int)> c in candidatas) {
    // Con medios, nadie lleva 1½ ni 2½: cada grupo es de medio número o de enteros.
    if (c.any(((int, int) g) => !cantidadValida(g.$2, escala))) continue;
    if (vistas.add(textoSugerencia(c))) unicas.add(c);
    if (unicas.length == 3) break;
  }
  return unicas;
}

/// «4 personas de 5» («1 persona de 5») con un grupo; «2 de 5 y 1 de 3» con dos. Con [escala] 2 las
/// cantidades van en medios: «1 persona de 1½», «1 de 1 y 1 de medio».
String textoSugerencia(List<(int, int)> grupos, [int escala = 1]) {
  String cant(int u) => escala == 2 && u == 1 ? tr('medio') : cantidadSola(u, escala);
  if (grupos.length == 1) {
    final (int personas, int numeros) = grupos.first;
    return tr('{personas} {v1} de {cant}', {'personas': personas, 'v1': personas == 1 ? tr('persona') : tr('personas'), 'cant': cant(numeros)});
  }
  return grupos.map(((int, int) g) => tr('{v1} de {cant}', {'v1': g.$1, 'cant': cant(g.$2)})).join(tr(' y '));
}

/// Cómo van las fechas con [asignados] números: «8 llenas · a la 9.ª le faltan 3 · 1 vacía».
String resumenFilas(int asignados, int porFecha, int fechas) {
  if (porFecha <= 0 || fechas <= 0) return '';
  if (asignados <= 0) return tr('Las {fechas} vacías', {'fechas': fechas});
  if (asignados >= porFecha * fechas) return tr('Las {fechas} llenas', {'fechas': fechas});
  final int llenas = asignados ~/ porFecha;
  final int resto = asignados % porFecha;
  final int vacias = fechas - llenas - (resto > 0 ? 1 : 0);
  return <String>[
    if (llenas > 0) '$llenas ${llenas == 1 ? tr('llena') : tr('llenas')}',
    if (resto > 0) tr('a la {v1}.ª le faltan {v2}', {'v1': llenas + 1, 'v2': porFecha - resto}),
    if (vacias > 0) '$vacias ${vacias == 1 ? tr('vacía') : tr('vacías')}',
  ].join(' · ');
}

// ---------- Cómo se escriben las cantidades (0.12) ----------

/// La parte entera y si lleva medio de [unidades] (con [escala] 2, cada unidad es medio número).
(int, bool) _partesDe(int unidades, int escala) =>
    escala == 2 ? (unidades ~/ 2, unidades.isOdd) : (unidades, false);

/// «1», «1½», «2» (y «½»): el número solo, sin la palabra.
String cantidadSola(int unidades, [int escala = 1]) {
  final (int e, bool medio) = _partesDe(unidades, escala);
  if (!medio) return '$e';
  return e == 0 ? '½' : '$e½';
}

/// Lo mismo que [cantidadSola]: la forma corta para líneas compactas, contadores y casillas.
String cantidadCorta(int unidades, [int escala = 1]) => cantidadSola(unidades, escala);

/// «medio número», «1 número», «1½ números», «2 números».
/// «1 fecha», «2 fechas»: [n] con la palabra en singular o plural.
String contar(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

String cantidadTexto(int unidades, [int escala = 1]) {
  final (int e, bool medio) = _partesDe(unidades, escala);
  if (medio && e == 0) return tr('medio número');
  if (!medio && e == 1) return tr('1 número');
  return tr('{cantidadSola} números', {'cantidadSola': cantidadSola(unidades, escala)});
}

/// Lo que dice el aviso cuando una cantidad no es medio ni entera.
String get textoMediosOEnteros => tr(mediosOEnterosEnEspanol);

/// Lo mismo sin traducir, para [ErrorDeServidor] (que traduce al mostrar).
const String mediosOEnterosEnEspanol = 'Los números van de medio o enteros: ½, 1, 2, 3…'; // idiomas: clave

/// Una persona lleva medio número o números enteros (½, 1, 2, 3…), nunca 1½ ni 2½. Con
/// [escala] 2 (todo en mitades) eso es 1 unidad, o un número par de unidades.
bool cantidadValida(int unidades, [int escala = 1]) =>
    unidades >= 0 && (escala != 2 || unidades <= 1 || unidades.isEven);

/// Si [unidades] no es válida (1½, 2½…), la cantidad válida de abajo; si lo es, la misma.
int ajustarCantidad(int unidades, [int escala = 1]) =>
    cantidadValida(unidades, escala) ? unidades : unidades - 1;

/// El siguiente paso de un control de cantidad: ½ → 1 → 2 → 3… (con escala 2, de 1 a 2 y
/// luego de 2 en 2 mitades). Con escala 1, de 1 en 1.
int siguienteCantidad(int unidades, [int escala = 1]) {
  if (escala != 2) return unidades + 1;
  if (unidades <= 0) return 1;
  if (unidades == 1) return 2;
  return ajustarCantidad(unidades, 2) + 2;
}

/// El paso de abajo: 3 → 2 → 1 → ½ (con escala 2, de 2 en 2 mitades, de 2 a 1).
int anteriorCantidad(int unidades, [int escala = 1]) {
  if (escala != 2) return unidades - 1;
  if (unidades <= 1) return 0;
  if (unidades == 2) return 1;
  // 3 (1½, que no vale) baja a 2; de 4 en adelante, de 2 en 2.
  return unidades.isOdd ? unidades - 1 : unidades - 2;
}

/// Para lector de pantalla: «medio», «uno y medio», «dos», «2 y medio».
String cantidadParaLector(int unidades, [int escala = 1]) {
  final (int e, bool medio) = _partesDe(unidades, escala);
  if (!medio) return '$e';
  if (e == 0) return tr('medio');
  return e == 1 ? tr('uno y medio') : tr('{e} y medio', {'e': e});
}

// ---------- Armar el san (0.10): números y fechas a mano ----------

/// Cada cosa que puede faltar para terminar de armar un san (ver [Armado.razonesConTipo]).
enum TipoRazon { cantidad, tope, fechaPasada, porRepartir, sinFecha, fechaIncompleta, porAceptar, telefonos }

/// Una persona del san que se arma: su contacto. Puede tener más de un puesto.
class PersonaArmada {
  const PersonaArmada(this.id, this.miembro, {this.excepcion = false, this.sinApp = false, this.filaId});

  /// Conectado: la fila de esa persona en el servidor (con enlace o ya aceptada); nulo si todavía no existe allá.
  final String? filaId;

  final String id;
  final Miembro miembro;

  /// Verdadero si quien organiza le dejó llevar más del máximo por persona («Con excepción»).
  final bool excepcion;

  /// «La llevo yo»: no usa la app; quien organiza anota por ella.
  final bool sinApp;

  String get nombre => miembro.nombre;

  /// Puede ir vacío.
  String get telefono => miembro.telefono;

  PersonaArmada copiar({Miembro? miembro, bool? excepcion, bool? sinApp, String? filaId}) => PersonaArmada(
      id, miembro ?? this.miembro,
      excepcion: excepcion ?? this.excepcion, sinApp: sinApp ?? this.sinApp, filaId: filaId ?? this.filaId);
}

/// Un puesto: una persona cobrando [numeros] en la fecha número [fecha] (posición en
/// [Armado.fechas], desde 0), o sin fecha todavía si [fecha] es nulo.
class Puesto {
  const Puesto(this.personaId, this.numeros, [this.fecha, this.pedido = false, this.eligio = false]);

  final String personaId;
  final int numeros;
  final int? fecha;

  /// Verdadero si quien organiza le puso ese turno a mano («Turno pedido»); quien llega por
  /// «Acomodar» no lo lleva.
  final bool pedido;

  /// Verdadero si la persona eligió esta fecha por el enlace y quien organiza la aceptó
  /// («Eligió este turno»). No es lo mismo que [pedido].
  final bool eligio;

  /// «Eligió este turno» y «Turno pedido» nunca van juntas: si quien organiza mueve a mano a
  /// alguien que había elegido, queda «Turno pedido».
  Puesto copiar({int? numeros, int? fecha, bool sinFecha = false, bool? pedido}) {
    final bool nuevoPedido = sinFecha ? false : (pedido ?? this.pedido);
    return Puesto(personaId, numeros ?? this.numeros, sinFecha ? null : (fecha ?? this.fecha),
        nuevoPedido, sinFecha || nuevoPedido ? false : eligio);
  }
}

/// Lo que alguien pidió por el enlace y quien organiza todavía no aceptó. Mientras tanto aparta
/// [cantidad] (en las unidades del [Armado]) en [fecha], o en el total si [fecha] es nulo
/// («que se lo rifen»).
class PedidoEleccion {
  const PedidoEleccion(this.id, this.miembro, this.cantidad, [this.fecha]);

  final String id;
  final Miembro miembro;
  final int cantidad;
  final int? fecha;

  String get nombre => miembro.nombre;
  String get telefono => miembro.telefono;
}

/// Lo que se puede elegir por el enlace de un san ajeno: hasta cuándo y, de las fechas abiertas
/// (posición en [SanNuevo.fechas]), cuántas unidades caben todavía en cada una.
class EleccionAbierta {
  const EleccionAbierta({
    required this.hasta,
    required this.caben,
    this.porAceptar = const <PedidoEleccion>[],
  });

  /// La elección tal como la ve quien recibe el enlace, calculada del armado de quien organiza:
  /// las fechas abiertas con lo que cabe en cada una y los pedidos que todavía no aceptó.
  /// Nula si la elección no está abierta.
  static EleccionAbierta? deArmado(Armado a) {
    final DateTime? hasta = a.eligenHasta;
    if (hasta == null) return null;
    return EleccionAbierta(
      hasta: hasta,
      caben: <int, int>{
        for (final int f in a.abiertas)
          if (f >= 0 && f < a.fechas.length && a.faltanEn(f) > 0) f: a.faltanEn(f),
      },
      porAceptar: a.porAceptar,
    );
  }

  /// Los pedidos que quien organiza todavía no aceptó: apartan su lugar.
  final List<PedidoEleccion> porAceptar;

  /// Lo apartado por esos pedidos (en las unidades del san): no cuenta como lo que queda. No es
  /// [SanNuevo.apartados], que son los números que quien organiza le apartó a una persona.
  int get apartadosPorPedidos => apartadoDe(porAceptar);

  final DateTime hasta;
  final Map<int, int> caben;
}

/// Cuántas unidades apartan los [pedidos] que quien organiza todavía no aceptó.
int apartadoDe(Iterable<PedidoEleccion> pedidos) =>
    pedidos.fold(0, (int a, PedidoEleccion p) => a + p.cantidad);

/// Lo que pidió quien recibió el enlace: cuántas unidades y qué fecha (nula: «que me lo rifen»).
class PedidoPropio {
  const PedidoPropio(this.unidades, this.fecha, {this.aceptado = false, this.puesto});

  final int unidades;
  final int? fecha;

  /// Verdadero cuando quien organiza lo aceptó.
  final bool aceptado;

  /// El puesto real que quedó al aceptarlo (nulo mientras no lo aceptan).
  final PuestoPropio? puesto;
}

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

/// La fecha en que quedó quien pidió, y si fue por sorteo o por lo que pidió.
class PuestoPropio {
  const PuestoPropio(this.fecha, {required this.porSorteo});

  /// Posición en las fechas del san.
  final int fecha;
  final bool porSorteo;
}

/// Lo que dejó «Cerrar la elección»: si cerró, a cuántas personas sorteó y el acomodo.
class CierreEleccion {
  const CierreEleccion(this.armado, this.cerro, this.pendientes, this.sorteadas, this.acomodo);

  final Armado armado;
  final bool cerro;

  /// Pedidos por aceptar que impidieron cerrar.
  final int pendientes;

  /// Personas que no tenían turno y salieron en el sorteo.
  final int sorteadas;
  final ResultadoAcomodo? acomodo;
}

/// Lo que dejó el acomodo: el armado nuevo, a cuántos turnos colocó y a quiénes no les cupo.
/// Quien lleva más números de los que cobra una fecha va en turnos de [Armado.porFecha] (0.33.0).
class ResultadoAcomodo {
  const ResultadoAcomodo(this.armado, this.colocados, this.sinLugar,
      {this.semilla = '', this.agotado = false, this.movidos = const <PersonaArmada>[]});

  final Armado armado;

  /// Cuántos puestos sin fecha quedaron con fecha.
  final int colocados;

  /// Quienes se quedaron sin fecha porque sus números no caben juntos en ninguna.
  final List<PersonaArmada> sinLugar;

  /// Quienes ya tenían fecha (sin «Turno pedido» ni «Eligió este turno») y se movieron para abrir sitio.
  final List<PersonaArmada> movidos;

  /// La clave con la que se sorteó a quienes no pidieron fecha.
  final String semilla;

  /// Verdadero si se acabó el tope de pasos antes de terminar la búsqueda.
  final bool agotado;
}

/// Lo que dice el aviso cuando la misma persona sale en dos filas de la lista (0.33.0).
String get textoUnaFila => tr('Pon una sola fila con todos sus números.');

/// Lo que se dice antes de crear un san desde Excel donde alguien lleva más números de los que cobra una fecha:
/// «Ana Pérez y Pedro Rosario llevan 2 números: cada uno cobra en 2 fechas. Respetamos la fecha del Excel y MiSan
/// pone la otra; puedes moverla en Armar.» [numeros] y [turnos] son los de cada persona nombrada en [nombres].
String textoExcelVarios(List<String> nombres, List<int> numeros, List<int> turnos) {
  if (nombres.isEmpty) return '';
  final String quienes = nombres.length == 1
      ? nombres.first
      : nombres.length == 2
          ? tr('{nombres} y {nombres2}', {'nombres': nombres[0], 'nombres2': nombres[1]})
          : nombres.length == 3
              ? tr('{nombres}, {nombres2} y {nombres3}', {'nombres': nombres[0], 'nombres2': nombres[1], 'nombres3': nombres[2]})
              : tr('{nombres}, {nombres2} y {v1} más', {'nombres': nombres[0], 'nombres2': nombres[1], 'v1': nombres.length - 2});
  final bool iguales = numeros.every((int n) => n == numeros.first) && turnos.every((int t) => t == turnos.first);
  final String cuerpo = nombres.length == 1
      ? tr('lleva {numeros} números: cobra en {turnos} fechas.', {'numeros': numeros.first, 'turnos': turnos.first})
      : iguales
          ? tr('llevan {numeros} números: cada uno cobra en {turnos} fechas.', {'numeros': numeros.first, 'turnos': turnos.first})
          : tr('llevan varios números: cada uno cobra en varias fechas.');
  return tr('{quienes} {cuerpo} Respetamos la fecha del Excel y MiSan pone la otra; puedes moverla en Armar.', {'quienes': quienes, 'cuerpo': cuerpo});
}

/// «el 17 dic», «el 17 dic y el 17 mar», «el 17 dic, el 17 ene y el 17 mar».
String frasePuestos(List<DateTime> fechas) {
  final List<String> p = <String>[for (final DateTime f in fechas) tr('el {diaMes}', {'diaMes': diaMes(f)})];
  if (p.isEmpty) return '';
  if (p.length == 1) return p.first;
  return tr('{p} y {p2}', {'p': p.sublist(0, p.length - 1).join(', '), 'p2': p.last});
}

/// «Una persona no puede llevar más números de los que se cobran en una fecha (10).»
String textoTopePorFecha(int porFecha, int escala) => porFecha == 1 && escala == 1
    ? tr('En este san cada persona lleva 1 número.')
    : tr('Una persona no puede llevar más números de los que se cobran en una fecha ({cantidadSola}).', {'cantidadSola': cantidadSola(porFecha, escala)});

/// El cambio de una sola persona que abre sitio: [quien] pasa de la fecha [desde] a la fecha
/// [hasta] y [paraQuien] cabe completa en [fechaParaQuien].
class CambioPropuesto {
  const CambioPropuesto(this.quien, this.desde, this.hasta, this.paraQuien, this.fechaParaQuien);

  final String quien;
  final int desde;
  final int hasta;
  final String paraQuien;
  final int fechaParaQuien;
}

/// Cuenta de pasos de la búsqueda: si se pasa del tope se trata como «no hay forma».
class _Pasos {
  _Pasos(this.tope);

  final int tope;
  int usados = 0;

  bool get agotado => usados > tope;
}

DateTime _soloDia(DateTime d) => DateTime(d.year, d.month, d.day);

/// «24 dic» de una fecha.
String diaMes(DateTime d) => fechaSinDia(d);

/// El san «por números» que la organizadora arma a mano. Inmutable: cada cambio es un [Armado] nuevo,
/// así «Deshacer» es volver al anterior.
class Armado {
  const Armado({
    required this.fechas,
    required this.personas,
    required this.puestos,
    required this.cupo,
    required this.porFecha,
    required this.tope,
    required this.cuota,
    this.escala = 1,
    this.abiertas = const <int>{},
    this.eligenHasta,
    this.porAceptar = const <PedidoEleccion>[],
    this.marcas = const <String, String>{},
    this.gananciaPct = 0,
    this.organizaId,
  });

  /// Porcentaje de cada entrega que gana quien organiza, y quién es (a esa persona no se le descuenta).
  final int gananciaPct;
  final String? organizaId;

  /// Marcas sobre personas (por id): [marcaCambiado] si quien organiza le movió el turno y falta
  /// avisarle; [marcaPartida] la ponía la 0.32 a quien traía en dos fechas (ya no se usa: se ignora).
  final Map<String, String> marcas;

  static const String marcaCambiado = 'cambiado'; // idiomas: no
  static const String marcaPartida = 'partida'; // idiomas: no

  /// Las fechas (posiciones) que la gente puede elegir por el enlace.
  final Set<int> abiertas;

  /// El último día para elegir; nulo si la elección no está abierta.
  final DateTime? eligenHasta;

  /// Los pedidos que llegaron por el enlace y quien organiza todavía no aceptó. Apartan su lugar.
  final List<PedidoEleccion> porAceptar;

  bool get eleccionAbierta => eligenHasta != null;

  /// Lo apartado por pedidos en la fecha [f] (en unidades).
  int apartadoEn(int f) => porAceptar
      .where((PedidoEleccion p) => p.fecha == f)
      .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);

  /// Lo apartado por pedidos que no eligieron fecha.
  int get apartadoSinFecha => porAceptar
      .where((PedidoEleccion p) => p.fecha == null)
      .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);

  int get apartadoTotal => apartadoDe(porAceptar);

  /// Cuántas fechas abiertas hay con espacio para [cantidad]: las que se pueden elegir.
  List<int> fechasElegibles(int cantidad) => !eleccionAbierta
      ? <int>[]
      : <int>[
          for (final int f in (abiertas.toList()..sort()))
            if (f >= 0 && f < fechas.length && faltanEn(f) >= cantidad) f,
        ];

  /// Si la fecha [fecha] está abierta y le caben [cantidad].
  bool cabeParaElegir(int fecha, int cantidad) =>
      eleccionAbierta && abiertas.contains(fecha) && cabeEn(fecha, cantidad);

  /// Abre la elección (o cambia las fechas abiertas y el último día).
  Armado abrirEleccion(Set<int> fechasAbiertas, DateTime hasta) =>
      _con(abiertas: <int>{...fechasAbiertas}, eligenHasta: hasta);

  /// Agrega un pedido que aparta su lugar; igual si no cabe (cantidad de más o fecha cerrada o llena).
  Armado conPedido(PedidoEleccion pedido) {
    if (!eleccionAbierta || pedido.cantidad <= 0 || pedido.cantidad > sinDueno) return this;
    final int? f = pedido.fecha;
    if (f != null && !cabeParaElegir(f, pedido.cantidad)) return this;
    return _con(porAceptar: <PedidoEleccion>[...porAceptar, pedido]);
  }

  String _idPedido() {
    int mayor = 0;
    for (final PedidoEleccion p in porAceptar) {
      final int? n = int.tryParse(p.id.substring(1));
      if (n != null && n > mayor) mayor = n;
    }
    return 'e${mayor + 1}';
  }

  /// El id que le toca al próximo pedido.
  String get idPedidoNuevo => _idPedido();

  /// Acepta el pedido [id]: pasa a ser una persona más. Con fecha elegida queda en esa fecha con
  /// «Eligió este turno»; sin fecha entra en «Sin turno todavía».
  /// Si el pedido sigue siendo posible: sin fecha siempre; con fecha, mientras esa fecha siga
  /// abierta y tenga sitio. Si no, hay que aceptarlo sin fecha o decirle que no.
  bool pedidoVigente(PedidoEleccion p) {
    final int? f = p.fecha;
    if (f == null) return true;
    return abiertas.contains(f) && f >= 0 && f < fechas.length && porFecha - ocupadosEn(f) - apartadoEn(f) >= 0;
  }

  /// Con [sinFecha] se acepta sin la fecha que pidió (entra en «Sin turno todavía»).
  Armado aceptarPedido(String id, {bool sinFecha = false}) {
    final int i = porAceptar.indexWhere((PedidoEleccion p) => p.id == id);
    if (i < 0) return this;
    final PedidoEleccion pedido = porAceptar[i];
    // Vuelve a comprobar: si su fecha ya no se puede, no acepta (salvo sin fecha).
    if (!sinFecha && !pedidoVigente(pedido)) return this;
    final PedidoEleccion p = sinFecha ? PedidoEleccion(pedido.id, pedido.miembro, pedido.cantidad) : pedido;
    final String nuevo = _idNuevo();
    return _con(
      personas: <PersonaArmada>[...personas, PersonaArmada(nuevo, p.miembro)],
      puestos: <Puesto>[
        ...puestos,
        Puesto(nuevo, p.cantidad, p.fecha, false, p.fecha != null),
      ],
      porAceptar: <PedidoEleccion>[
        for (final PedidoEleccion q in porAceptar)
          if (q.id != id) q,
      ],
    );
  }

  /// Rechaza el pedido [id]: se libera lo apartado.
  Armado rechazarPedido(String id) => _con(porAceptar: <PedidoEleccion>[
        for (final PedidoEleccion q in porAceptar)
          if (q.id != id) q,
      ]);

  /// Cierra la elección: con pedidos por aceptar no cierra. Si cierra, la elección queda sin abrir
  /// y corre [acomodar] para quienes no tienen turno.
  CierreEleccion cerrarEleccion({String semilla = 'AAAA-AAAA'}) {
    if (porAceptar.isNotEmpty) return CierreEleccion(this, false, porAceptar.length, 0, null);
    final Armado base = _con(sinEleccion: true);
    final int antes = base.personasSinFecha;
    final ResultadoAcomodo r = base.acomodar(semilla: semilla);
    return CierreEleccion(r.armado, true, 0, antes - r.armado.personasSinFecha, r);
  }

  /// Cuántas unidades tiene un número: 1 normalmente; 2 si el san admite medio número (todas las
  /// cantidades de aquí, `cupo`, `porFecha`, `tope` y `numeros` de cada puesto, van en esas
  /// unidades, así las sumas son siempre exactas).
  final int escala;

  final List<DateTime> fechas;
  final List<PersonaArmada> personas;
  final List<Puesto> puestos;
  final int cupo;
  final int porFecha;
  final int tope;

  /// El valor del número por fecha.
  final int cuota;

  PersonaArmada persona(String id) => personas.firstWhere((PersonaArmada p) => p.id == id);

  int numerosDe(String personaId) => puestos
      .where((Puesto p) => p.personaId == personaId)
      .fold(0, (int a, Puesto p) => a + p.numeros);

  int ocupadosEn(int fecha) => puestos
      .where((Puesto p) => p.fecha == fecha)
      .fold(0, (int a, Puesto p) => a + p.numeros);

  /// Lo que falta en la fecha; nunca negativo (una fecha pasada de números da 0).
  int faltanEn(int fecha) {
    final int f = porFecha - ocupadosEn(fecha) - apartadoEn(fecha);
    return f < 0 ? 0 : f;
  }

  /// La primera fecha con más números de los que le tocan, o nulo.
  int? get fechaPasada {
    for (int i = 0; i < fechas.length; i++) {
      if (ocupadosEn(i) > porFecha) return i;
    }
    return null;
  }

  /// Los números que todavía no tienen dueño.
  int get sinDueno => cupo - puestos.fold<int>(0, (int a, Puesto p) => a + p.numeros) - apartadoTotal;

  int get fechasCompletas => <int>[
        for (int i = 0; i < fechas.length; i++)
          if (faltanEn(i) == 0) i,
      ].length;

  bool cabeEn(int fecha, int numeros) => numeros >= 0 && numeros <= faltanEn(fecha);

  List<Puesto> get sinFecha => <Puesto>[
        for (final Puesto p in puestos)
          if (p.fecha == null) p,
      ];

  /// Quienes llevan una cantidad que no es medio ni entera (por ejemplo 1½): hay que corregirlos.
  List<PersonaArmada> get personasConCantidadMala => <PersonaArmada>[
        for (final PersonaArmada p in personas)
          if (!cantidadValida(numerosDe(p.id), escala)) p,
      ];

  /// Quienes llevan más números que el máximo por persona del san ([tope]), sin «Con excepción».
  /// (0.33.0: ya no se compara con lo que cobra una fecha: quien lleva más cobra en varias fechas.)
  List<PersonaArmada> get personasPasadasDelTope => <PersonaArmada>[
        for (final PersonaArmada p in personas)
          if (numerosDe(p.id) > tope && !p.excepcion) p,
      ];

  /// Los números de [personaId] que todavía no tienen fecha (su puesto pendiente).
  int pendientesDe(String personaId) => puestos
      .where((Puesto p) => p.personaId == personaId && p.fecha == null)
      .fold(0, (int a, Puesto p) => a + p.numeros);

  /// Las fechas (índices, en orden) en las que cobra [personaId].
  List<int> fechasDe(String personaId) => <int>{
        for (final Puesto p in puestos)
          if (p.personaId == personaId && p.fecha != null) p.fecha!,
      }.toList()
        ..sort();

  /// Los turnos en que se parten [n] números: de [porFecha] en [porFecha], el último con el resto.
  List<int> trozosDe(int n) {
    if (porFecha <= 0 || n <= porFecha) return <int>[if (n > 0) n];
    return <int>[
      for (int r = n; r > 0; r -= porFecha) r > porFecha ? porFecha : r,
    ];
  }

  /// Si [personaId] tiene números sin fecha y no hay dónde ponerlos: cada turno pendiente (de
  /// [porFecha] en [porFecha]) necesita una fecha distinta con sitio para él. Con un solo turno es
  /// lo de siempre: «no cabe completo en ninguna fecha».
  bool noCabeCompleto(String personaId) {
    final int n = pendientesDe(personaId);
    if (n <= 0) return false;
    final List<int> trozos = trozosDe(n)..sort((int a, int b) => b.compareTo(a));
    final List<int> libres = <int>[for (int f = 0; f < fechas.length; f++) faltanEn(f)]
      ..sort((int a, int b) => b.compareTo(a));
    for (int i = 0; i < trozos.length; i++) {
      if (i >= libres.length || libres[i] < trozos[i]) return true;
    }
    return false;
  }

  /// «Quedan 2 puestos el dom 28 feb, 1 el lun 12 abr y 2 el mié 28 abr.»; nulo si no queda ninguno.
  String? get lineaPuestosLibres {
    final List<int> con = <int>[
      for (int f = 0; f < fechas.length; f++)
        if (faltanEn(f) > 0) f,
    ];
    if (con.isEmpty) return null;
    String uno(int f, bool primero) =>
        tr('{cantidadSola} {v1}el {fechaCorta}', {'cantidadSola': cantidadSola(faltanEn(f), escala), 'v1': primero ? '${faltanEn(f) <= escala ? tr('puesto') : tr('puestos')} ' : '', 'fechaCorta': fechaCorta(fechas[f])});
    final List<String> partes = <String>[
      for (int k = 0; k < con.length; k++) uno(con[k], k == 0),
    ];
    final String lista = partes.length == 1
        ? partes.first
        : tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
    final bool singular = con.length == 1 && faltanEn(con.first) <= escala;
    return '${singular ? tr('Queda') : tr('Quedan')} $lista.';
  }

  /// Las cantidades (de mayor a menor, menos de lo que lleva hoy) con las que [personaId] cabe
  /// completa en alguna fecha: «2» y «1» si la fecha con más sitio tiene 2.
  List<int> cantidadesQueCaben(String personaId) {
    final int n = numerosDe(personaId);
    int libre = 0;
    for (int f = 0; f < fechas.length; f++) {
      if (faltanEn(f) > libre) libre = faltanEn(f);
    }
    final List<int> r = <int>[];
    for (int c = (libre < n - 1 ? libre : n - 1); c >= 1; c--) {
      if (cantidadValida(c, escala)) r.add(c);
    }
    return r;
  }

  /// El cambio más pequeño (una sola persona) con el que [personaId] cabe completa: alguien que
  /// pidió su turno pasa a otra fecha y deja sitio. Se prueba a cada persona con «Turno pedido»
  /// en cada otra fecha, de la que lleva menos números a la que lleva más. Nulo si no hay.
  CambioPropuesto? cambioMasPequeno(String personaId) {
    final int n = numerosDe(personaId);
    final List<Puesto> candidatos = <Puesto>[
      for (final Puesto p in puestos)
        if (p.personaId != personaId && p.fecha != null && p.pedido && !p.eligio) p,
    ]..sort((Puesto a, Puesto b) {
        final int c = a.numeros.compareTo(b.numeros);
        return c != 0 ? c : a.fecha!.compareTo(b.fecha!);
      });
    for (final Puesto q in candidatos) {
      for (int destino = 0; destino < fechas.length; destino++) {
        if (destino == q.fecha || !cabeEn(destino, q.numeros)) continue;
        // Sitio que queda en la fecha que deja, sin lo que ocupa quien se mueve.
        final int libreAhi = faltanEn(q.fecha!) + q.numeros;
        if (libreAhi >= n) {
          return CambioPropuesto(q.personaId, q.fecha!, destino, personaId, q.fecha!);
        }
      }
    }
    return null;
  }

  /// Mueve a [personaId] (con todo lo que lleva) a la fecha [aFecha]: queda con «Turno
  /// cambiado · avísale» hasta que quien organiza toque «Ya le avisé».
  Armado moverPersona(String personaId, int aFecha) {
    final int i = puestos.indexWhere((Puesto p) => p.personaId == personaId && p.fecha != null);
    if (i < 0) return this;
    return _con(
      puestos: <Puesto>[
        for (int k = 0; k < puestos.length; k++)
          k == i ? puestos[k].copiar(fecha: aFecha, pedido: true) : puestos[k],
      ],
      marcas: <String, String>{...marcas, personaId: marcaCambiado},
    );
  }

  /// La fecha (índice) en la que cobra [personaId], o nulo si no tiene.
  int? fechaDe(String personaId) {
    for (final Puesto p in puestos) {
      if (p.personaId == personaId && p.fecha != null) return p.fecha;
    }
    return null;
  }

  /// El mismo armado sin la elección abierta (como queda al cerrarla, antes del sorteo).
  Armado get sinEleccionAbierta => _con(sinEleccion: true);

  /// Las personas que entran al sorteo de este armado: las que llevan números y no tienen fecha.
  int get personasPorSortear => personasSinFecha;

  /// Las personas que pidieron o eligieron su turno (no entran al sorteo).
  int get personasConTurnoPedido => puestos
      .where((Puesto p) => p.fecha != null && (p.pedido || p.eligio))
      .map((Puesto p) => p.personaId)
      .toSet()
      .length;

  /// Pone a [personaId] (sin fecha) completa en [fecha], sin «Turno pedido». Con [numeros] pasa solo
  /// esa cantidad de sus pendientes a [fecha] («Otra fecha» de quien lleva varios turnos); si ya cobraba
  /// ahí, se juntan. Con [pedido] el turno queda como «Turno pedido».
  Armado colocar(String personaId, int fecha, {int? numeros, bool pedido = false}) {
    final int i = puestos.indexWhere((Puesto p) => p.personaId == personaId && p.fecha == null);
    if (i < 0) return this;
    final Puesto pend = puestos[i];
    final bool yaCobraAhi = puestos.any((Puesto p) => p.personaId == personaId && p.fecha == fecha);
    if (numeros == null && !pedido && !yaCobraAhi) {
      return _con(puestos: <Puesto>[
        for (int k = 0; k < puestos.length; k++) k == i ? puestos[k].copiar(fecha: fecha) : puestos[k],
      ]);
    }
    final int pasa = numeros == null || numeros > pend.numeros ? pend.numeros : numeros;
    if (pasa <= 0) return this;
    final int queda = pend.numeros - pasa;
    final List<Puesto> nuevos = <Puesto>[];
    for (int k = 0; k < puestos.length; k++) {
      final Puesto p = puestos[k];
      if (k == i) {
        if (!yaCobraAhi) nuevos.add(Puesto(personaId, pasa, fecha, pedido));
        if (queda > 0) nuevos.add(Puesto(personaId, queda));
      } else if (p.personaId == personaId && p.fecha == fecha) {
        nuevos.add(p.copiar(numeros: p.numeros + pasa, pedido: p.pedido || pedido));
      } else {
        nuevos.add(p);
      }
    }
    return _con(puestos: nuevos);
  }

  /// Cambia el TOTAL de números de [personaId] («Números» de su hoja). Lo que sube va a sus números sin
  /// fecha; lo que baja sale primero de los sin fecha y después de su turno más lejano.
  Armado cambiarTotal(String personaId, int total) {
    final int ahora = numerosDe(personaId);
    if (total == ahora || total < 0) return this;
    if (total > ahora) {
      final int i = puestos.indexWhere((Puesto p) => p.personaId == personaId && p.fecha == null);
      if (i >= 0) {
        return _con(puestos: <Puesto>[
          for (int k = 0; k < puestos.length; k++)
            k == i ? puestos[k].copiar(numeros: puestos[k].numeros + total - ahora) : puestos[k],
        ]);
      }
      return _con(puestos: <Puesto>[...puestos, Puesto(personaId, total - ahora)]);
    }
    int quitar = ahora - total;
    final List<Puesto> l = List<Puesto>.of(puestos);
    final List<int> orden = <int>[
      for (int k = 0; k < l.length; k++)
        if (l[k].personaId == personaId) k,
    ]..sort((int a, int b) => (l[b].fecha ?? 1 << 20).compareTo(l[a].fecha ?? 1 << 20));
    final Set<int> fuera = <int>{};
    for (final int k in orden) {
      if (quitar == 0) break;
      final int q = l[k].numeros <= quitar ? l[k].numeros : quitar;
      quitar -= q;
      if (q == l[k].numeros) {
        fuera.add(k);
      } else {
        l[k] = l[k].copiar(numeros: l[k].numeros - q);
      }
    }
    return _con(puestos: <Puesto>[
      for (int k = 0; k < l.length; k++)
        if (!fuera.contains(k)) l[k],
    ]);
  }

  /// Hace el cambio de una sola persona: [CambioPropuesto.quien] se mueve y quien no cabía entra.
  Armado aplicarCambio(CambioPropuesto c) =>
      moverPersona(c.quien, c.hasta).colocar(c.paraQuien, c.fechaParaQuien);

  /// Quita la marca de [personaId] (ya le avisó, o ya quedó en una fecha).
  Armado sinMarca(String personaId) =>
      marcas.containsKey(personaId)
          ? _con(marcas: <String, String>{
              for (final MapEntry<String, String> e in marcas.entries)
                if (e.key != personaId) e.key: e.value,
            })
          : this;

  /// Lo que dice la fila de quien no tiene fecha: «No cabe completo» si no hay dónde ponerle lo suyo.
  /// (0.33.0: quien lleva varios turnos ya no se junta en uno: cobra en varias fechas.)
  String? notaSinFecha(String personaId) {
    if (noCabeCompleto(personaId)) return tr('No cabe completo');
    return null;
  }

  /// Cuántas personas están sin fecha (una persona cuenta una vez).
  int get personasSinFecha => sinFecha.map((Puesto p) => p.personaId).toSet().length;

  /// El valor de cobrar un número: cuota × fechas.
  int get cobroPorNumero => cuota * fechas.length;

  /// Nada sin dueño, nadie sin fecha y todas las fechas completas.
  bool get cuadra =>
      sinDueno == 0 &&
      personasConCantidadMala.isEmpty &&
      personasPasadasDelTope.isEmpty &&
      porAceptar.isEmpty &&
      sinFecha.isEmpty &&
      fechasCompletas == fechas.length &&
      fechaPasada == null;

  /// Lo que falta para poder seguir, en el orden: números, personas sin fecha, la primera fecha incompleta.
  String? get razonPendiente {
    final List<String> r = razones;
    return r.isEmpty ? null : '${r.first}.';
  }

  /// Todo lo que falta, en orden de importancia y sin punto final: una fecha pasada, números
  /// por repartir, personas sin fecha, la primera fecha incompleta y teléfonos.
  List<String> get razones => <String>[for (final (TipoRazon _, String t) in razonesConTipo) t];

  /// Lo mismo que [razones], cada una con su tipo: quien necesita una sola clase la busca por el tipo, no por el texto.
  List<(TipoRazon, String)> get razonesConTipo {
    final List<(TipoRazon, String)> r = <(TipoRazon, String)>[];
    for (final PersonaArmada m in personasConCantidadMala) {
      r.add((TipoRazon.cantidad, tr('{corto} lleva {cantidadTexto}. {textoMediosOEnteros}', {'corto': m.miembro.corto, 'cantidadTexto': cantidadTexto(numerosDe(m.id), escala), 'textoMediosOEnteros': textoMediosOEnteros})));
    }
    for (final PersonaArmada m in personasPasadasDelTope) {
      r.add((TipoRazon.tope, tr('{corto} lleva {cantidadTexto} y el máximo por persona es '
          '{cantidadTexto2}', {'corto': m.miembro.corto, 'cantidadTexto': cantidadTexto(numerosDe(m.id), escala), 'cantidadTexto2': cantidadTexto(tope, escala)})));
    }
    final int? pasada = fechaPasada;
    if (pasada != null) {
      final int sobra = ocupadosEn(pasada) - porFecha;
      r.add((TipoRazon.fechaPasada, tr('La fecha {v1} tiene {cantidadSola} de '
          '{cantidadSola2}: quítale {cantidadSola3}', {'v1': pasada + 1, 'cantidadSola': cantidadSola(ocupadosEn(pasada), escala), 'cantidadSola2': cantidadSola(porFecha, escala), 'cantidadSola3': cantidadSola(sobra, escala)})));
    }
    final int sd = sinDueno;
    if (sd > 0) {
      final bool uno = sd == escala || (escala == 2 && sd == 1);
      r.add((TipoRazon.porRepartir, uno
          ? tr('Falta {cantidadTexto} por repartir', {'cantidadTexto': cantidadTexto(sd, escala)})
          : tr('Faltan {cantidadTexto} por repartir', {'cantidadTexto': cantidadTexto(sd, escala)})));
    }
    final int sin = personasSinFecha;
    if (sin > 0) r.add((TipoRazon.sinFecha, sin == 1 ? tr('Hay 1 persona sin fecha') : tr('Hay {sin} personas sin fecha', {'sin': sin})));
    if (sd == 0 && sin == 0) {
      for (int i = 0; i < fechas.length; i++) {
        if (faltanEn(i) > 0) {
          r.add((TipoRazon.fechaIncompleta, tr('La fecha {v1} tiene {cantidadSola} de '
              '{cantidadSola2}', {'v1': i + 1, 'cantidadSola': cantidadSola(ocupadosEn(i), escala), 'cantidadSola2': cantidadSola(porFecha, escala)})));
          break;
        }
      }
    }
    if (porAceptar.isNotEmpty) {
      final int n = porAceptar.length;
      r.add((TipoRazon.porAceptar, n == 1 ? tr('Hay 1 persona por aceptar') : tr('Hay {n} personas por aceptar', {'n': n})));
    }
    final int tel = sinTelefono;
    if (tel > 0) r.add((TipoRazon.telefonos, tel == 1 ? tr('Falta 1 teléfono') : tr('Faltan {tel} teléfonos', {'tel': tel})));
    return r;
  }

  /// Cuántas personas no tienen teléfono: se puede armar sin él, pero no terminar.
  int get sinTelefono => modoReal
      ? 0 // conectado: el teléfono ya no se exige (la persona entra con su enlace)
      : personas
      .where((PersonaArmada p) => p.telefono.trim().isEmpty && !p.sinApp && p.id != organizaId)
      .length;

  /// Lo que se cobra en una fecha (todos los números de la fecha × lo que cobra cada uno).
  int get repartePorFecha => cuota * cupo ~/ escala;

  /// Lo que cobran [unidades] en total (exacto: con medios, la cuota es par).
  int montoDe(int unidades) => unidades * cobroPorNumero ~/ escala;

  /// Lo que paga por fecha quien lleva [unidades] (exacto: con medios, la cuota es par).
  int cuotaDeUnidades(int unidades) => unidades * cuota ~/ escala;

  /// «Le llegan RD$45,000 (menos su cuota de esa fecha).»: lo que de verdad le llega a la
  /// persona en cada fecha donde cobra; nulo si todavía no tiene fecha.
  String? lineaLleganDe(String personaId, {required Moneda moneda}) {
    final int cuotaPropia = cuotaDeUnidades(numerosDe(personaId));
    int neto(int numeros) {
      final int bruto = montoDe(numeros);
      final int ganancia = personaId == organizaId ? 0 : bruto * gananciaPct ~/ 100;
      return bruto - cuotaPropia - ganancia;
    }

    final List<Puesto> suyos = <Puesto>[
      for (final Puesto p in puestos)
        if (p.personaId == personaId && p.fecha != null) p,
    ]..sort((Puesto x, Puesto y) => x.fecha!.compareTo(y.fecha!));
    if (suyos.isEmpty) return null;
    if (suyos.length == 1) {
      return tr('Le llegan {dinero} (menos su cuota{v1} de esa fecha).', {'dinero': moneda.escribe(neto(suyos.first.numeros)), 'v1': gananciaPct > 0 && personaId != organizaId ? tr(' y la comisión') : ''});
    }
    final List<String> partes = <String>[
      for (final Puesto p in suyos)
        tr('el {diaMes} {dinero}', {'diaMes': diaMes(fechas[p.fecha!]), 'dinero': moneda.escribe(neto(p.numeros))}),
    ];
    return tr('Le llegan {partes} (menos su cuota de cada fecha).', {'partes': partes.join(', ')});
  }

  /// Quién cobra en una fecha, cada persona una sola vez.
  List<Puesto> puestosEn(int fecha) => <Puesto>[
        for (final Puesto p in puestos)
          if (p.fecha == fecha) p,
      ];

  Armado _con({
    List<DateTime>? fechas,
    List<PersonaArmada>? personas,
    List<Puesto>? puestos,
    Set<int>? abiertas,
    DateTime? eligenHasta,
    bool sinEleccion = false,
    List<PedidoEleccion>? porAceptar,
    Map<String, String>? marcas,
  }) =>
      Armado(
        marcas: marcas ?? this.marcas,
        gananciaPct: gananciaPct,
        organizaId: organizaId,
        fechas: fechas ?? this.fechas,
        personas: personas ?? this.personas,
        puestos: puestos ?? this.puestos,
        cupo: cupo,
        porFecha: porFecha,
        tope: tope,
        cuota: cuota,
        escala: escala,
        abiertas: sinEleccion ? const <int>{} : (abiertas ?? this.abiertas),
        eligenHasta: sinEleccion ? null : (eligenHasta ?? this.eligenHasta),
        porAceptar: porAceptar ?? this.porAceptar,
      );

  /// 0.34.0: las mismas personas con estas [nuevas] fechas (las de un san a la medida); misma cantidad.
  Armado conFechas(List<DateTime> nuevas) =>
      nuevas.length == fechas.length ? _con(fechas: <DateTime>[for (final DateTime d in nuevas) _soloDia(d)]) : this;

  /// Con una fecha más ([fecha]) y [porFecha] lugares más en el cupo (para que quepa más gente).
  Armado conOtraFecha(DateTime fecha) => Armado(
        marcas: marcas,
        gananciaPct: gananciaPct,
        organizaId: organizaId,
        fechas: <DateTime>[...fechas, fecha],
        personas: personas,
        puestos: puestos,
        cupo: cupo + porFecha,
        porFecha: porFecha,
        tope: tope,
        cuota: cuota,
        escala: escala,
        abiertas: abiertas,
        eligenHasta: eligenHasta,
        porAceptar: porAceptar,
      );

  String _idNuevo() {
    int mayor = 0;
    for (final PersonaArmada p in personas) {
      final int? n = int.tryParse(p.id.substring(1));
      if (n != null && n > mayor) mayor = n;
    }
    return 'p${mayor + 1}';
  }

  /// Agrega a [miembro] con [numeros] en la fecha [fecha] (o sin fecha) y devuelve el armado nuevo.
  /// [id] queda en la persona nueva.
  (Armado, String) agregar(Miembro miembro, int numeros,
      {int? fecha, bool sinApp = false, String? filaId}) {
    final String id = _idNuevo();
    return (
      _con(
        personas: <PersonaArmada>[...personas, PersonaArmada(id, miembro, sinApp: sinApp, filaId: filaId)],
        puestos: <Puesto>[...puestos, Puesto(id, numeros, fecha, fecha != null)],
      ),
      id,
    );
  }

  /// Cambia lo que llevó la persona [id] (miembro editado).
  Armado conPersona(PersonaArmada nueva) => _con(
        personas: <PersonaArmada>[
          for (final PersonaArmada p in personas) p.id == nueva.id ? nueva : p,
        ],
      );

  /// Cambia el puesto [i]: sus números y su fecha. Si la persona ya cobraba en esa fecha, se juntan.
  /// Un turno con fecha lleva como mucho lo que cobra una fecha; sin fecha puede llevar más (0.33.0:
  /// son sus números pendientes, que se parten en turnos al acomodar).
  Armado cambiarPuesto(int i, {required int numeros, required int? fecha}) {
    if (fecha != null && numeros > porFecha) {
      throw ArgumentError(textoTopePorFecha(porFecha, escala));
    }
    final Puesto viejo = puestos[i];
    final List<Puesto> otros = <Puesto>[
      for (int k = 0; k < puestos.length; k++)
        if (k != i) puestos[k],
    ];
    final int pos =
        otros.indexWhere((Puesto p) => p.personaId == viejo.personaId && p.fecha == fecha);
    if (pos >= 0) {
      otros[pos] = otros[pos].copiar(numeros: otros[pos].numeros + numeros, pedido: true);
      return _con(puestos: otros);
    }
    return _con(puestos: <Puesto>[
      for (int k = 0; k < puestos.length; k++)
        k == i
            ? (viejo.eligio && fecha == viejo.fecha
                ? Puesto(viejo.personaId, numeros, fecha, false, true)
                : Puesto(viejo.personaId, numeros, fecha, fecha != null))
            : puestos[k],
    ]);
  }

  /// Quita a la persona [id] del san (todos sus puestos).
  Armado quitar(String id) => _con(
        personas: <PersonaArmada>[
          for (final PersonaArmada p in personas)
            if (p.id != id) p,
        ],
        puestos: <Puesto>[
          for (final Puesto p in puestos)
            if (p.personaId != id) p,
        ],
      );

  /// Cambia de fecha el turno [i] de una persona que lleva varios (0.33.0): a otra fecha (si ya cobraba
  /// ahí, se juntan) o, con [fecha] nula, de vuelta a sus números sin fecha.
  Armado moverTurno(int i, int? fecha) {
    final Puesto p = puestos[i];
    if (fecha != null) return cambiarPuesto(i, numeros: p.numeros, fecha: fecha);
    if (p.fecha == null) return this;
    final List<Puesto> otros = <Puesto>[
      for (int k = 0; k < puestos.length; k++)
        if (k != i) puestos[k],
    ];
    final int pend = otros.indexWhere((Puesto q) => q.personaId == p.personaId && q.fecha == null);
    if (pend >= 0) {
      otros[pend] = Puesto(p.personaId, otros[pend].numeros + p.numeros);
    } else {
      otros.insert(i, Puesto(p.personaId, p.numeros));
    }
    return _con(puestos: otros);
  }

  /// Deja a la persona [id] sin números (sigue en la lista): para ponerle otros con [cambiarTotal].
  Armado quitarPuestos(String id) => _con(puestos: <Puesto>[
        for (final Puesto p in puestos)
          if (p.personaId != id) p,
      ]);

  /// La fecha [i] pasa a ser [nueva] (ya validada con [problemaDeFecha]).
  Armado cambiarFecha(int i, DateTime nueva) => _con(fechas: <DateTime>[
        for (int k = 0; k < fechas.length; k++) k == i ? _soloDia(nueva) : fechas[k],
      ]);

  /// Una fecha tiene que quedar después de la anterior y antes de la siguiente. Nulo si está bien;
  /// si no, el aviso.
  String? problemaDeFecha(int i, DateTime nueva) {
    final DateTime n = _soloDia(nueva);
    final DateTime? antes = i > 0 ? _soloDia(fechas[i - 1]) : null;
    final DateTime? despues = i < fechas.length - 1 ? _soloDia(fechas[i + 1]) : null;
    final bool mal = (antes != null && !n.isAfter(antes)) || (despues != null && !n.isBefore(despues));
    if (!mal) return null;
    if (antes != null && despues != null) {
      return tr('Esa fecha tiene que quedar entre el {diaMes} y el {diaMes2}.', {'diaMes': diaMes(antes), 'diaMes2': diaMes(despues)});
    }
    if (antes != null) return tr('Esa fecha tiene que quedar después del {diaMes}.', {'diaMes': diaMes(antes)});
    return tr('Esa fecha tiene que quedar antes del {diaMes}.', {'diaMes': diaMes(despues!)});
  }

  /// Acomoda a quienes no tienen fecha buscando con vuelta atrás la combinación en que todos caben.
  /// Quienes no pidieron turno se sortean con [semilla] (misma semilla, mismo resultado). Primero no mueve
  /// a nadie; si alguien no cabe, prueba otra vez pudiendo mover a quien ya estaba colocado pero no tiene
  /// «Turno pedido» ni «Eligió este turno», para abrir sitio. Quien lleva hasta lo que cobra una fecha va
  /// entero en una sola (igual que siempre); quien lleva más (0.33.0) va en turnos de [porFecha] (el
  /// último con el resto), cada uno en una fecha distinta salvo que no haya otra opción (entonces se
  /// juntan en un cobro). Lo que no cabe queda sin fecha.
  ResultadoAcomodo acomodar({String semilla = 'AAAA-AAAA', int topePasos = 200000}) {
    final ResultadoAcomodo sin = _acomodar(semilla, topePasos, false);
    if (sin.sinLugar.isEmpty || sin.agotado) return sin;
    final bool hayMovibles =
        puestos.any((Puesto p) => p.fecha != null && !p.pedido && !p.eligio);
    if (!hayMovibles) return sin;
    final ResultadoAcomodo con = _acomodar(semilla, topePasos, true);
    return con.sinLugar.length < sin.sinLugar.length ? con : sin;
  }

  /// [lista] con cada puesto sin fecha de más de [porFecha] partido en turnos (en su mismo lugar).
  List<Puesto> _enTrozos(List<Puesto> lista) => <Puesto>[
        for (final Puesto p in lista)
          if (p.fecha == null && porFecha > 0 && p.numeros > porFecha)
            for (final int t in trozosDe(p.numeros)) Puesto(p.personaId, t)
          else
            p,
      ];

  /// Junta los puestos de la misma persona en la misma fecha (y sus pendientes en uno solo), en el
  /// orden en que aparece el primero de cada grupo.
  static List<Puesto> _fundir(List<Puesto> lista) {
    final Map<String, int> pos = <String, int>{};
    final List<Puesto> r = <Puesto>[];
    for (final Puesto p in lista) {
      final String k = '${p.personaId}|${p.fecha}';
      final int? i = pos[k];
      if (i == null) {
        pos[k] = r.length;
        r.add(p);
        continue;
      }
      final Puesto q = r[i];
      final bool pedido = q.pedido || p.pedido;
      r[i] = Puesto(q.personaId, q.numeros + p.numeros, q.fecha, pedido, !pedido && (q.eligio || p.eligio));
    }
    return r;
  }

  ResultadoAcomodo _acomodar(String semilla, int topePasos, bool mover) {
    final int n = fechas.length;
    final List<Puesto> actual = _enTrozos(puestos);
    final bool huboTrozos = actual.length != puestos.length;
    final int reales = actual.length;
    final List<int> sueltos = <int>[
      for (int k = 0; k < actual.length; k++)
        if (actual[k].fecha == null) k,
    ];
    final List<int> sinFechaOriginal = List<int>.of(sueltos);
    // Con [mover], quienes ya tienen fecha sin «Turno pedido» ni «Eligió este turno» también entran
    // a la búsqueda (prefieren quedarse donde están).
    final Map<int, int> movibles = <int, int>{};
    if (mover) {
      for (int k = 0; k < actual.length; k++) {
        final Puesto q = actual[k];
        if (q.fecha != null && !q.pedido && !q.eligio) {
          movibles[k] = q.fecha!;
          sueltos.add(k);
        }
      }
    }
    if (sinFechaOriginal.isEmpty || n == 0) {
      return ResultadoAcomodo(this, 0, const <PersonaArmada>[], semilla: semilla);
    }
    // Los pedidos «que se lo rifen» por aceptar entran a la búsqueda como fantasmas: hay que
    // encontrarles sitio junto con los demás, pero no se colocan. Un puesto apartado nunca se le
    // da a otra persona.
    for (final PedidoEleccion p in porAceptar) {
      if (p.fecha != null) continue;
      sueltos.add(actual.length);
      actual.add(Puesto('~${p.id}', p.cantidad));
    }
    // 0.33.0: quien tiene más de una pieza en la búsqueda, o una pieza y además un turno fijo, no debe
    // repetir fecha. Sin nadie así (todo san de antes), la búsqueda es exactamente la de siempre.
    final Map<String, int> piezas = <String, int>{};
    for (final int k in sueltos) {
      piezas[actual[k].personaId] = (piezas[actual[k].personaId] ?? 0) + 1;
    }
    final Map<String, Set<int>> fijas = <String, Set<int>>{};
    for (int k = 0; k < reales; k++) {
      final Puesto q = actual[k];
      if (q.fecha != null && !movibles.containsKey(k) && piezas.containsKey(q.personaId)) {
        (fijas[q.personaId] ??= <int>{}).add(q.fecha!);
      }
    }
    final Set<int> atadas = <int>{
      for (final int k in sueltos)
        if (!actual[k].personaId.startsWith('~') &&
            ((piezas[actual[k].personaId] ?? 0) > 1 || fijas.containsKey(actual[k].personaId)))
          k,
    };
    final bool hayAtadas = atadas.isNotEmpty;
    sueltos.sort((int a, int b) {
      final int c = actual[a].personaId.compareTo(actual[b].personaId);
      return c != 0 ? c : a.compareTo(b);
    });
    final _Xorshift32 r = _Xorshift32(semillaDeClave(semilla));
    void barajar(List<int> l) {
      for (int i = l.length - 1; i > 0; i--) {
        final int j = r.siguiente() % (i + 1);
        final int x = l[i];
        l[i] = l[j];
        l[j] = x;
      }
    }

    // El orden de la semilla y, para cada uno, un orden de fechas propio.
    final List<int> barajado = List<int>.of(sueltos);
    barajar(barajado);
    final Map<int, int> rango = <int, int>{
      for (int i = 0; i < barajado.length; i++) barajado[i]: i,
    };
    // Cada quien lleva su propio orden de fechas, sacado de la semilla.
    final Map<int, List<int>> preferencia = <int, List<int>>{};
    for (final int k in sueltos) {
      final List<int> azar = <int>[for (int i = 0; i < n; i++) i];
      barajar(azar);
      final int? actualF = movibles[k];
      if (actualF != null) {
        azar
          ..remove(actualF)
          ..insert(0, actualF);
      }
      preferencia[k] = azar;
    }
    // Todos van en el orden del sorteo.
    final List<int> orden = List<int>.of(barajado);
    final List<int> libresIni = <int>[for (int i = 0; i < n; i++) faltanEn(i)];
    for (final MapEntry<int, int> e in movibles.entries) {
      libresIni[e.value] += actual[e.key].numeros;
    }
    final _Pasos pasos = _Pasos(topePasos);

    /// La primera combinación (en orden de preferencia) donde todos [items] caben, o nulo. Con [estricto],
    /// dos piezas de la misma persona no van en la misma fecha (ni donde ya tiene un turno fijo).
    Map<int, int>? buscar(List<int> lista, {bool estricto = true}) {
      // Los más grandes primero y, a igual tamaño, por el orden del sorteo. Quienes llevan lo mismo
      // son intercambiables: se exige que sus fechas no bajen, para no probar lo mismo en otro orden
      // (salvo las piezas atadas a una persona: esas no son intercambiables).
      final List<int> items = List<int>.of(lista)
        ..sort((int a, int b) {
          final int c = actual[b].numeros.compareTo(actual[a].numeros);
          return c != 0 ? c : rango[a]!.compareTo(rango[b]!);
        });
      final List<int> libres = List<int>.of(libresIni);
      final List<int> restante = List<int>.filled(items.length + 1, 0);
      final List<int> minimo = List<int>.filled(items.length + 1, 1 << 30);
      for (int i = items.length - 1; i >= 0; i--) {
        restante[i] = restante[i + 1] + actual[items[i]].numeros;
        minimo[i] = actual[items[i]].numeros < minimo[i + 1] ? actual[items[i]].numeros : minimo[i + 1];
      }
      int espacio = libres.fold(0, (int a, int x) => a + x);
      final List<int> elegida = List<int>.filled(items.length, -1);
      final Map<String, List<int>> usadas = <String, List<int>>{};
      bool ir(int i) {
        if (i == items.length) return true;
        if (++pasos.usados > pasos.tope) return false;
        // Lo que queda en un hueco más chico que el menor de los que faltan no sirve para nada.
        int perdido = 0;
        for (final int x in libres) {
          if (x < minimo[i]) perdido += x;
        }
        if (restante[i] > espacio - perdido) return false;
        final int k = items[i];
        final int num = actual[k].numeros;
        final bool atada = hayAtadas && atadas.contains(k);
        final bool igual = i > 0 &&
            actual[items[i - 1]].numeros == num &&
            !(hayAtadas && (atada || atadas.contains(items[i - 1])));
        final String quien = actual[k].personaId;
        for (final int f in preferencia[k]!) {
          if (libres[f] < num) continue;
          if (igual && f < elegida[i - 1]) continue;
          if (atada && estricto && ((fijas[quien]?.contains(f) ?? false) || (usadas[quien]?.contains(f) ?? false))) {
            continue;
          }
          libres[f] -= num;
          espacio -= num;
          elegida[i] = f;
          if (atada) (usadas[quien] ??= <int>[]).add(f);
          if (ir(i + 1)) return true;
          if (atada) usadas[quien]!.removeLast();
          libres[f] += num;
          espacio += num;
          if (pasos.agotado) return false;
        }
        return false;
      }

      if (!ir(0)) return null;
      return <int, int>{for (int i = 0; i < items.length; i++) items[i]: elegida[i]};
    }

    /// Primero sin repetir fecha; si no hay forma y hay piezas atadas, permitiéndolo (se juntan).
    Map<int, int>? buscarAmbas(List<int> lista) {
      final Map<int, int>? a = buscar(lista);
      if (a != null || !hayAtadas || pasos.agotado) return a;
      return buscar(lista, estricto: false);
    }

    Map<int, int>? solucion = buscarAmbas(orden);
    if (solucion == null && !pasos.agotado) {
      // Se deja fuera a los menos posibles: primero a quienes llevan más números.
      // Los fantasmas (pedidos apartados) nunca se dejan fuera.
      final List<int> exclusion = <int>[
        for (final int k in orden)
          if (k < reales && actual[k].fecha == null) k,
      ]..sort((int a, int b) {
          final int c = actual[b].numeros.compareTo(actual[a].numeros);
          return c != 0 ? c : rango[a]!.compareTo(rango[b]!);
        });
      for (int m = 1; m <= exclusion.length && !pasos.agotado; m++) {
        final Set<int> fuera = exclusion.take(m).toSet();
        solucion = buscarAmbas(<int>[
          for (final int k in orden)
            if (!fuera.contains(k)) k,
        ]);
        if (solucion != null) break;
      }
    }
    if (solucion != null) {
      // Quienes llevan lo mismo se reparten las fechas encontradas al azar de la semilla (las piezas
      // atadas a una persona se quedan donde las puso la búsqueda).
      final Map<int, List<int>> porTamano = <int, List<int>>{};
      for (final int k in orden) {
        if (solucion.containsKey(k) && !(hayAtadas && atadas.contains(k))) {
          porTamano.putIfAbsent(actual[k].numeros, () => <int>[]).add(k);
        }
      }
      final List<int> tamanos = porTamano.keys.toList()..sort();
      final Map<int, int> mezclada = <int, int>{
        if (hayAtadas)
          for (final MapEntry<int, int> e in solucion.entries)
            if (atadas.contains(e.key)) e.key: e.value,
      };
      for (final int tam in tamanos) {
        final List<int> quienes = porTamano[tam]!;
        final List<int> fechasDelGrupo = <int>[for (final int k in quienes) solucion[k]!]..sort();
        barajar(fechasDelGrupo);
        for (int i = 0; i < quienes.length; i++) {
          mezclada[quienes[i]] = fechasDelGrupo[i];
        }
      }
      solucion = mezclada;
    }
    final List<int> quedan = List<int>.of(libresIni);
    final Map<int, int> puesta = <int, int>{};
    if (solucion != null) {
      puesta.addAll(solucion);
      for (final MapEntry<int, int> e in solucion.entries) {
        quedan[e.value] -= actual[e.key].numeros;
      }
    }
    // Quien quedó fuera entra si todavía le cabe entero (o, sin búsqueda, por primer ajuste).
    // Primero se reserva sitio a los fantasmas, para que nadie ocupe el hueco de un pedido.
    final List<int> ordenFinal = <int>[
      for (final int k in orden)
        if (k >= reales) k,
      for (final int k in orden)
        if (k < reales) k,
    ];
    bool repite(int k, int f) {
      final String quien = actual[k].personaId;
      if (fijas[quien]?.contains(f) ?? false) return true;
      for (final MapEntry<int, int> e in puesta.entries) {
        if (e.key != k && e.value == f && actual[e.key].personaId == quien) return true;
      }
      return false;
    }

    for (final int k in ordenFinal) {
      if (puesta.containsKey(k)) continue;
      final bool atada = hayAtadas && atadas.contains(k);
      for (final bool estricto in atada ? const <bool>[true, false] : const <bool>[false]) {
        for (final int f in preferencia[k]!) {
          if (quedan[f] >= actual[k].numeros && !(estricto && repite(k, f))) {
            quedan[f] -= actual[k].numeros;
            puesta[k] = f;
            break;
          }
        }
        if (puesta.containsKey(k)) break;
      }
    }
    final int colocados =
        puesta.keys.where((int k) => k < reales && actual[k].fecha == null).length;
    final List<PersonaArmada> movidos = <PersonaArmada>[];
    for (final MapEntry<int, int> e in puesta.entries) {
      if (e.key >= reales) continue;
      final int? antes = movibles[e.key];
      if (antes != null && antes != e.value) {
        final PersonaArmada p = persona(actual[e.key].personaId);
        if (!movidos.contains(p)) movidos.add(p);
      }
      actual[e.key] = actual[e.key].copiar(fecha: e.value);
    }
    final List<PersonaArmada> sinLugar = <PersonaArmada>[];
    for (final int k in ordenFinal) {
      if (puesta.containsKey(k) || k >= reales || movibles.containsKey(k)) continue;
      final PersonaArmada p = persona(actual[k].personaId);
      if (!sinLugar.contains(p)) sinLugar.add(p);
    }
    final List<Puesto> finales = actual.take(reales).toList();
    return ResultadoAcomodo(_con(puestos: huboTrozos || hayAtadas ? _fundir(finales) : finales), colocados, sinLugar,
        semilla: semilla, agotado: pasos.agotado, movidos: movidos);
  }
}

/// Las cuentas de un san «por números» a partir de lo que paga cada número, lo que se reparte en
/// cada fecha y cuántas fechas hay.
class CuentasPorNumeros {
  const CuentasPorNumeros._(this.numeros, this.porFecha, this.cadaNumeroCobra, this.error,
      {this.medios = false, this.cuota = 0, required this.moneda});

  final Moneda moneda;

  /// Si el san admite medio número (entonces [cuota] y lo que cobra cada número son pares).
  final bool medios;

  /// Lo que paga cada número por fecha.
  final int cuota;

  /// Lo que paga medio número por fecha y lo que cobra.
  int get pagaMedio => cuota ~/ 2;
  int get cobraMedio => cadaNumeroCobra ~/ 2;

  /// El cupo: lo que se reparte ÷ lo que paga cada número.
  final int numeros;

  /// Números que cobran en cada fecha.
  final int porFecha;

  /// Lo que cobra cada número: cuota × fechas.
  final int cadaNumeroCobra;

  /// Por qué no cuadra, o nulo (también nulo si faltan datos: [completa] dice cuál es el caso).
  final String? error;

  bool get completa => numeros > 0;

  bool get cuadra => error == null && completa;
}

/// Función pura de la pantalla Nuevo san: [cuota] = lo que paga cada número por fecha;
/// [reparte] = lo que se reparte en cada fecha; [fechas] = cuántas fechas hay.
CuentasPorNumeros cuentasPorNumeros(int cuota, int reparte, int fechas,
    {bool medios = false, required Moneda moneda}) {
  if (cuota <= 0 || reparte <= 0 || fechas <= 0) {
    return CuentasPorNumeros._(0, 0, 0, null, moneda: moneda);
  }
  if (medios && cuota.isOdd) {
    return CuentasPorNumeros._(
        0, 0, 0, tr('Con medio número, lo que paga cada número tiene que ser par.'), moneda: moneda);
  }
  if (medios && (cuota * fechas).isOdd) {
    return CuentasPorNumeros._(
        0, 0, 0, tr('Con medio número, lo que cobra cada número tiene que ser par.'), moneda: moneda);
  }
  if (reparte % cuota != 0) {
    return CuentasPorNumeros._(
        0, 0, 0, tr('{dinero} no da números enteros de {dinero2}.', {'dinero': moneda.escribe(reparte), 'dinero2': moneda.escribe(cuota)}), moneda: moneda);
  }
  final int numeros = reparte ~/ cuota;
  if (numeros % fechas != 0) {
    int? abajo;
    int? arriba;
    for (int d = fechas - 1; d >= 2; d--) {
      if (numeros % d == 0) {
        abajo = d;
        break;
      }
    }
    for (int d = fechas + 1; d <= 60; d++) {
      if (numeros % d == 0) {
        arriba = d;
        break;
      }
    }
    final List<int> prueba = <int>[if (abajo != null) abajo, if (arriba != null) arriba];
    final String sugerencia = prueba.isEmpty
        ? ''
        : tr(' Prueba con {prueba}.', {'prueba': prueba.map((int d) => '$d').join(tr(' o con '))});
    return CuentasPorNumeros._(numeros, 0, 0,
        tr('{numeros} {v1} parejo en {fechas} fechas.{sugerencia}', {'numeros': numeros, 'v1': numeros == 1 ? tr('número no se reparte') : tr('números no se reparten'), 'fechas': fechas, 'sugerencia': sugerencia}), moneda: moneda);
  }
  return CuentasPorNumeros._(numeros, numeros ~/ fechas, cuota * fechas, null,
      medios: medios, cuota: cuota, moneda: moneda);
}

/// «Son 100 números. Cada número cobra RD$10,000. En cada fecha cobran 10 números.»
String fraseDeCuentas(CuentasPorNumeros c) {
  final String son = '${c.numeros} ${c.numeros == 1 ? tr('número') : tr('números')}';
  final String cobran = c.porFecha == 1 ? tr('cobra 1 número') : tr('cobran {porFecha} números', {'porFecha': c.porFecha});
  final String base = tr('Son {son}. Cada número cobra {dinero}. En cada fecha {cobran}.', {'son': son, 'dinero': c.moneda.escribe(c.cadaNumeroCobra), 'cobran': cobran});
  if (!c.medios) return base;
  return tr('{base} Medio número paga {dinero} por fecha y cobra {dinero2}.', {'base': base, 'dinero': c.moneda.escribe(c.pagaMedio), 'dinero2': c.moneda.escribe(c.cobraMedio)});
}

/// Una fila de la tabla del demo: quién, cuántos medios (2 = un número), en qué fecha (posición, o
/// nulo) y si se le puso el turno a mano.
typedef _FilaDemo = (Miembro, int, int?, bool);

const List<_FilaDemo> _demoCooperativa = <_FilaDemo>[
  (Gente.yokasta, 10, 0, false),
  (Gente.ana, 6, 0, false),
  (Gente.ramon, 4, 0, false),
  (Gente.massiel, 10, 1, false),
  (Gente.pedro, 10, 1, false),
  (Gente.wanda, 8, 2, false),
  (Gente.junior, 6, 2, false),
  (Gente.yudelka, 6, 2, false),
  (Gente.franklin, 10, 3, false),
  (Gente.dario, 6, 3, false),
  (Gente.altagracia, 4, 3, false),
  (Gente.rafael, 10, 4, false),
  (Gente.carolina, 10, 4, false),
  (Gente.luis, 4, null, false),
  (Gente.mildred, 8, 5, true),
  (Gente.nena, 8, 5, false),
  (Gente.kelvin, 1, 6, false),
  (GenteConta.lisbeth, 1, 6, true),
  (GenteConta.marisol, 8, 6, false),
  (GenteConta.eddy, 10, 6, false),
  (GenteConta.yaneris, 4, 7, false),
  (GenteConta.wilkin, 6, 7, false),
  (GenteConta.rosaura, 10, 7, false),
  (GenteConta.esmeralda, 4, 8, true),
  (GenteConta.anderson, 10, 8, true),
  (GenteConta.katherine, 6, null, false),
  (GenteConta.domingo, 10, null, false),
];

/// Las 10 fechas del «San de la cooperativa».
final List<DateTime> _fechasCooperativa = <DateTime>[
  DateTime(2026, 12, 17),
  DateTime(2026, 12, 24),
  DateTime(2027, 1, 12),
  DateTime(2027, 1, 28),
  DateTime(2027, 2, 12),
  DateTime(2027, 2, 28),
  DateTime(2027, 3, 12),
  DateTime(2027, 3, 28),
  DateTime(2027, 4, 12),
  DateTime(2027, 4, 28),
];

/// El demo de /armar: 8 de 10 fechas completas, la 9 con 7 de 10, la 10 vacía y dos personas sin
/// fecha. Quedan 5 de 100.
Armado armadoCooperativa() => Armado(
      fechas: _fechasCooperativa,
      personas: <PersonaArmada>[
        for (int i = 0; i < _demoCooperativa.length; i++)
          PersonaArmada(
            'p${i + 1}',
            // Una de las dos personas sin fecha no trae teléfono, para que se vea la marca.
            _demoCooperativa[i].$1 == GenteConta.domingo
                ? miembroConTelefono(_demoCooperativa[i].$1, '')
                : _demoCooperativa[i].$1,
          ),
      ],
      puestos: <Puesto>[
        for (int i = 0; i < _demoCooperativa.length; i++)
          Puesto('p${i + 1}', _demoCooperativa[i].$2, _demoCooperativa[i].$3, _demoCooperativa[i].$4),
      ],
      cupo: 200,
      porFecha: 20,
      tope: 10,
      cuota: 1000,
      escala: 2,
    );

/// Las personas del demo como participaciones, para el [San] `cooperativa`.
final List<Participacion> _gentCooperativa = <Participacion>[
  for (final _FilaDemo f in _demoCooperativa) Participacion(f.$1, f.$2),
];

/// El armado con el que abre /armar para [san]: el demo con la cooperativa; con un san traído de
/// Excel o armado antes, lo que ya tiene puesto; con uno nuevo, vacío.
///
/// Con [sinFechas] es la lista que entra al sorteo: todos con sus números y sin fecha.
Armado armadoInicial(San san, {bool sinFechas = false}) {
  if (san.id == 'cooperativa') return armadoCooperativa();
  final int cupo = san.numeros;
  final int porFecha = san.numerosPorFecha <= 0 ? 1 : san.numerosPorFecha;
  final int nFechas = cupo ~/ porFecha;
  List<DateTime> fechas = san.fechasFijas != null
      ? <DateTime>[...san.fechasFijas!]
      : fechasDePago(san.calendario!, san.primerPago!, nFechas);
  if (fechas.length < nFechas && san.calendario != null && fechas.isNotEmpty) {
    final List<DateTime> mas = fechasDePago(
        san.calendario!, fechas.last.add(const Duration(days: 1)), nFechas - fechas.length);
    fechas = <DateTime>[...fechas, ...mas];
  }
  final List<PersonaArmada> personas = <PersonaArmada>[];
  final List<Puesto> puestos = <Puesto>[];
  final List<List<Cobro>>? cobros = sinFechas ? null : san.cobrosFijos;
  int n = 0;
  final Map<String, int> pidenPorId = <String, int>{};
  for (int pi = 0; pi < san.participaciones.length; pi++) {
    final Participacion p = san.participaciones[pi];
    if (p.numeros <= 0) continue;
    final String id = 'p${++n}';
    final int? pide = sinFechas ? null : san.pedidos[pi];
    if (pide != null) pidenPorId[id] = pide;
    personas.add(PersonaArmada(id, p.miembro,
        excepcion: p.numeros > san.topeNumeros, sinApp: esSinApp(san, p.miembro)));
    int puestoEn = 0;
    if (cobros != null) {
      for (int f = 0; f < cobros.length && f < fechas.length; f++) {
        final int suyos = cobros[f]
            .where((Cobro c) => c.miembro == p.miembro)
            .fold(0, (int a, Cobro c) => a + c.numeros);
        if (suyos > 0) {
          puestos.add(Puesto(id, suyos, f, true));
          puestoEn += suyos;
        }
      }
    }
    if (p.numeros > puestoEn) puestos.add(Puesto(id, p.numeros - puestoEn));
  }
  // Quien pidió «el primero» o «el último» va a esa fecha si le caben sus números.
  if (!sinFechas && san.pedidos.isNotEmpty && fechas.isNotEmpty) {
    final List<int> libres = <int>[for (int f = 0; f < fechas.length; f++) porFecha];
    for (final Puesto s in puestos) {
      if (s.fecha != null && s.fecha! < libres.length) libres[s.fecha!] -= s.numeros;
    }
    for (int i = 0; i < puestos.length; i++) {
      final Puesto s = puestos[i];
      if (s.fecha != null) continue;
      final int? pide = pidenPorId[s.personaId];
      if (pide == null) continue;
      final int f = pide == 0 ? 0 : fechas.length - 1;
      if (libres[f] >= s.numeros) {
        libres[f] -= s.numeros;
        puestos[i] = Puesto(s.personaId, s.numeros, f, true);
      }
    }
  }
  return Armado(
    fechas: fechas,
    personas: personas,
    puestos: puestos,
    cupo: cupo,
    porFecha: porFecha,
    tope: san.topeNumeros,
    cuota: san.valorNumero,
    escala: san.escala,
    gananciaPct: san.gananciaPct,
    organizaId: <String>[
      for (final PersonaArmada p in personas)
        if (p.miembro == san.organizadora) p.id,
    ].firstOrNull,
  );
}

/// Quienes pidieron «el primero» o «el último» al traer la lista y no les cupo en esa fecha:
/// el aviso «A Fulano no le cabe en la fecha que pidió.» de cada uno.
List<String> avisosDePedidos(San san) {
  if (san.pedidos.isEmpty) return const <String>[];
  final Armado a = armadoInicial(san);
  final Map<String, int> piden = <String, int>{};
  int n = 0;
  for (int pi = 0; pi < san.participaciones.length; pi++) {
    if (san.participaciones[pi].numeros <= 0) continue;
    n++;
    if (san.pedidos.containsKey(pi)) piden['p$n'] = pi;
  }
  return <String>[
    for (final PersonaArmada p in a.personas)
      if (piden.containsKey(p.id) && a.puestos.any((Puesto s) => s.personaId == p.id && s.fecha == null))
        tr('A {nombre} no le cabe en la fecha que pidió.', {'nombre': p.nombre}),
  ];
}

/// El san ya armado: la gente con sus números y las fechas y los cobros que armó la organizadora
/// (sin azar). Quien no tiene números no entra.
San sanArmado(San base, Armado a, {String? fechaCuota, String? clave}) {
  final List<Participacion> gente = <Participacion>[
    for (final PersonaArmada p in a.personas)
      if (a.numerosDe(p.id) > 0)
        Participacion(p.miembro, a.numerosDe(p.id), recibeVia: _viaDe(base, p.miembro)),
  ];
  final List<List<Cobro>> cobros = <List<Cobro>>[
    for (int f = 0; f < a.fechas.length; f++)
      <Cobro>[
        for (final Puesto p in a.puestosEn(f)) Cobro(a.persona(p.personaId).miembro, p.numeros),
      ],
  ];
  return San(
    id: base.id,
    nombre: base.nombre,
    rol: base.rol,
    cuota: base.cuota,
    frecuencia: base.frecuencia,
    numeros: base.numeros,
    ganancia: base.ganancia,
    gananciaPct: base.gananciaPct,
    entrega: base.entrega,
    fechaCuota: fechaCuota ?? diaMes(a.fechas.first),
    proximo: base.proximo,
    tuNumero: base.tuNumero,
    administradora: base.administradora,
    turnos: base.turnos,
    cuotas: base.cuotas,
    gracia: base.gracia,
    orden: base.orden,
    ordenFecha: base.ordenFecha,
    ordenPor: base.ordenPor,
    clave: clave ?? base.clave,
    modalidad: base.modalidad,
    pagoVia: base.pagoVia,
    asignaNumeros: base.asignaNumeros,
    valorNumero: base.valorNumero,
    topeNumeros: base.topeNumeros,
    numerosPorFecha: base.numerosPorFecha,
    participaciones: gente,
    calendario: base.calendario,
    primerPago: a.fechas.first,
    cuandoRifa: base.cuandoRifa,
    diasAntesRifa: base.diasAntesRifa,
    fechasFijas: List<DateTime>.of(a.fechas),
    cobrosFijos: cobros,
    escala: base.escala,
    moneda: base.moneda,
  );
}

/// La persona del armado, distinta de [personaId], que ya tiene el teléfono [e164] (se comparan
/// en E.164: «809-555-0101» y «+1 809 555 0101» son el mismo). Nulo si nadie lo tiene.
PersonaArmada? personaConTelefono(Armado a, String personaId, String e164) {
  final String? buscado = leerCelular(e164);
  if (buscado == null) return null;
  for (final PersonaArmada p in a.personas) {
    if (p.id == personaId || p.telefono.trim().isEmpty) continue;
    if ((leerCelular(p.telefono) ?? p.telefono.trim()) == buscado) return p;
  }
  return null;
}

/// El nombre de quien ya tiene el teléfono [e164] en el armado (sin contar a [personaId]), o nulo.
String? telefonoRepetido(Armado a, String personaId, String e164) =>
    personaConTelefono(a, personaId, e164)?.nombre;

/// La misma persona con otro teléfono (o sin él).
Miembro miembroConTelefono(Miembro m, String telefono) => Miembro(
      m.nombre,
      m.corto,
      m.iniciales,
      aceptoWhatsApp: m.aceptoWhatsApp,
      avatar: m.avatar,
      telefono: telefono,
      cuenta: m.cuenta,
      // La misma persona: cambiar el celular no le cambia el identificador.
      id: m.clave,
    );

PagoVia? _viaDe(San base, Miembro m) {
  for (final Participacion p in base.participaciones) {
    if (p.miembro == m) return p.recibeVia;
  }
  return null;
}

// idiomas: fuera
/// San en formación de muestra: la organizadora (Yokasta) lo está armando. No sale en Inicio,
/// ni en Sanes, ni en Pagos: solo en /armar, donde [armadoCooperativa] trae sus fechas y su gente.
final San cooperativa = San(
  id: 'cooperativa',
  nombre: 'San de la cooperativa',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'mensual',
  numeros: 200,
  ganancia: 0,
  entrega: 100000,
  fechaCuota: '27 dic',
  proximo: 0,
  tuNumero: 0,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '',
  ordenPor: 'Yokasta R.',
  clave: 'COOP-2026',
  turnos: <Turno>[],
  cuotas: <CuotaMiembro>[],
  modalidad: ModalidadSan.porNumeros,
  pagoVia: PagoVia.directo,
  asignaNumeros: AsignaNumeros.organizadora,
  valorNumero: 1000,
  topeNumeros: 10,
  numerosPorFecha: 20,
  participaciones: _gentCooperativa,
  calendario: const Calendario(Frecuencia.mensual, <int>[27]),
  primerPago: DateTime(2026, 12, 27),
  escala: 2,
);

/// El san en formación que sale de /nuevo con «La organizadora»: solo Yokasta, con 0 números.
San sanEnFormacion(SanNuevo n) => San(
      id: 'nuevo-${n.codigo}',
      nombre: n.nombre,
      rol: n.organiza == yo ? Rol.administras : Rol.participas,
      cuota: n.cuota,
      frecuencia: n.calendario.frecuencia.name,
      numeros: n.cupo,
      ganancia: 0,
      gananciaPct: n.gananciaPct,
      entrega: n.cuota * n.participantes * n.numerosPorFecha,
      fechaCuota: fechaSinDia(n.primerPago),
      proximo: 0,
      tuNumero: 0,
      administradora: n.organiza.corto,
      gracia: n.gracia,
      orden: n.orden,
      ordenFecha: '',
      ordenPor: n.organiza.corto,
      clave: n.codigo,
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      modalidad: ModalidadSan.porNumeros,
      pagoVia: n.pagoVia,
      asignaNumeros: AsignaNumeros.organizadora,
      valorNumero: n.cuota,
      topeNumeros: n.topeNumeros,
      numerosPorFecha: n.numerosPorFecha,
      participaciones: <Participacion>[Participacion(n.organiza, 0)],
      calendario: n.calendario,
      primerPago: n.primerPago,
      escala: n.medios ? 2 : 1,
      moneda: n.moneda,
    );

/// La invitación de un san en formación (para «Invitar» desde /armar).
SanNuevo sanNuevoDeSan(San s, int ocupados, int dentro) => SanNuevo(
      nombre: s.nombre,
      cuota: s.valorNumero,
      participantes: s.numeros ~/ s.numerosPorFecha,
      calendario: s.calendario!,
      primerPago: s.primerPago!,
      organiza: s.organizadora,
      orden: s.orden,
      gracia: s.gracia,
      dentro: dentro,
      codigo: s.clave == null ? 'K7M2-QX9P' : s.clave!,
      modalidad: ModalidadSan.porNumeros,
      pagoVia: s.pagoVia,
      topeNumeros: s.topeNumeros,
      numerosPorFecha: s.numerosPorFecha,
      numerosOcupados: ocupados,
      asignaNumeros: AsignaNumeros.organizadora,
      medios: s.medios,
      gananciaPct: s.gananciaPct,
      moneda: s.moneda,
    );

// idiomas: fuera
/// «San del barrio»: igual para todos, RD\$1,000 cada sábado, se rifa en cada entrega al reunir
/// el dinero. Las tres entregas que ya hubo salen de [rifarEntrega] (ver `EstadoApp.rifasDe`).
final San _barrioBase = San(
  id: 'barrio',
  nombre: 'San del barrio',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'semanal',
  numeros: 8,
  ganancia: 0,
  entrega: 8000,
  fechaCuota: '5 dic',
  proximo: 4,
  tuNumero: 0,
  administradora: 'Yokasta R.',
  gracia: 1,
  orden: OrdenSan.rifaCadaEntrega,
  ordenFecha: '7 nov',
  ordenPor: 'Yokasta R.',
  clave: 'BARRIO',
  turnos: <Turno>[],
  cuotas: <CuotaMiembro>[],
  pagoVia: PagoVia.organizadora,
  cuandoRifa: CuandoRifa.alReunir,
  participaciones: <Participacion>[
    Participacion(Gente.yokasta, 1),
    Participacion(Gente.ana, 1),
    Participacion(Gente.ramon, 1),
    Participacion(Gente.massiel, 1),
    Participacion(Gente.pedro, 1),
    Participacion(Gente.wanda, 1),
    Participacion(Gente.junior, 1),
    Participacion(Gente.yudelka, 1),
  ],
  calendario: const Calendario(Frecuencia.semanal, <int>[6]),
  primerPago: DateTime(2026, 11, 14),
);

// idiomas: dentro

/// Solo para pruebas: reemplaza la lista de sanes de la persona (p. ej. quien no organiza ninguno).
/// Solo se lee en modo de depuración: en una app publicada no tiene ningún efecto.
@visibleForTesting
List<San>? sanesDePrueba;

/// El San de Contabilidad y el del barrio, ya con las divisiones aceptadas. Es la única puerta:
/// ninguna pantalla lee la constante cruda de la demostración.
San get contabilidad => sanPorId('contabilidad')!;
San get barrio => sanPorId('barrio')!;

/// Los sanes de la persona, en el orden de Sanes, con las divisiones de número ya aceptadas.
List<San> get sanesTodos => modoReal
    ? sanesDelServidor
    : <San>[
      for (final San s in (kDebugMode ? sanesDePrueba : null) ?? <San>[oficina, familiar, _contabilidadBase, _barrioBase])
        sanConSalidas(sanConDivisiones(s)),
    ];

/// El san de una división (por su id), o nulo. Incluye el san de la cooperativa, que no sale en
/// Sanes pero sí se arma.
San? sanDeDivision(String? id) {
  if (id == null) return null;
  if (modoReal) return sanPorId(id);
  for (final San s in sanesTodos) {
    if (s.id == id) return s;
  }
  if (id == cooperativa.id) return sanConSalidas(sanConDivisiones(cooperativa));
  // Una invitación todavía en formación: el san es de quien la hizo.
  final SanNuevo? n = sanDeInvitacion(id);
  return n == null ? null : sanEnFormacion(n);
}

/// [base] con las divisiones de número que ya aceptaron la otra persona y quien organiza:
/// quien dividió baja a su parte, la persona nueva entra con la suya y cobra en la MISMA
/// fecha. Lo que pagan y cobran entre las dos es igual a lo de antes de dividir. Sin
/// divisiones aceptadas devuelve [base] tal cual.
San sanConDivisiones(San base) {
  if (!base.porNumeros && !base.seRifa) return base;
  if (!_estadoCreado) return base;
  final List<DivisionDeNumero> hechas = estado.divisionesAceptadas(base.id);
  if (hechas.isEmpty) return base;
  final List<Participacion> gente = List<Participacion>.of(base.participaciones);
  List<List<Cobro>>? cobros = base.porNumeros ? base.cobros : null;
  for (final DivisionDeNumero d in hechas) {
    final int unidades = d.mitadesPasa * base.escala ~/ 2;
    if (unidades <= 0) continue; // nunca un miembro con 0 números
    final Miembro nuevo = estado.miembroDeDivision(d);
    final int i = gente.indexWhere((Participacion p) => p.miembro == d.contexto.de);
    if (i < 0 || gente[i].numeros < unidades) continue;
    final Participacion de = gente[i];
    if (de.numeros == unidades) {
      gente.removeAt(i);
    } else {
      gente[i] = Participacion(de.miembro, de.numeros - unidades, recibeVia: de.recibeVia);
    }
    gente.add(Participacion(nuevo, unidades, recibeVia: de.recibeVia));
    if (cobros != null) {
      cobros = <List<Cobro>>[
        for (final List<Cobro> fecha in cobros)
          <Cobro>[
            for (final Cobro c in fecha)
              if (c.miembro == d.contexto.de) ...<Cobro>[
                if (c.numeros - unidades > 0) Cobro(c.miembro, c.numeros - unidades),
                Cobro(nuevo, unidades),
              ] else
                c,
          ],
      ];
    }
  }
  return San(
    id: base.id,
    nombre: base.nombre,
    rol: base.rol,
    cuota: base.cuota,
    frecuencia: base.frecuencia,
    numeros: base.numeros,
    ganancia: base.ganancia,
    gananciaPct: base.gananciaPct,
    entrega: base.entrega,
    fechaCuota: base.fechaCuota,
    proximo: base.proximo,
    tuNumero: base.tuNumero,
    administradora: base.administradora,
    turnos: base.turnos,
    cuotas: base.cuotas,
    gracia: base.gracia,
    orden: base.orden,
    ordenFecha: base.ordenFecha,
    ordenPor: base.ordenPor,
    clave: base.clave,
    modalidad: base.modalidad,
    pagoVia: base.pagoVia,
    asignaNumeros: base.asignaNumeros,
    valorNumero: base.valorNumero,
    topeNumeros: base.topeNumeros,
    numerosPorFecha: base.numerosPorFecha,
    participaciones: gente,
    calendario: base.calendario,
    primerPago: base.primerPago,
    cuandoRifa: base.cuandoRifa,
    diasAntesRifa: base.diasAntesRifa,
    pedidos: base.pedidos,
    fechasFijas: base.fechasFijas ?? (cobros == null ? null : base.fechasCobro),
    cobrosFijos: cobros ?? base.cobrosFijos,
    escala: base.escala,
    moneda: base.moneda,
  );
}

/// [base] con las salidas ya hechas: el número y su fecha pasan a quien los tomó (en los turnos,
/// en los cobros y en lo que lleva cada quien), y quien salió ya no está. Lo que pasó antes lo
/// sigue contando el libro con [Traspaso]: quien salió pagó hasta donde pagó. Sin salidas hechas
/// devuelve [base] tal cual.
San sanConSalidas(San base) {
  if (!_estadoCreado) return base;
  final List<SalidaDeSan> hechas = estado.salidasCompletas(base.id);
  if (hechas.isEmpty) return base;
  List<Turno> turnos = base.turnos;
  List<CuotaMiembro> cuotas = base.cuotas;
  final List<Participacion> gente = List<Participacion>.of(base.participaciones);
  List<List<Cobro>>? cobros = base.porNumeros ? base.cobros : null;
  for (final SalidaDeSan s in hechas) {
    final Miembro de = s.quien;
    final Miembro a = s.tomador!;
    turnos = <Turno>[
      for (final Turno t in turnos) t.miembro == de ? Turno(t.numero, a, t.fecha) : t,
    ];
    final bool aYaEstaba = cuotas.any((CuotaMiembro c) => c.miembro == a);
    cuotas = <CuotaMiembro>[
      for (final CuotaMiembro c in cuotas)
        if (c.miembro != de)
          c
        else if (!aYaEstaba)
          CuotaMiembro(a, c.estado, c.detalle, capturaRepetida: c.capturaRepetida),
    ];
    final int i = gente.indexWhere((Participacion p) => p.miembro == de);
    if (i >= 0) {
      final Participacion quien = gente.removeAt(i);
      final int j = gente.indexWhere((Participacion p) => p.miembro == a);
      if (j >= 0) {
        gente[j] = Participacion(a, gente[j].numeros + quien.numeros, recibeVia: gente[j].recibeVia);
      } else {
        gente.add(Participacion(a, quien.numeros, recibeVia: quien.recibeVia));
      }
    }
    if (cobros != null) {
      cobros = <List<Cobro>>[
        for (final List<Cobro> fecha in cobros)
          <Cobro>[
            for (final Cobro c in fecha)
              if (c.miembro == de)
                Cobro(
                  a,
                  c.numeros + fecha.where((Cobro x) => x.miembro == a).fold(0, (int n, Cobro x) => n + x.numeros),
                )
              else if (c.miembro != a || !fecha.any((Cobro x) => x.miembro == de))
                c,
          ],
      ];
    }
  }
  return San(
    id: base.id,
    nombre: base.nombre,
    rol: base.rol,
    cuota: base.cuota,
    frecuencia: base.frecuencia,
    numeros: base.numeros,
    ganancia: base.ganancia,
    gananciaPct: base.gananciaPct,
    entrega: base.entrega,
    fechaCuota: base.fechaCuota,
    proximo: base.proximo,
    tuNumero: base.tuNumero,
    administradora: base.administradora,
    turnos: turnos,
    cuotas: cuotas,
    gracia: base.gracia,
    orden: base.orden,
    ordenFecha: base.ordenFecha,
    ordenPor: base.ordenPor,
    clave: base.clave,
    modalidad: base.modalidad,
    pagoVia: base.pagoVia,
    asignaNumeros: base.asignaNumeros,
    valorNumero: base.valorNumero,
    topeNumeros: base.topeNumeros,
    numerosPorFecha: base.numerosPorFecha,
    participaciones: gente,
    calendario: base.calendario,
    primerPago: base.primerPago,
    cuandoRifa: base.cuandoRifa,
    diasAntesRifa: base.diasAntesRifa,
    pedidos: base.pedidos,
    fechasFijas: base.fechasFijas ?? (cobros == null ? null : base.fechasCobro),
    cobrosFijos: cobros ?? base.cobrosFijos,
    escala: base.escala,
    moneda: base.moneda,
  );
}

/// Un san de demostración aparte (no sale en Sanes): siete personas a RD$1,000, ya cobró Ramón P. y
/// debe las cuotas del 15 y del 30 de noviembre. Sirve para ver la deuda en el cuadre y probar
/// «La cubro yo» sin tocar las cifras de los demás sanes.
// idiomas: fuera
const San sanDemoDeuda = San(
  id: 'demo-deuda',
  nombre: 'San de la cuadra',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'quincenal',
  numeros: 7,
  ganancia: 0,
  entrega: 7000,
  fechaCuota: '15 dic',
  proximo: 7,
  tuNumero: 7,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '1 sep',
  ordenPor: 'Yokasta R.',
  clave: 'CUAD-2026',
  turnos: <Turno>[
    Turno(1, Gente.ana, '15 sep'),
    Turno(2, Gente.ramon, '30 sep'),
    Turno(3, Gente.massiel, '15 oct'),
    Turno(4, Gente.pedro, '30 oct'),
    Turno(5, Gente.wanda, '15 nov'),
    Turno(6, Gente.junior, '30 nov'),
    Turno(7, Gente.yokasta, '15 dic'),
  ],
  cuotas: <CuotaMiembro>[
    CuotaMiembro(Gente.yokasta, EstadoCuota.propia, 'Tu propia cuota · cuenta como pagada'),
    CuotaMiembro(Gente.ana, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.ramon, EstadoCuota.atrasado, 'Debe la del 15 nov y la del 30 nov'),
    CuotaMiembro(Gente.massiel, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.pedro, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.wanda, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.junior, EstadoCuota.pendiente, 'Vence el 15 dic'),
  ],
);

// idiomas: dentro

/// Una sola regla para todo lo que es de quien organiza: el rol va por san.
bool puedeOrganizar(San san) {
  final Map<String, Rol>? deLaPrueba = kDebugMode ? rolesDePrueba : null;
  return (deLaPrueba?[san.id] ?? san.rol) == Rol.administras;
}

/// Solo para pruebas: el rol de la persona en cada san (por id), en vez del que trae el san.
/// Solo se lee en modo de depuración: en una app publicada no tiene ningún efecto.
@visibleForTesting
Map<String, Rol>? rolesDePrueba;

/// Los que administra: de aquí salen «administras N», Recordatorios y Plus.
List<San> get sanesQueAdministras => sanesTodos.where(puedeOrganizar).toList();

/// La ruta de la pantalla propia de cada san.
String rutaDeSan(San san) {
  if (modoReal) return '/san/${san.id}';
  switch (san.id) {
    case 'familiar':
      return '/san/familiar';
    case 'contabilidad':
      return '/san/contabilidad';
    case 'barrio':
      return '/san/barrio';
    default:
      return '/san/oficina';
  }
}

List<String> get idsSanesAdministrados =>
    sanesQueAdministras.map((San s) => s.id).toList();

/// «4 sanes · administras 3»: la línea de la banda de Sanes y de Perfil.
String get resumenSanes => tr('{sanesTodos} sanes · administras {sanesQueAdministras}', {'sanesTodos': sanesTodos.length, 'sanesQueAdministras': sanesQueAdministras.length});

/// Cómo se nombran los cuatro canales en una frase: «notificación y correo».
String textoCanales(List<bool> marcados) {
  final List<String> nombres = <String>[tr('notificación'), tr('correo'), 'WhatsApp', 'SMS'];
  final List<String> activos = <String>[
    for (int i = 0; i < nombres.length; i++)
      if (marcados[i]) nombres[i],
  ];
  if (activos.isEmpty) return '';
  if (activos.length == 1) return activos.first;
  return tr('{activos} y {activos2}', {'activos': activos.sublist(0, activos.length - 1).join(', '), 'activos2': activos.last});
}

/// Vista previa del recordatorio de cada san que administras.
String vistaPreviaRecordatorio(String id) {
  switch (id) {
    case 'contabilidad':
      return tr('Hola, Eddy. Te recordamos que tus 4 números del San de Contabilidad ({dinero}) vencen el dom 27 dic. Esa fecha cobran Junior M. y Ana Lucía F. — MiSan', {'dinero': contabilidad.dinero(4000)});
    case 'barrio':
      return tr('Hola, Ramón. Te recordamos que la cuota del San del barrio ({dinero}) vence el sáb 5 dic. Ese día se rifa quién recibe los {dinero2}. — MiSan', {'dinero': barrio.dinero(1000), 'dinero2': barrio.dinero(8000)});
    default:
      return tr('Hola, Darío. Te recordamos que la cuota del San de la oficina ({dinero}) vence el 15 dic. Este turno recibe Yokasta Rodríguez. — MiSan', {'dinero': oficina.dinero(2000)});
  }
}

/// La moneda del san [sanId], para las filas del servidor que solo traen el id del san (cuotas, pagos). Nula si ese
/// san no está entre los de la persona: nunca se da por hecho que es en pesos.
Moneda? monedaDe(String? sanId) => sanId == null ? null : sanPorId(sanId)?.moneda;

/// Un importe del san [sanId], con su moneda; de un san desconocido, el número solo («1,500»).
String dineroDe(String? sanId, int n) => escribirDinero(n, monedaDe(sanId));

/// La única puerta para leer un san por su id, con las divisiones aceptadas. Nulo si ese san no
/// existe (nunca se cae a otro).
San? sanPorId(String id) {
  if (modoReal) {
    for (final San s in sanesDelServidor) {
      if (s.id == id) return s;
    }
    return null;
  }
  final San? base = switch (id) {
    'oficina' => oficina,
    'familiar' => familiar,
    'contabilidad' => _contabilidadBase,
    'barrio' => _barrioBase,
    'cooperativa' => cooperativa,
    'demo-deuda' => sanDemoDeuda,
    _ => null,
  };
  return base == null ? null : sanConSalidas(sanConDivisiones(base));
}

const String _letrasClave = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Clave de sorteo de 8 caracteres con formato XXXX-XXXX (sin O, I, 0 ni 1).
String generarClave() {
  final Random r = Random();
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < 8; i++) {
    if (i == 4) b.write('-');
    b.write(_letrasClave[r.nextInt(_letrasClave.length)]);
  }
  return b.toString();
}

/// FNV-1a de 32 bits sobre los bytes UTF-8 de la clave. Sin `hashCode`.
/// Solo usa enteros de 32 bits y productos menores de 2^53: da lo mismo en Android y en la web.
int semillaDeClave(String clave) {
  int h = 0x811C9DC5;
  for (final int u in utf8.encode(clave)) {
    h = (h ^ u) & 0xFFFFFFFF;
    // h * 16777619 = (h << 24) + h * 403, porque 16777619 = 2^24 + 403.
    // Solo cuentan los 8 bits bajos de h en el corrimiento (módulo 2^32), así no hay números grandes.
    h = ((((h & 0xFF) << 24)) + h * 403) & 0xFFFFFFFF;
  }
  return h;
}

/// Generador xorshift32 propio: no depende de `Random`, que cambia entre plataformas.
class _Xorshift32 {
  _Xorshift32(int semilla) : _x = semilla == 0 ? 0x9E3779B9 : semilla & 0xFFFFFFFF;

  int _x;

  int siguiente() {
    int x = _x;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    x &= 0xFFFFFFFF;
    _x = x;
    return x;
  }
}

/// Lo que sale de volver a hacer un sorteo (0.15.8).
class RepeticionSorteo {
  const RepeticionSorteo(this.total, this.igual, this.movidos);

  /// Personas que entraron al sorteo.
  final int total;

  /// De ellas, las que salen en la misma fecha que hoy.
  final int igual;

  /// Nombres de quienes hoy están en otra fecha (o sin fecha).
  final List<String> movidos;

  /// Sin nadie que comparar nunca es «Sale igual».
  bool get saleIgual => total > 0 && movidos.isEmpty;

  String get texto => total == 0
      ? tr('No había a quién sortear: no hay nada que comparar.')
      : saleIgual
      ? tr('Sale igual: {igual} de {total} personas en la misma fecha.', {'igual': igual, 'total': total})
      : tr('Ya no sale igual: después del sorteo se movió a {movidos} '
          '{v1} a mano.', {'movidos': movidos.length, 'v1': movidos.length == 1 ? tr('persona') : tr('personas')});
}

/// Repite el sorteo sobre la lista guardada [antes] con la [clave] y lo compara con [actual]
/// (nombre de la persona → índice de su fecha hoy, o nulo si no tiene).
RepeticionSorteo repetirSorteo(Armado antes, String clave, Map<String, int?> actual) {
  final Armado re = antes.acomodar(semilla: clave).armado;
  int total = 0;
  int igual = 0;
  final List<String> movidos = <String>[];
  for (final PersonaArmada p in antes.personas) {
    if (antes.numerosDe(p.id) == 0 || antes.fechaDe(p.id) != null) continue;
    total++;
    final String nombre = p.miembro.nombre;
    if (re.fechaDe(p.id) == actual[nombre]) {
      igual++;
    } else {
      movidos.add(p.miembro.corto);
    }
  }
  return RepeticionSorteo(total, igual, movidos);
}

/// Lo que se guarda de un sorteo para poder repetirlo: la clave y la lista de antes.
class SorteoGuardado {
  const SorteoGuardado(this.clave, this.antes);

  final String clave;
  final Armado antes;
}

/// Mismo nombre + misma clave = mismo orden, en cualquier plataforma.
/// Los nombres se ordenan antes de barajar (Fisher–Yates con xorshift32).
List<String> ordenPorSorteo(List<String> nombres, String clave) {
  final List<String> lista = List<String>.of(nombres)..sort();
  final _Xorshift32 r = _Xorshift32(semillaDeClave(clave));
  for (int i = lista.length - 1; i > 0; i--) {
    final int j = r.siguiente() % (i + 1);
    final String t = lista[i];
    lista[i] = lista[j];
    lista[j] = t;
  }
  return lista;
}

enum TipoAviso { captura, confirmado, recordatorio, cambio, turno, invitacion, cancelado }

enum GrupoAviso { hoy, semana, antes }

/// Un aviso de la bandeja. [ruta] es lo relacionado que se abre al tocarlo.
class Aviso {
  const Aviso({
    required this.id,
    required this.tipo,
    required this.grupo,
    required this.texto,
    required this.hora,
    required this.cuando,
    required this.ruta,
    this.alguienRecibio = false,
  });

  /// «{X} recibió RD$…»: otra persona ya cobró (lleva el ícono de la cuenta).
  final bool alguienRecibio;

  final String id;
  final TipoAviso tipo;
  final GrupoAviso grupo;
  final String texto;

  /// Hora si es de hoy; si no, el día («ayer», «mar 1 dic»).
  final String hora;

  /// Fecha y hora reales: con ella se ordena cada grupo, de lo más reciente a lo más viejo.
  final DateTime cuando;
  final String ruta;
}

/// Una cuota de una persona en el historial de un san.
class CuotaHistorial {
  const CuotaHistorial({
    required this.fecha,
    required this.estado,
    this.conAtraso = false,
    this.confirmo,
    this.confirmadoEn,
    this.conCaptura = false,
    this.deRevision = false,
  });

  /// Se confirmó en «Confirmar pagos»: el historial dice «Pago confirmado».
  final bool deRevision;

  /// «30 sep».
  final String fecha;
  final EstadoCuota estado;

  /// Se confirmó tarde o está atrasada.
  final bool conAtraso;

  /// Quien confirmó («Ana Lucía F.» o «tú»); nulo si no se ha confirmado.
  final String? confirmo;

  /// «26 sep 9:40 a. m.».
  final String? confirmadoEn;
  final bool conCaptura;

  bool get confirmada =>
      estado == EstadoCuota.confirmado || estado == EstadoCuota.propia;
}

/// Dónde se guardaba lo de «Confirmar pagos» antes de 0.16.4 (solo se lee para pasarlo al libro).
const String claveRevisiones = 'misan.revisiones';
const int versionRevisiones = 1;

String get _horaConfirmacion => tr('hoy, 10:05 a. m.');

/// Lo que la persona va escribiendo en el registro (solo en memoria).
/// «+1 (809) •••-0123», «+34 ••• •• 56 78»: el número nacional tapado y el país a la vista.
String enmascararTelefono(String t) => celularEnmascarado(t);

/// Los pasos del registro. Cada camino (correo, Google, Apple) toma los que le tocan.
enum PasoDeRegistro { entrada, correo, celular, datos, cuenta, terminos, pin }

class DatosRegistro {
  String nombre = '';
  TipoDocumento tipoDocumento = TipoDocumento.cedula;

  /// Solo dígitos si es cédula; letras y números en mayúsculas si es pasaporte.
  String documento = '';
  String? paisPasaporte;
  String correo = '';

  /// «SMS» o «WhatsApp»: por dónde se confirma el celular (WhatsApp por defecto).
  String canalCodigo = 'WhatsApp';

  /// Cómo entró: «Google», «Apple», «Correo» o vacío si todavía no eligió.
  String via = '';

  /// El correo con el que entró (el de Google o Apple, o el que escribió).
  String correoEntrada = '';

  /// Con Google o Apple no hay paso de correo.
  bool get conCorreo => via != 'Google' && via != 'Apple';

  /// Los pasos de este camino, en orden: la única lista de la que sale «Paso n de m».
  List<PasoDeRegistro> get pasos => <PasoDeRegistro>[
        PasoDeRegistro.entrada,
        if (conCorreo) PasoDeRegistro.correo,
        PasoDeRegistro.celular,
        PasoDeRegistro.datos,
        PasoDeRegistro.cuenta,
        PasoDeRegistro.terminos,
        PasoDeRegistro.pin,
      ];

  int get totalPasos => pasos.length;

  /// El número (desde 1) de [paso] en este camino.
  int numeroDe(PasoDeRegistro paso) => pasos.indexOf(paso) + 1;

  /// El número que se confirma en el celular y todavía no se guardó: solo pasa a ser el de la
  /// persona cuando el código es correcto. Si sale sin confirmar, se borra.
  String? telefonoEnEspera;

  /// Lo que pidió en una invitación antes de tener cuenta: se envía al terminar el registro.
  PedidoPropio? pedidoPendiente;

  /// «y•••@gmail.com».
  String get correoEnmascarado {
    final int i = correoEntrada.indexOf('@');
    if (i < 1) return correoEntrada;
    return '${correoEntrada.substring(0, 1)}•••${correoEntrada.substring(i)}';
  }

  /// Empieza un registro nuevo (el san de la invitación se conserva).
  void reiniciar() {
    nombre = '';
    correo = '';
    via = '';
    correoEntrada = '';
    canalCodigo = 'WhatsApp';
    telefonoEnEspera = null;
  }

  /// Si viene de un enlace de invitación, el san al que va a entrar al terminar.
  SanNuevo? entrandoA;
}

// ---------- 0.9: plantillas y «¿Vas en el próximo?» ----------

/// El calendario de siempre de una frecuencia, para sanes que no lo traen.
Calendario calendarioDeFrecuencia(String frecuencia) {
  switch (frecuencia) {
    case 'quincenal':
      return const Calendario(Frecuencia.quincenal, <int>[15, 30]);
    case 'semanal':
      return const Calendario(Frecuencia.semanal, <int>[6]);
    default:
      return const Calendario(Frecuencia.mensual, <int>[27]);
  }
}

/// La última fecha del san (la de la última entrega).
DateTime ultimaFechaDe(San s) {
  final List<DateTime>? fijas = s.fechasFijas;
  if (fijas != null && fijas.isNotEmpty) return fijas.last;
  if (s.calendario != null && s.primerPago != null && s.nFechas > 0) {
    return fechasDePago(s.calendario!, s.primerPago!, s.nFechas).last;
  }
  if (s.turnos.isNotEmpty) return fechaDe(s.turnos.last.fecha);
  return hoy;
}

/// La siguiente fecha de la misma regla después de [ultima].
DateTime fechaSiguiente(Calendario c, DateTime ultima) =>
    fechasDePago(c, ultima.add(const Duration(days: 1)), 1).first;

/// Una persona de una plantilla: su teléfono, sus números y cómo cobra.
class IntegrantePlantilla {
  const IntegrantePlantilla(this.miembro, this.telefono, this.numeros, this.recibeVia);

  final Miembro miembro;
  final String telefono;
  final int numeros;
  final PagoVia? recibeVia;
}

/// Un san guardado para armar otro igual: reglas e integrantes.
class PlantillaSan {
  const PlantillaSan({
    required this.nombre,
    required this.modalidad,
    required this.valor,
    required this.calendario,
    required this.fechas,
    required this.porFecha,
    required this.tope,
    required this.asigna,
    required this.orden,
    required this.pagoVia,
    required this.integrantes,
    required this.ultimaFecha,
    required this.moneda,
    this.escala = 1,
    this.gananciaPct = 0,
  });

  /// Porcentaje de ganancia de quien organiza: se copia al preparar el próximo san.
  final int gananciaPct;

  /// 2 si el san del que sale admite medio número (porFecha, tope y números van en mitades).
  final int escala;

  final String nombre;
  final ModalidadSan modalidad;

  /// El próximo san hereda la moneda.
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);

  /// Valor del número (por números) o cuota (igual).
  final int valor;
  final Calendario calendario;
  final int fechas;
  final int porFecha;
  final int tope;
  final AsignaNumeros asigna;
  final OrdenSan orden;
  final PagoVia pagoVia;
  final List<IntegrantePlantilla> integrantes;

  /// La última fecha del san de origen.
  final DateTime ultimaFecha;

  bool get porNumeros => modalidad == ModalidadSan.porNumeros;
  int get cupo => fechas * porFecha;
  int get totalNumeros => integrantes.fold(0, (int a, IntegrantePlantilla i) => a + i.numeros);

  /// «mensual, el día 27», «quincenal, los 15 y 30», «semanal, los sábados».
  String get cuando {
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        return tr('quincenal, los {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.semanal:
        return tr('semanal, {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.mensual:
        return tr('mensual, {descripcion}', {'descripcion': calendario.descripcion});
    }
  }

  /// «28 personas · 100 números · mensual, el día 27 · RD$1,000 el número».
  String get detalle => porNumeros
      ? tr('{contar} · {cantidadSola} números · {cuando} · {dinero} el número', {'contar': contar(integrantes.length, tr('persona'), tr('personas')), 'cantidadSola': cantidadSola(totalNumeros, escala), 'cuando': cuando, 'dinero': dinero(valor)})
      : tr('{contar} · {cuando} · {dinero} la cuota', {'contar': contar(integrantes.length, tr('persona'), tr('personas')), 'cuando': cuando, 'dinero': dinero(valor)});

  /// «San de Contabilidad · 28 personas · 100 números · mensual, el día 27 · RD$1,000 el número».
  String get resumen => '$nombre · $detalle';
}

/// La plantilla de [san]: sus reglas y su gente, con teléfonos.
PlantillaSan plantillaDe(San san) => PlantillaSan(
      nombre: san.nombre,
      modalidad: san.modalidad,
      valor: san.valorNumero,
      calendario: san.calendario ?? calendarioDeFrecuencia(san.frecuencia),
      fechas: san.porNumeros ? san.nFechas : san.numeros,
      porFecha: san.numerosPorFecha,
      tope: san.topeNumeros,
      escala: san.escala,
      asigna: san.asignaNumeros,
      orden: san.orden,
      pagoVia: san.pagoVia,
      gananciaPct: san.gananciaPct,
      integrantes: <IntegrantePlantilla>[
        for (final Participacion p in san.participaciones)
          IntegrantePlantilla(p.miembro, p.miembro.telefono, p.numeros, p.recibeVia),
      ],
      ultimaFecha: ultimaFechaDe(san),
      moneda: san.moneda,
    );

enum TipoRespuesta { sinResponder, si, otraCantidad, no }

/// Lo que contestó una persona a «¿Vas en el próximo?».
class RespuestaRenovacion {
  const RespuestaRenovacion._(this.tipo, this.numeros);
  const RespuestaRenovacion.otraCantidad(int n) : this._(TipoRespuesta.otraCantidad, n);

  static const RespuestaRenovacion sinResponder =
      RespuestaRenovacion._(TipoRespuesta.sinResponder, 0);
  static const RespuestaRenovacion si = RespuestaRenovacion._(TipoRespuesta.si, 0);
  static const RespuestaRenovacion no = RespuestaRenovacion._(TipoRespuesta.no, 0);

  final TipoRespuesta tipo;

  /// Solo en «otra cantidad»: los números que pidió.
  final int numeros;
}

/// Cuántos contestaron cada cosa: (sí, otra cantidad, no, sin responder).
(int, int, int, int) contarRespuestas(List<RespuestaRenovacion> r) {
  int a = 0, b = 0, c = 0, d = 0;
  for (final RespuestaRenovacion x in r) {
    switch (x.tipo) {
      case TipoRespuesta.si:
        a++;
        break;
      case TipoRespuesta.otraCantidad:
        b++;
        break;
      case TipoRespuesta.no:
        c++;
        break;
      case TipoRespuesta.sinResponder:
        d++;
        break;
    }
  }
  return (a, b, c, d);
}

/// Lo que cambia al tocar. Las pantallas escuchan con ListenableBuilder.
class EstadoApp extends ChangeNotifier {
  AlmacenLocal _almacen = const AlmacenNulo();

  // ---------- El libro de movimientos (véase libro.dart): la única fuente del dinero ----------

  /// Lo escrito en el libro, por [RegistroPago.clave]. Es lo ÚNICO que se guarda del estado de los
  /// pagos: cuotas enviadas, confirmadas, «No me llegó», con otro comprobante pedido o cubiertas por
  /// quien organiza, y los pagos de las salidas y las divisiones. Todo va por identificador de
  /// persona (san, entrega, quien paga, quien recibe). Lo que no está escrito sale de la historia
  /// de muestra ([semillaDelLibro]).
  final Map<String, RegistroPago> _libro = <String, RegistroPago>{};

  /// Las personas que aparecen en el libro, por identificador (para reconocerlas al recargar).
  final Map<String, Miembro> _personasDelLibro = <String, Miembro>{};

  static const String claveLibro = 'misan.libro.v2';
  static const String _claveLibroV1 = 'misan.libro.v1';

  /// Lo escrito en el libro (sin la historia de muestra).
  List<RegistroPago> get libroEscrito => List<RegistroPago>.unmodifiable(_libro.values);

  RegistroPago? _leer(String sanId, int k, String de, String para) =>
      _libro[RegistroPago.claveDe(sanId, k, de, para)];

  /// Cómo está el pago de [de] a [para] en la entrega [k] de [san]: lo escrito o, si no hay, la
  /// historia de muestra. Nulo si no hay pago. Lo escrito para todos ([RegistroPago.todos]) vale
  /// para cualquiera a quien [de] le pague; en un san que se rifa, y a quien cobra a través de
  /// quien organiza, el pago se le hace a quien organiza.
  RegistroPago? pagoEn(San san, int k, Miembro de, Miembro para, {DateTime? fecha}) {
    final RegistroPago? escrito = _leer(san.id, k, de.clave, para.clave) ??
        _leer(san.id, k, de.clave, RegistroPago.todos) ??
        (_vaPorQuienOrganiza(san, para) ? _leer(san.id, k, de.clave, san.organizadora.clave) : null);
    if (escrito != null) return escrito;
    final DateTime? f = fecha ?? _fechaDeEntrega(san, k);
    return f == null ? null : semillaDelLibro(san, k, de, para, f);
  }

  /// La entrega en curso de [san] en este estado (en un san que se rifa, la que sigue a las rifas
  /// hechas aquí).
  int _fechaActual(San san) {
    if (!san.seRifa) return fechaActualDe(san);
    final int n = rifasDe(san).length;
    return n >= san.nFechas ? san.nFechas - 1 : n;
  }

  bool _vaPorQuienOrganiza(San san, Miembro para) =>
      para != san.organizadora &&
      (san.seRifa || (san.porNumeros && san.recibeViaDe(para) == PagoVia.organizadora));

  DateTime? _fechaDeEntrega(San san, int k) {
    final List<EntregaDelSan> es = entregasDe(san);
    return k >= 0 && k < es.length ? es[k].fecha : null;
  }

  /// El pago de [m] en la entrega [k], juntando lo que le paga a cada quien: el que va peor
  /// (no llegó, falta otro comprobante, enviado, confirmado). Nulo si alguno no tiene pago.
  RegistroPago? _pagoSuyo(San san, int k, Miembro m) {
    final List<EntregaDelSan> es = entregasDe(san);
    if (k < 0 || k >= es.length) return null;
    int rango(EstadoMovimiento e) => switch (e) {
          EstadoMovimiento.noLlego => 0,
          EstadoMovimiento.pideOtro => 1,
          EstadoMovimiento.enviado => 2,
          EstadoMovimiento.confirmado => 3,
        };
    RegistroPago? peor;
    for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[k], traspasosDe(san))) {
      if (t.$1 != m) continue;
      final RegistroPago? p = pagoEn(san, k, m, t.$2, fecha: es[k].fecha);
      if (p == null) return null;
      if (peor == null || rango(p.estado) < rango(peor.estado)) peor = p;
    }
    return peor;
  }

  /// A quién le llega lo que la persona de la sesión confirma en la entrega en curso de [san].
  Miembro _recibeEnCurso(San san) => _recibeEn(san, _fechaActual(san));

  /// A quién le llega lo que se confirma en la entrega [k] de [san]: quien organiza en un san que
  /// se rifa, la persona de la sesión en uno por números, quien cobra esa fecha en uno de turnos.
  Miembro _recibeEn(San san, int k) {
    if (san.seRifa) return san.organizadora;
    if (san.porNumeros) return yo;
    final List<EntregaDelSan> es = entregasDe(san);
    return k >= 0 && k < es.length && es[k].cobran.isNotEmpty
        ? es[k].cobran.first.$1
        : san.turnoProximo.miembro;
  }

  /// Si a la persona de la sesión le toca confirmar lo que [de] paga en la entrega [k] de [san]:
  /// solo quien recibe ese pago (o quien organiza, cuando el pago le llega a través de ella).
  bool _leTocaConfirmar(San san, int k, Miembro de) {
    if (san.seRifa) return puedeOrganizar(san);
    final List<EntregaDelSan> es = entregasDe(san);
    if (k < 0 || k >= es.length) return false;
    if (san.porNumeros) {
      if (k == _fechaActual(san)) {
        return transferenciasQueRecibe(san).any((Transferencia t) => t.de == de);
      }
      return transferenciasDeEntrega(san, es[k], traspasosDe(san)).any(((Miembro, Miembro, int) t) =>
          t.$1 == de &&
          (t.$2 == yo || (puedeOrganizar(san) && _vaPorQuienOrganiza(san, t.$2))));
    }
    // De turnos: quien recibe esa fecha es la persona de la sesión, y [de] le paga ahí.
    return de != yo && es[k].cobran.any(((Miembro, int) c) => c.$1 == yo);
  }

  /// La cuota que quien organiza le cubrió a [de] en la entrega [k] de [san], o nula. Desde que
  /// está cubierta, [de] le debe a quien la cubrió y no a quien cobra.
  RegistroPago? _cubiertaEn(San san, int k, Miembro de) {
    final RegistroPago? r = _leer(san.id, k, de.clave, RegistroPago.todos);
    return r != null && r.cubierta ? r : null;
  }

  /// El pago de [m] en la entrega en curso de [san], a quien recibe ahí.
  RegistroPago? _pagoEnCurso(San san, Miembro m) =>
      pagoEn(san, _fechaActual(san), m, _recibeEnCurso(san));

  void _conocer(Miembro m) => _personasDelLibro[m.clave] = m;

  /// La persona de [san] con ese identificador (también quien ya salió), o nula.
  Miembro? miembroDelLibro(San san, String clave) {
    if (san.organizadora.clave == clave) return san.organizadora;
    for (final Participacion p in san.participaciones) {
      if (p.miembro.clave == clave) return p.miembro;
    }
    for (final Turno t in san.turnos) {
      if (t.miembro.clave == clave) return t.miembro;
    }
    for (final Traspaso t in traspasosDe(san)) {
      if (t.de.clave == clave) return t.de;
      if (t.a.clave == clave) return t.a;
    }
    final Miembro? visto = _personasDelLibro[clave];
    if (visto != null) return visto;
    for (final Miembro m in <Miembro>[...Gente.todos, ...GenteConta.todos]) {
      if (m.clave == clave) return m;
    }
    return null;
  }

  /// Escribe en el libro cómo quedó el pago de [de] a [para] en la entrega [k] de [san]. Lo que
  /// ya traía (comprobante, cuándo lo mandó, referencia) se conserva. Una cuota cubierta no se
  /// paga a quien cobra: no se escribe nada y devuelve falso.
  bool _anotar(San san, int k, Miembro de, Miembro para, EstadoMovimiento e,
      {bool? comprobante, String? hora}) {
    if (_cubiertaEn(san, k, de) != null) return false;
    final RegistroPago? antes = pagoEn(san, k, de, para);
    final RegistroPago r = RegistroPago(
      sanId: san.id,
      entrega: k,
      de: de.clave,
      para: para.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante ?? (antes != null && !antes.cubierta && antes.comprobante),
      hora: hora ?? antes?.hora ?? '',
      referencia: antes?.referencia ?? '',
      repetido: antes?.repetido ?? false,
    );
    _libro[r.clave] = r;
    _conocer(de);
    _conocer(para);
    return true;
  }

  /// Escribe [e] para lo que [m] paga en la entrega [entrega] de [san] (la en curso si no se dice)
  /// a quien lo recibe ahí.
  bool _anotarEnCurso(San san, Miembro m, EstadoMovimiento e, {int? entrega}) {
    final int k = entrega ?? _fechaActual(san);
    return _anotar(san, k, m, _recibeEn(san, k), e);
  }

  /// Escribe [e] para [m] en la entrega [entrega] solo si a la persona de la sesión le toca
  /// confirmarlo. Falso si no le toca o si la cuota está cubierta.
  bool _confirmarSiToca(San san, Miembro m, EstadoMovimiento e, {int? entrega}) {
    final int k = entrega ?? _fechaActual(san);
    if (!_leTocaConfirmar(san, k, m)) return false;
    return _anotarEnCurso(san, m, e, entrega: k);
  }

  /// Solo para pruebas: deja escrito el pago de [m] en la entrega [k] de [sanId] (a quien le toque).
  @visibleForTesting
  void sellarParaPrueba(String sanId, int k, Miembro m, EstadoMovimiento e, DateTime cuando,
      {bool comprobante = true}) {
    final RegistroPago r = RegistroPago(
      sanId: sanId,
      entrega: k,
      de: m.clave,
      para: RegistroPago.todos,
      estado: e,
      cuando: cuando,
      comprobante: comprobante,
    );
    _libro[r.clave] = r;
    _conocer(m);
  }

  void _guardarLibro() {
    _almacen.guardar(
      claveLibro,
      jsonEncode(<String, Object?>{
        'v': 2,
        'pagos': <Object?>[for (final RegistroPago r in _libro.values) r.aJson()],
        'personas': <Object?>[for (final Miembro m in _personasDelLibro.values) miembroAJson(m)],
      }),
    );
  }

  void _leerLibro() {
    _libro.clear();
    _personasDelLibro.clear();
    _filasNoLeidas = 0;
    _libroConProblemas = false;
    _avisoLibroCerrado = false;
    final String? texto = _almacen.leer(claveLibro);
    if (texto == null) {
      _migrarGuardadosViejos();
    } else {
      _leerLibroGuardado(texto);
    }
    _pasarPagosDeSalidasViejas();
  }

  /// Una salida guardada antes de 0.16.4 con el pago enviado: el pago pasa al libro.
  void _pasarPagosDeSalidasViejas() {
    bool algo = false;
    for (int i = 0; i < _salidas.length; i++) {
      final SalidaDeSan s = _salidas[i];
      if (s.tomador == null) continue;
      final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
      if (s.estado == EstadoSalida.pagoEnviado) {
        if (_libro[clave] == null) _anotarPagoSalida(s, EstadoMovimiento.enviado, comprobante: s.comprobante);
        _salidas[i] = s.copia(estado: EstadoSalida.aceptada);
        algo = true;
      } else if (s.estado == EstadoSalida.completada && _libro[clave] == null) {
        _anotarPagoSalida(s, EstadoMovimiento.confirmado, comprobante: s.comprobante);
        algo = true;
      }
    }
    if (algo) _guardarSalidas();
  }

  /// Dónde queda la copia de un libro guardado que no se pudo leer entero (no se pisa nunca).
  static const String claveRespaldoLibro = 'misan.libro.v2.respaldo';

  /// Cuántos pagos guardados no se pudieron leer al abrir (0 si todo se leyó). Con alguno, Inicio
  /// avisa una vez y lo guardado queda copiado en [claveRespaldoLibro].
  int get filasNoLeidas => _filasNoLeidas;
  int _filasNoLeidas = 0;

  /// Lo guardado del libro no se leyó entero.
  bool get libroConProblemas => _libroConProblemas;
  bool _libroConProblemas = false;
  bool _avisoLibroCerrado = false;

  /// El aviso de Inicio: se ve una vez, hasta que se cierra.
  bool get avisoDelLibro => _libroConProblemas && !_avisoLibroCerrado;

  void cerrarAvisoDelLibro() {
    _avisoLibroCerrado = true;
    notifyListeners();
  }

  /// Lo guardado no se pudo leer entero: se copia tal cual (una sola vez) y se avisa. Nunca se
  /// borra en silencio.
  void _problemaAlLeer(String texto, int filas) {
    _libroConProblemas = true;
    _filasNoLeidas += filas;
    if (_almacen.leer(claveRespaldoLibro) == null) _almacen.guardar(claveRespaldoLibro, texto);
  }

  void _leerLibroGuardado(String texto) {
    Object? crudo;
    try {
      crudo = jsonDecode(texto);
    } catch (_) {
      _problemaAlLeer(texto, 1);
      return;
    }
    if (crudo is! Map || crudo['v'] != 2) {
      final Object? pagos = crudo is Map ? crudo['pagos'] : null;
      _problemaAlLeer(texto, pagos is List && pagos.isNotEmpty ? pagos.length : 1);
      return;
    }
    // Lo que se lee se conserva; lo que no, se cuenta.
    int malas = 0;
    final Object? personas = crudo['personas'];
    if (personas is List) {
      for (final Object? o in personas) {
        try {
          final Miembro m = miembroDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>));
          _personasDelLibro[m.clave] = m;
        } catch (_) {
          // Una persona que no se lee: sus pagos igual se leen por su identificador.
        }
      }
    }
    final Object? pagos = crudo['pagos'];
    if (pagos is List) {
      for (final Object? o in pagos) {
        final RegistroPago? r = RegistroPago.deJson(o);
        if (r == null) {
          malas++;
        } else {
          _libro[r.clave] = r;
        }
      }
    } else if (pagos != null) {
      malas++;
    }
    if (malas > 0) _problemaAlLeer(texto, malas);
  }

  /// La persona de [san] que un guardado de antes de 0.16.4 nombraba por su celular o su nombre.
  Miembro? _personaVieja(San san, String quien) {
    final List<Miembro> gente = <Miembro>[
      for (final Participacion p in san.participaciones) p.miembro,
      for (final Turno t in san.turnos) t.miembro,
    ];
    for (final Miembro m in gente) {
      if ((m.id.isNotEmpty && m.id == quien) || (m.telefono.isNotEmpty && m.telefono == quien)) return m;
    }
    // Por nombre solo si nadie más en el san se llama igual: con dos, el pago no se atribuye.
    final Set<String> conEseNombre = <String>{
      for (final Miembro m in gente)
        if (m.nombre == quien) m.clave,
    };
    if (conEseNombre.length != 1) return null;
    return gente.firstWhere((Miembro m) => m.nombre == quien);
  }

  /// Un guardado de antes de 0.16.4 (lo confirmado por nombre o por celular, y las cuotas
  /// cubiertas que vivían con las salidas) pasa al libro, por identificador, y queda guardado así.
  void _migrarGuardadosViejos() {
    bool algo = false;
    // Lo que no se puede atribuir a una sola persona (dos con el mismo nombre) no se adivina.
    int sinAtribuir = 0;
    DateTime hoy() => _soloDia(sinTerminar.hoy);
    EstadoMovimiento? estadoDe(Object? e) =>
        EstadoMovimiento.values.where((EstadoMovimiento x) => x.name == e).firstOrNull;
    void escribir(San san, int k, Miembro m, String para, EstadoMovimiento e, DateTime cuando) {
      final RegistroPago r = RegistroPago(
        sanId: san.id,
        entrega: k,
        de: m.clave,
        para: para,
        estado: e,
        cuando: cuando,
        comprobante: pagoEn(san, k, m, miembroDelLibro(san, para) ?? _recibeEnCurso(san))
                ?.comprobante ??
            false,
      );
      _libro[r.clave] = r;
      _conocer(m);
      algo = true;
    }

    // 1. Los sellos del libro de 0.16.x: «san|entrega|celular o nombre».
    try {
      final Object? crudo = jsonDecode(_almacen.leer(_claveLibroV1) ?? 'null');
      if (crudo is Map && crudo['v'] == 1 && crudo['sellos'] is Map) {
        (crudo['sellos'] as Map<Object?, Object?>).forEach((Object? k, Object? v) {
          if (k is! String || v is! Map) return;
          final List<String> partes = k.split('|');
          if (partes.length != 3) return;
          final San? san = sanPorId(partes[0]);
          final int? i = int.tryParse(partes[1]);
          final EstadoMovimiento? e = estadoDe(v['e']);
          final DateTime? c = v['c'] is String ? DateTime.tryParse(v['c']! as String) : null;
          if (san == null || i == null || e == null || c == null) return;
          final Miembro? m = _personaVieja(san, partes[2]);
          if (m == null) {
            sinAtribuir++;
          } else {
            escribir(san, i, m, RegistroPago.todos, e, c);
          }
        });
      }
    } catch (_) {
      // Un sello dañado se pierde; lo demás sigue.
    }

    // 2. Lo de «Confirmar pagos», por nombre, en la entrega en curso de cada san.
    try {
      final Object? crudo = jsonDecode(_almacen.leer(claveRevisiones) ?? 'null');
      if (crudo is Map && crudo['v'] == versionRevisiones) {
        void pasar(String sanId, Object? nombres, EstadoMovimiento e, Object? cuandos) {
          final San? san = sanPorId(sanId);
          if (san == null || nombres is! List) return;
          for (final Object? n in nombres) {
            if (n is! String) continue;
            final Miembro? m = _personaVieja(san, n);
            if (m == null) {
              sinAtribuir++;
              continue;
            }
            final Object? iso = cuandos is Map ? cuandos[n] : null;
            final DateTime c = (iso is String ? DateTime.tryParse(iso) : null) ?? hoy();
            escribir(san, _fechaActual(san), m, _recibeEnCurso(san).clave, e, c);
          }
        }

        final Object? ofi = crudo['oficina'];
        if (ofi is Map) {
          pasar(oficina.id, ofi['otro'], EstadoMovimiento.pideOtro, null);
          pasar(oficina.id, ofi['no'], EstadoMovimiento.noLlego, null);
          pasar(oficina.id, ofi['conf'], EstadoMovimiento.confirmado, null);
        }
        final Object? cuando = crudo['cuando'];
        for (final (String grupo, EstadoMovimiento e) in <(String, EstadoMovimiento)>[
          ('otro', EstadoMovimiento.pideOtro), // idiomas: no
          ('conf', EstadoMovimiento.confirmado), // idiomas: no
          ('no', EstadoMovimiento.noLlego), // idiomas: no
        ]) {
          final Object? porSan = crudo[grupo];
          if (porSan is! Map) continue;
          porSan.forEach((Object? id, Object? nombres) {
            if (id is String) pasar(id, nombres, e, cuando is Map ? cuando[id] : null);
          });
        }
      }
    } catch (_) {
      // Guardado dañado o de otra versión: se ignora.
    }

    // 3. Las cuotas cubiertas, que vivían con las salidas.
    try {
      final Object? crudo = jsonDecode(_almacen.leer(claveSalidas) ?? 'null');
      final Object? lista = crudo is Map ? crudo['cubiertas'] : null;
      if (lista is List) {
        for (final Object? o in lista) {
          if (o is! Map) continue;
          final Cubierta c = cubiertaDeJson(Map<String, Object?>.from(o));
          final San? san = sanPorId(c.sanId);
          if (san == null) continue;
          final Miembro? deudor = c.deudor.telefono.isNotEmpty
              ? _personaVieja(san, c.deudor.telefono)
              : _personaVieja(san, c.deudor.nombre);
          if (deudor == null) {
            sinAtribuir++;
            continue;
          }
          final RegistroPago r = RegistroPago(
            sanId: c.sanId,
            entrega: c.entrega,
            de: deudor.clave,
            para: RegistroPago.todos,
            estado: EstadoMovimiento.confirmado,
            cuando: c.cuando,
            cubrio: c.cubrio.clave,
            devuelta: c.pagada,
            devueltaCuando: c.pagada ? c.cuando : null,
          );
          _libro[r.clave] = r;
          _conocer(deudor);
          _conocer(c.cubrio);
          algo = true;
        }
      }
    } catch (_) {
      // Guardado dañado: se ignora.
    }
    if (sinAtribuir > 0) {
      _problemaAlLeer(
          jsonEncode(<String, Object?>{
            claveRevisiones: _almacen.leer(claveRevisiones),
            _claveLibroV1: _almacen.leer(_claveLibroV1),
            claveSalidas: _almacen.leer(claveSalidas),
          }),
          sinAtribuir);
    }
    if (algo) _guardarLibro();
  }

  /// Usa [almacen] para que lo confirmado sobreviva a recargar la página, y lee lo ya guardado.
  void usarAlmacen(AlmacenLocal almacen) {
    _almacen = almacen;
    _sinApp = null;
    _leerSorteos();
    _leerDivisiones();
    _leerSalidas();
    _leerRifas();
    _leerLibro();
    notifyListeners();
  }

  /// Borra lo confirmado solo en memoria (sin tocar lo guardado).
  void limpiarEnMemoria() {
    _libro.clear();
    _personasDelLibro.clear();
    _salidas.clear();
    _paisCelular = null;
    _sorteos.clear();
    _sinApp = null;
  }

  /// El día («3 dic») en que se escribió en el libro el pago de [m] en la entrega en curso de [san];
  /// el de hoy si no se sabe.
  String _diaConfirmado(San san, Miembro m) {
    final RegistroPago? p = _pagoEnCurso(san, m);
    return fechaSinDia(p == null || p.semilla ? sinTerminar.hoy : p.cuando);
  }

  final Set<String> _leidos = <String>{'turno-15dic', 'rafael-recibio'};
  String _telefono = '+18095550142';
  final DatosRegistro registro = DatosRegistro();
  bool _sesion = true;
  bool _invitablePorNumero = true;
  EstadoCambio _cambio = EstadoCambio.pendiente;
  bool _captura = false;
  bool _pidioCambio = false;
  final Set<String> _sanesPlus = <String>{};
  CuentaCobro _cuenta = Gente.yokasta.cuenta;
  /// Avisos a ti: notificación, correo, WhatsApp y SMS (el orden de «Por dónde»).
  final List<bool> _canales = <bool>[true, false, false, false];
  String _correo = '';
  final List<bool> _tipos = <bool>[true, true, true, true];

  // ---------- Se rifa en cada entrega ----------

  final Map<String, List<Rifa>> _rifas = <String, List<Rifa>>{};

  /// Las rifas ya hechas, de la más vieja a la más nueva. En «San del barrio» ya hubo tres
  /// (14, 21 y 28 nov), sacadas con [rifarEntrega] y su clave; la del 21 fue con papelito.
  List<Rifa> rifasDe(San san) {
    return List<Rifa>.unmodifiable(_rifas.putIfAbsent(san.id, () {
      if (san.id != 'barrio') return <Rifa>[];
      final List<Rifa> hechas = <Rifa>[];
      final List<DateTime> fechas = san.fechasCobro;
      for (int i = 0; i < 3; i++) {
        if (i == 1) {
          // La del 21 nov fue con papelito: se anotó quién salió, no se calcula.
          hechas.add(Rifa(
            fecha: fechas[i],
            salieron: const <Boleto>[Boleto(Gente.pedro, 1)],
            clave: '',
            conPapelito: true,
            anotadaPor: yo,
          ));
          continue;
        }
        final List<Boleto> resta = bolsa(san, hechas);
        final String clave = san.claveDeRifa(fechas[i], resta.length, _sufijosDeMuestra[i]);
        hechas.add(Rifa(
          fecha: fechas[i],
          salieron: rifarEntrega(bolsa: resta, cuantos: san.numerosPorFecha, clave: clave),
          clave: clave,
        ));
      }
      return hechas;
    }));
  }

  /// Sufijos escritos en los datos de las rifas de muestra (14 y 28 nov).
  static const List<String> _sufijosDeMuestra = <String>['H4TZ', '', 'R7WE'];

  /// De dónde sale el sufijo de cada rifa. En las pruebas se puede fijar.
  String Function() generadorDeSufijo = generarSufijo;

  /// Los boletos que faltan por cobrar.
  List<Boleto> bolsaDe(San san) => bolsa(san, rifasDe(san));

  /// La próxima entrega, o nulo si ya cobraron todos.
  DateTime? proximaEntrega(San san) {
    final int n = rifasDe(san).length;
    return n >= san.nFechas ? null : san.fechasCobro[n];
  }

  /// Quiénes ya le pagaron a quien organiza y ya está confirmado, para la próxima entrega (sale
  /// del libro). La cuota de quien organiza ya está contada.
  Set<Miembro> pagaronDe(San san) {
    if (!san.seRifa) return <Miembro>{for (final Participacion p in san.participaciones) p.miembro};
    final int k = _fechaActual(san);
    final Miembro org = san.organizadora;
    return <Miembro>{
      for (final Participacion p in san.participaciones)
        if (p.miembro == org ||
            pagoEn(san, k, p.miembro, org)?.estado == EstadoMovimiento.confirmado)
          p.miembro,
    };
  }

  int faltanPorPagar(San san) => san.participaciones.length - pagaronDe(san).length;

  /// Quien organiza confirma el pago de [m] («Me llegó»).
  bool confirmarPagoRifa(San san, Miembro m) {
    if (pagaronDe(san).contains(m)) return false;
    if (!_confirmarSiToca(san, m, EstadoMovimiento.confirmado)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Lo que se entregó en total en las rifas hechas.
  int entregadoEnRifas(San san) => rifasDe(san)
      .fold(0, (int a, Rifa r) => a + r.salieron.length * san.cobroPorNumero);

  bool listoParaRifar(San san) =>
      proximaEntrega(san) != null && faltanPorPagar(san) == 0 && bolsaDe(san).isNotEmpty;

  /// Rifa con la app. No se puede repetir ni deshacer: si no está lista, no hace nada.
  Rifa? rifarAhora(San san, {String? sufijo}) {
    final DateTime? fecha = proximaEntrega(san);
    if (fecha == null || !listoParaRifar(san)) return null;
    final List<Boleto> resta = bolsaDe(san);
    final String clave = san.claveDeRifa(fecha, resta.length, sufijo ?? generadorDeSufijo());
    final Rifa r = Rifa(
      fecha: fecha,
      salieron: rifarEntrega(bolsa: resta, cuantos: san.numerosPorFecha, clave: clave),
      clave: clave,
    );
    _guardarRifa(san, r);
    return r;
  }

  /// Rifa con papelito: se anota quién salió. Queda registrada con quién la anotó.
  /// En «por números» hay que anotar exactamente `numerosPorFecha` boletos distintos.
  Rifa? anotarPapelito(San san, List<Boleto> salieron) {
    final DateTime? fecha = proximaEntrega(san);
    if (fecha == null || !listoParaRifar(san)) return null;
    final List<Boleto> resta = bolsaDe(san);
    final int cuantos = san.numerosPorFecha < resta.length ? san.numerosPorFecha : resta.length;
    if (salieron.length != cuantos ||
        salieron.toSet().length != cuantos ||
        !salieron.every(resta.contains)) {
      return null;
    }
    final Rifa r = Rifa(
      fecha: fecha,
      salieron: List<Boleto>.of(salieron),
      clave: '',
      conPapelito: true,
      anotadaPor: san.organizadora,
    );
    _guardarRifa(san, r);
    return r;
  }

  void _guardarRifa(San san, Rifa r) {
    // Lo de esta entrega ya está en el libro. Los pagos de la próxima llegan simulados como
    // enviados, por confirmar (los mandaron todos); la cuota de quien organiza ya está contada.
    _rifas[san.id] = <Rifa>[...rifasDe(san), r];
    _guardarRifas();
    if (proximaEntrega(san) != null) {
      for (final Participacion p in san.participaciones) {
        if (p.miembro != san.organizadora) _anotarEnCurso(san, p.miembro, EstadoMovimiento.enviado);
      }
    }
    _guardarLibro();
    notifyListeners();
  }

  static const String claveRifas = 'misan.rifas.v1';

  /// Las rifas hechas en la app (las de muestra no se guardan: salen de su clave).
  void _guardarRifas() {
    _almacen.guardar(
      claveRifas,
      jsonEncode(<String, Object?>{
        'v': 1,
        'sanes': <String, Object?>{
          for (final MapEntry<String, List<Rifa>> e in _rifas.entries)
            e.key: <Object?>[
              for (final Rifa x in e.value.skip(e.key == 'barrio' ? 3 : 0))
                <String, Object?>{
                  'f': x.fecha.toIso8601String(),
                  'clave': x.clave,
                  'papelito': x.conPapelito,
                  if (x.anotadaPor != null) 'anoto': miembroAJson(x.anotadaPor!),
                  'salieron': <Object?>[
                    for (final Boleto b in x.salieron)
                      <String, Object?>{'n': b.n, ...miembroAJson(b.miembro)},
                  ],
                },
            ],
        },
      }),
    );
  }

  void _leerRifas() {
    _rifas.clear();
    final String? texto = _almacen.leer(claveRifas);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['sanes'] is! Map) return;
      (crudo['sanes'] as Map<Object?, Object?>).forEach((Object? id, Object? lista) {
        if (id is! String || lista is! List) return;
        final San? san = sanPorId(id);
        if (san == null) return;
        final List<Rifa> hechas = <Rifa>[...rifasDe(san)];
        for (final Object? o in lista) {
          final Map<String, Object?> j = Map<String, Object?>.from(o! as Map<Object?, Object?>);
          hechas.add(Rifa(
            fecha: DateTime.parse(j['f']! as String),
            clave: j['clave']! as String,
            conPapelito: j['papelito'] == true,
            anotadaPor: j['anoto'] == null
                ? null
                : miembroDeJson(Map<String, Object?>.from(j['anoto']! as Map<Object?, Object?>)),
            salieron: <Boleto>[
              for (final Object? b in j['salieron']! as List<Object?>)
                Boleto(
                  _deLaRifa(san, Map<String, Object?>.from(b! as Map<Object?, Object?>)),
                  (b as Map<Object?, Object?>)['n']! as int,
                ),
            ],
          ));
        }
        _rifas[id] = hechas;
      });
    } catch (_) {
      // Guardado dañado: se ignora y se empieza con las rifas de muestra.
      _rifas.clear();
    }
  }

  /// La persona del san que salió en una rifa guardada (la misma del san, no una copia).
  Miembro _deLaRifa(San san, Map<String, Object?> j) {
    final Miembro m = miembroDeJson(j);
    for (final Participacion p in san.participaciones) {
      if (p.miembro.clave == m.clave) return p.miembro;
    }
    return m;
  }

  /// Avisos de la bandeja por las rifas hechas en esta sesión.
  List<Aviso> get _avisosDeRifa {
    final List<Rifa> hechas = rifasDe(barrio);
    final List<Aviso> r = <Aviso>[];
    for (int i = 3; i < hechas.length; i++) {
      final Rifa x = hechas[i];
      r.add(Aviso(
        id: 'rifa-${x.fecha.month}-${x.fecha.day}',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.hoy,
        texto: tr('Salió {salieron} '
            'en la rifa del {fechaCorta}', {'salieron': x.salieron.map((Boleto b) => b.miembro.corto).join(tr(' y ')), 'fechaCorta': fechaCorta(x.fecha)}),
        hora: tr('ahora'),
        cuando: DateTime(2026, 12, 3, 23, 59),
        ruta: '/san/barrio',
      ));
    }
    return r;
  }

  // ---------- Cuotas de un san de turnos: vistas del libro ----------

  /// Las cuotas de la entrega en curso de un san de turnos, una por persona, calculadas del libro
  /// con la estructura vigente del san ([sanPorId]: con las salidas ya hechas). Vacío en los
  /// sanes por números y en los que se rifan. Atrasado es quien tiene cuotas vencidas sin pagar
  /// ([deudasDe]), también la que quien organiza le cubrió y todavía no le paga.
  List<CuotaMiembro> cuotasDe(San san) {
    if (san.porNumeros || san.seRifa) return <CuotaMiembro>[];
    final List<EntregaDelSan> entregas = entregasDe(san);
    final int k = _fechaActual(san);
    if (k < 0 || k >= entregas.length) return <CuotaMiembro>[];
    final EntregaDelSan e = entregas[k];
    final Miembro recibe = _recibeEnCurso(san);
    final List<Miembro> gente = <Miembro>[];
    void sumar(Miembro m) {
      if (!gente.any((Miembro x) => x.clave == m.clave)) gente.add(m);
    }

    for (final CuotaMiembro c in san.cuotas) {
      sumar(c.miembro);
    }
    for (final Participacion p in san.participaciones) {
      if (p.numeros > 0) sumar(p.miembro);
    }
    // Quien ya salió no está: sus cuotas viejas siguen en el cuadre, no en Cuotas.
    final Set<String> estan = <String>{
      for (final Participacion p in san.participaciones)
        if (p.numeros > 0) p.miembro.clave,
    };
    gente.removeWhere((Miembro m) => !estan.contains(m.clave));
    return <CuotaMiembro>[
      for (final Miembro m in gente) _cuotaDe(san, k, e, m, recibe),
    ];
  }

  CuotaMiembro _cuotaDe(San san, int k, EntregaDelSan e, Miembro m, Miembro recibe) {
    if (m.clave == recibe.clave) {
      return CuotaMiembro(
          m,
          EstadoCuota.propia,
          m == yo
              ? tr('Tu propia cuota · cuenta como pagada')
              : tr('Cobra en esta fecha · su cuota se descuenta de lo que cobra'));
    }
    // Cubierta en esta entrega: a quien cobra ya le llegó; la persona le debe a quien la cubrió.
    final RegistroPago? cubierta = _cubiertaEn(san, k, m);
    if (cubierta != null) {
      final Miembro? quien = miembroDelLibro(san, cubierta.cubrio);
      return CuotaMiembro(m, EstadoCuota.confirmado, tr('La cubrió {v1}', {'v1': quien?.corto ?? tr('quien organiza')}));
    }
    final RegistroPago? p = pagoEn(san, k, m, recibe, fecha: e.fecha);
    if (p != null && !p.cubierta) {
      switch (p.estado) {
        case EstadoMovimiento.confirmado:
          return CuotaMiembro(
              m, EstadoCuota.confirmado, p.nota.isNotEmpty ? p.nota : tr('Confirmado {horaConfirmacion}', {'horaConfirmacion': _horaConfirmacion}));
        case EstadoMovimiento.enviado:
          return CuotaMiembro(
            m,
            EstadoCuota.porConfirmar,
            p.nota.isNotEmpty ? p.nota : tr('Envió el {fechaSinDia}', {'fechaSinDia': fechaSinDia(p.cuando)}),
            capturaRepetida: p.repetido,
          );
        case EstadoMovimiento.noLlego:
          return CuotaMiembro(m, EstadoCuota.noLlego, tr('Marcado {horaConfirmacion}', {'horaConfirmacion': _horaConfirmacion}));
        case EstadoMovimiento.pideOtro:
          return CuotaMiembro(m, EstadoCuota.pendiente, tr('Le pediste otro comprobante'));
      }
    }
    final List<DeudaDeCuota> deudas = deudasDe(san, m);
    if (p != null && p.cubierta && p.devuelta && deudas.isEmpty) {
      return CuotaMiembro(m, EstadoCuota.confirmado, tr('Le pagó a quien cubrió su cuota'));
    }
    final String esta = tr('la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(e.fecha)});
    if (deudas.isEmpty) return CuotaMiembro(m, EstadoCuota.pendiente, tr('Vence el {fechaSinDia}', {'fechaSinDia': fechaSinDia(e.fecha)}));
    final List<String> partes = <String>[
      for (final DeudaDeCuota d in deudas)
        if (d.cubiertaPor == null)
          tr('la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(d.fecha)})
        else
          tr('la del {fechaSinDia} (la cubrió {corto})', {'fechaSinDia': fechaSinDia(d.fecha), 'corto': d.cubiertaPor!.corto}),
      if (!deudas.any((DeudaDeCuota d) => d.entrega == k)) esta,
    ];
    final String lista = partes.length == 1
        ? partes.first
        : tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
    return CuotaMiembro(m, EstadoCuota.atrasado, tr('Debe {lista}', {'lista': lista}));
  }

  /// El San de la oficina como está hoy (con las salidas ya hechas).
  San get _oficina => sanPorId(oficina.id) ?? oficina;

  List<CuotaMiembro> get cuotasOficina => cuotasDe(_oficina);

  int _contarEn(San san, bool Function(EstadoCuota e) f) =>
      cuotasDe(san).where((CuotaMiembro c) => f(c.estado)).length;

  /// Confirmadas más la propia (que cuenta como pagada).
  int get confirmadosOficina =>
      _contarEn(_oficina, (EstadoCuota e) => e == EstadoCuota.confirmado || e == EstadoCuota.propia);

  /// Lo que ya te llegó de los demás en la oficina (sin tu propia cuota, que no se paga a ti misma).
  /// Con ganancia, ya sin ella: es lo que cuenta para lo que te llega.
  int get llegadoOficina => cuentaDeFecha(_oficina, cuotasOficina).confirmadoNeto;

  int get porConfirmarOficina => porConfirmarDe(_oficina);

  int porConfirmarDe(San san) => _contarEn(san, (EstadoCuota e) => e == EstadoCuota.porConfirmar);

  /// Pendientes, atrasadas y las que no llegaron.
  int get debenOficina => debenDe(_oficina);

  int debenDe(San san) => _contarEn(san, (EstadoCuota e) =>
      e == EstadoCuota.pendiente || e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);

  /// Atrasadas y las que no llegaron, en un san de turnos.
  int atrasadosDe(San san) =>
      _contarEn(san, (EstadoCuota e) => e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);

  /// Confirma la cuota de [m] en la quincena en curso del San de la oficina.
  /// Solo quien recibe esa cuota; falso si no le toca o si la cuota está cubierta.
  bool confirmarPago(Miembro m) {
    if (_pagoEnCurso(_oficina, m)?.estado == EstadoMovimiento.confirmado) return false;
    if (!_confirmarSiToca(_oficina, m, EstadoMovimiento.confirmado)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Los pagos de [san] que quien recibe revisa en «Confirmar pagos» (los tres tipos de san), con
  /// lo ya confirmado, lo que no llegó y lo que falta por revisar. Todo sale del libro.
  List<PagoRevisable> pagosParaRevisar(San san) {
    // Solo los pagos que le llegan a la persona de la sesión; nunca la lista de todos.
    if (!puedeConfirmar(san)) return <PagoRevisable>[];
    final int k = _fechaActual(san);
    final Miembro recibe = _recibeEnCurso(san);
    if (san.seRifa) {
      return <PagoRevisable>[
        for (final Participacion p in san.participaciones)
          if (p.miembro == san.organizadora)
            PagoRevisable(de: p.miembro, monto: san.cuotaDe(p.miembro), estado: EstadoRevision.propia)
          else
            _revisable(p.miembro, san.cuotaDe(p.miembro), pagoEn(san, k, p.miembro, recibe)),
      ];
    }
    if (san.porNumeros) {
      return <PagoRevisable>[
        for (final Transferencia t in transferenciasQueRecibe(san))
          _revisable(t.de, t.monto, pagoEn(san, k, t.de, recibe)),
      ];
    }
    // San de turnos: los pagos que le mandaron a quien cobra (lo confirmado de la historia no se
    // revisa otra vez).
    final List<EntregaDelSan> entregas = entregasDe(san);
    if (k < 0 || k >= entregas.length) return <PagoRevisable>[];
    final List<PagoRevisable> r = <PagoRevisable>[];
    for (final CuotaMiembro c in cuotasDe(san)) {
      if (c.estado == EstadoCuota.propia) continue;
      final RegistroPago? p = pagoEn(san, k, c.miembro, recibe, fecha: entregas[k].fecha);
      if (p == null || p.cubierta || (p.semilla && p.estado == EstadoMovimiento.confirmado)) continue;
      final PagoRevisable x = _revisable(c.miembro, san.cuotaDe(c.miembro), p);
      r.add(PagoRevisable(
        de: x.de,
        monto: x.monto,
        estado: x.estado,
        tieneComprobante: x.tieneComprobante,
        cuando: x.cuando,
        referencia: x.referencia,
        repetido: p.repetido,
        usadaEn: p.repetido ? _fechaAnterior(san) : '',
        pidioOtro: x.pidioOtro,
      ));
    }
    return r;
  }

  PagoRevisable _revisable(Miembro m, int monto, RegistroPago? p) => PagoRevisable(
        de: m,
        monto: monto,
        estado: switch (p?.estado) {
          EstadoMovimiento.confirmado => EstadoRevision.confirmado,
          EstadoMovimiento.noLlego => EstadoRevision.noLlego,
          _ => EstadoRevision.porRevisar,
        },
        tieneComprobante: p?.comprobante ?? false,
        cuando: p?.hora ?? '',
        referencia: p?.referencia ?? '',
        pidioOtro: p?.estado == EstadoMovimiento.pideOtro,
      );

  /// Guarda en el libro lo que se confirmó al final de «Confirmar pagos»: los que [llegaron]
  /// quedan confirmados y los que [noLlegaron] quedan como no llegados (y se les avisa). Va por
  /// persona y por san: nunca toca a otra persona que se llame igual.
  /// [entrega] es la de esos pagos (la en curso si no se dice; una atrasada, la suya). Solo
  /// escribe lo que le toca confirmar a la persona de la sesión y nunca sobre una cuota cubierta:
  /// devuelve falso si algo no se escribió.
  bool confirmarRevision(San san,
      {required Iterable<Miembro> llegaron, required Iterable<Miembro> noLlegaron, int? entrega}) {
    bool todo = true;
    for (final Miembro m in llegaron) {
      todo = _confirmarSiToca(san, m, EstadoMovimiento.confirmado, entrega: entrega) && todo;
    }
    for (final Miembro m in noLlegaron) {
      todo = _confirmarSiToca(san, m, EstadoMovimiento.noLlego, entrega: entrega) && todo;
    }
    _guardarLibro();
    notifyListeners();
    return todo;
  }

  /// Quien recibe le pide otro comprobante a [m]: el pago sigue por revisar.
  bool pedirOtroComprobante(San san, Miembro m, {int? entrega}) {
    if (!_confirmarSiToca(san, m, EstadoMovimiento.pideOtro, entrega: entrega)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Pagar una cuota atrasada en SU entrega [k], a quien cobró esa fecha: queda enviada, por
  /// confirmar. Solo la paga quien la debe ([de], la persona de la sesión si no se dice;
  /// [comoQuienPaga] es para la demostración). Falso si no está atrasada o está cubierta.
  bool pagarCuotaAtrasada(San san, int k,
      {Miembro? de, bool comoQuienPaga = false, bool comprobante = true}) {
    de ??= yo;
    if (de != yo && !comoQuienPaga) return false;
    if (_cubiertaEn(san, k, de) != null) return false;
    final List<DeudaDeCuota> deudas = <DeudaDeCuota>[
      for (final DeudaDeCuota d in deudasDe(san, de))
        if (d.entrega == k && d.cubierta == null) d,
    ];
    if (deudas.isEmpty) return false;
    for (final DeudaDeCuota d in deudas) {
      _anotar(san, k, de, d.para, EstadoMovimiento.enviado, comprobante: comprobante);
    }
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Las cuotas atrasadas que le mandaron a la persona de la sesión, cada una en su entrega
  /// («Cuota del 15 nov · atrasada»), para confirmarlas o marcar que no llegaron.
  List<PagoRevisable> pagosAtrasadosParaRevisar(San san) {
    final List<EntregaDelSan> es = entregasDe(san);
    final int actual = _fechaActual(san);
    final List<PagoRevisable> r = <PagoRevisable>[];
    for (final EntregaDelSan e in es) {
      if (e.indice >= actual) break;
      for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasosDe(san))) {
        if (!_leTocaConfirmar(san, e.indice, t.$1)) continue;
        final RegistroPago? p = pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
        if (p == null || p.semilla || p.cubierta) continue;
        if (p.estado == EstadoMovimiento.confirmado) continue;
        final PagoRevisable x = _revisable(t.$1, t.$3, p);
        r.add(PagoRevisable(
          de: x.de,
          monto: x.monto,
          estado: x.estado,
          tieneComprobante: x.tieneComprobante,
          cuando: x.cuando,
          referencia: x.referencia,
          pidioOtro: x.pidioOtro,
          entrega: e.indice,
          etiqueta: tr('Cuota del {fechaSinDia} · atrasada', {'fechaSinDia': fechaSinDia(e.fecha)}),
        ));
      }
    }
    return r;
  }

  /// La fecha de la cuota anterior a la próxima de [san] («30 nov»), de sus turnos.
  static String _fechaAnterior(San san) {
    final int i = san.turnos.indexWhere((Turno t) => t.numero == san.proximo - 1);
    return i < 0 ? '' : san.turnos[i].fecha;
  }

  /// Las cuotas de fechas pasadas que la persona de la sesión debe o ya envió sin confirmar,
  /// de todos sus sanes. Solo lee el libro.
  List<CuotaAtrasadaYo> cuotasAtrasadasDeYokasta({Iterable<San>? sanes}) {
    final List<CuotaAtrasadaYo> r = <CuotaAtrasadaYo>[];
    for (final San san in sanes ?? sanesTodos) {
      final int actual = _fechaActual(san);
      for (final DeudaDeCuota d in deudasDe(san, yo)) {
        if (d.cubierta != null || d.entrega >= actual) continue;
        r.add(CuotaAtrasadaYo(
            san: san, entrega: d.entrega, fecha: d.fecha, para: d.para, monto: d.monto, enviada: false));
      }
      for (final EntregaDelSan e in entregasDe(san)) {
        if (e.indice >= actual) break;
        for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasosDe(san))) {
          if (t.$1 != yo) continue;
          final RegistroPago? p = pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
          if (p == null || p.semilla || p.cubierta || p.estado != EstadoMovimiento.enviado) continue;
          r.add(CuotaAtrasadaYo(
              san: san, entrega: e.indice, fecha: e.fecha, para: t.$2, monto: t.$3, enviada: true));
        }
      }
    }
    return r;
  }

  /// Cómo quedó el pago de [m] en [san] después de «Confirmar pagos»; nulo si no se ha tocado.
  EstadoRevision? revisionDe(San san, Miembro m) {
    final RegistroPago? p = _pagoEnCurso(san, m);
    if (p == null || p.semilla || p.cubierta) return null;
    return switch (p.estado) {
      EstadoMovimiento.confirmado => EstadoRevision.confirmado,
      EstadoMovimiento.noLlego => EstadoRevision.noLlego,
      _ => null,
    };
  }

  /// Lo que paga [m] en la próxima fecha de [san], para los avisos.
  int _montoDe(San san, Miembro m) {
    if (san.porNumeros) {
      return planDePagos(san: san, cobranEsaFecha: san.cobros[san.proximaFecha])
          .where((Transferencia t) => t.de == m && t.para == yo)
          .fold(0, (int a, Transferencia t) => a + t.monto);
    }
    return san.cuotaDe(m);
  }

  /// Cuánto de lo que te llega en la próxima fecha de [san] ya está confirmado. Nulo si no te
  /// llega nada ahí.
  AvanceDeCobro? avanceDe(San san) {
    if (!puedeConfirmar(san)) return null;
    if (san.seRifa || san.porNumeros) {
      final List<PagoRevisable> pagos =
          pagosParaRevisar(san).where((PagoRevisable p) => !p.propia).toList();
      if (pagos.isEmpty) return null;
      // Con ganancia, lo que te llega es lo que pagan los demás menos lo que le pasas a quien organiza.
      final int ganancia = san.porNumeros
          ? (desgloseDeCobro(san, yo, san.proximaFecha)?.ganancia ?? 0)
          : 0;
      int sinGanancia(int v) => v > ganancia ? v - ganancia : 0;
      return AvanceDeCobro(
        moneda: san.moneda,
        total: sinGanancia(pagos.fold(0, (int a, PagoRevisable p) => a + p.monto)),
        confirmado: sinGanancia(pagos
            .where((PagoRevisable p) => p.estado == EstadoRevision.confirmado)
            .fold(0, (int a, PagoRevisable p) => a + p.monto)),
      );
    }
    final DesgloseCobro? d = desgloseTuyo(san);
    if (d == null) return null;
    return AvanceDeCobro(
        total: d.neto, confirmado: cuentaDeFecha(san, cuotasDe(san)).confirmadoNeto, moneda: san.moneda);
  }

  /// Los avisos que recibiría cada persona cuando confirmas o marcas sus pagos (demostración).
  List<Aviso> get _avisosDeRevision {
    final DateTime h = sinTerminar.hoy;
    final List<Aviso> r = <Aviso>[];
    final Map<String, San> sanes = <String, San>{
      for (final San s in <San>[oficina, barrio, ...sanesTodos]) s.id: sanPorId(s.id) ?? s,
    };
    for (final San san in sanes.values) {
      final int k = _fechaActual(san);
      final Set<String> vistos = <String>{};
      for (final RegistroPago x in _libro.values) {
        if (x.sanId != san.id || x.entrega != k || x.tramite.isNotEmpty || x.cubierta) continue;
        if (!vistos.add(x.de)) continue;
        final Miembro? m = miembroDelLibro(san, x.de);
        if (m == null) continue;
        final String quien = m.corto;
        final String pago = tr('su pago de {dinero} en «{nombre}»', {'dinero': san.dinero(_montoDe(san, m)), 'nombre': san.nombre});
        final String texto;
        final TipoAviso tipo;
        if (x.estado == EstadoMovimiento.confirmado) {
          texto = tr('Le avisamos a {quien}: {pago} fue confirmado.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.confirmado;
        } else if (x.estado == EstadoMovimiento.noLlego) {
          texto = tr('Le avisamos a {quien}: {pago} no llegó. Puede volver a mandar el comprobante.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.captura;
        } else if (x.estado == EstadoMovimiento.pideOtro) {
          texto = tr('Le avisamos a {quien}: falta otro comprobante de {pago}.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.captura;
        } else {
          continue;
        }
        r.add(Aviso(
          id: 'revision-${san.id}-${m.clave}',
          tipo: tipo,
          grupo: GrupoAviso.hoy,
          texto: texto,
          hora: tr('ahora'),
          cuando: DateTime(h.year, h.month, h.day, 23, 58),
          ruta: rutaDeSan(san),
        ));
      }
    }
    return r;
  }

  /// La fila del historial de [m] en [san] para la fecha [fecha] si «Confirmar pagos» la tocó.
  CuotaHistorial? _filaDeRevision(San san, Miembro m, String fecha) {
    switch (revisionDe(san, m)) {
      case EstadoRevision.confirmado:
        return CuotaHistorial(
          fecha: fecha,
          estado: EstadoCuota.confirmado,
          confirmo: 'tú', // idiomas: no
          confirmadoEn: _diaConfirmado(san, m),
          conCaptura: true,
          deRevision: true,
        );
      case EstadoRevision.noLlego:
        return CuotaHistorial(fecha: fecha, estado: EstadoCuota.noLlego, conCaptura: true);
      default:
        return null;
    }
  }

  /// Borra lo confirmado en «Confirmar pagos» (para las pruebas).
  void limpiarRevisiones() {
    limpiarEnMemoria();
    _guardarLibro();
  }

  /// Deshace lo que se escribió de la cuota de [m] en la quincena en curso de la oficina.
  void deshacerConfirmacion(Miembro m) {
    final San san = _oficina;
    if (!_leTocaConfirmar(san, _fechaActual(san), m)) return;
    _libro.remove(RegistroPago.claveDe(
        san.id, _fechaActual(san), m.clave, _recibeEnCurso(san).clave));
    _guardarLibro();
    notifyListeners();
  }

  bool marcarNoLlego(Miembro m) {
    if (!_confirmarSiToca(_oficina, m, EstadoMovimiento.noLlego)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Quien recibe le pide otra captura a quien pagó: la cuota vuelve a pendiente.
  bool pedirOtraCaptura(Miembro m) {
    if (!_confirmarSiToca(_oficina, m, EstadoMovimiento.pideOtro)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  // ---------- Cambio de turno 8 <-> 9 ----------

  EstadoCambio get cambio => _cambio;

  void aprobarCambio() {
    _cambio = EstadoCambio.aprobado;
    notifyListeners();
  }

  void rechazarCambio() {
    _cambio = EstadoCambio.rechazado;
    notifyListeners();
  }

  void reponerCambio() {
    _cambio = EstadoCambio.pendiente;
    notifyListeners();
  }

  List<Turno> turnosDe(San san) {
    if (san.id != 'oficina' || _cambio != EstadoCambio.aprobado) return san.turnos;
    return san.turnos.map((Turno t) {
      if (t.numero == 8) return Turno(8, Gente.franklin, t.fecha);
      if (t.numero == 9) return Turno(9, Gente.yudelka, t.fecha);
      return t;
    }).toList();
  }

  // ---------- Tu cuota del san familiar ----------

  /// El San familiar como está hoy.
  San get _familiar => sanPorId(familiar.id) ?? familiar;

  /// Tu pago de la entrega en curso del San familiar, tal como está en el libro.
  PagoFamiliar get pagoFamiliar {
    final RegistroPago? p = _pagoEnCurso(_familiar, yo);
    if (p == null || p.cubierta) return PagoFamiliar.pendiente;
    return switch (p.estado) {
      EstadoMovimiento.confirmado => PagoFamiliar.confirmado,
      EstadoMovimiento.enviado => PagoFamiliar.enviado,
      _ => PagoFamiliar.pendiente,
    };
  }

  bool get esperando => pagoFamiliar == PagoFamiliar.enviado;

  /// Si ya adjuntaste el comprobante (antes de mandar el pago, o el que va con él).
  bool get capturaAdjunta =>
      _captura || (_pagoEnCurso(_familiar, yo)?.comprobante ?? false);

  void adjuntarCaptura() {
    _captura = true;
    notifyListeners();
  }

  /// Mandas tu cuota: queda en el libro como enviada, con o sin comprobante.
  void enviarPagoFamiliar() {
    final San san = _familiar;
    _anotar(san, _fechaActual(san), yo, _recibeEnCurso(san), EstadoMovimiento.enviado,
        comprobante: _captura);
    _guardarLibro();
    notifyListeners();
  }

  /// Simula que Carolina M. confirma tu pago (no hay servidor en esta maqueta).
  void simularConfirmacionFamiliar() {
    _anotarEnCurso(_familiar, yo, EstadoMovimiento.confirmado);
    _guardarLibro();
    notifyListeners();
  }

  // ---------- Solicitud de cambio de turno en el san familiar ----------

  bool get pidioCambio => _pidioCambio;

  void pedirCambio() {
    _pidioCambio = true;
    notifyListeners();
  }

  void cancelarPedidoCambio() {
    _pidioCambio = false;
    notifyListeners();
  }

  // ---------- 0.20: personas «sin la app» ----------

  static const String claveSinApp = 'misan.sinapp.v1';

  /// Lo que quien organiza cambió a mano («Ahora tiene la app» / «La llevo yo»), por «san|persona».
  Map<String, bool>? _sinApp;

  Map<String, bool> get _sinAppLeido {
    final Map<String, bool>? ya = _sinApp;
    if (ya != null) return ya;
    final Map<String, bool> m = <String, bool>{};
    try {
      final Object? j = jsonDecode(_almacen.leer(claveSinApp) ?? 'null');
      if (j is Map) {
        for (final MapEntry<Object?, Object?> e in j.entries) {
          if (e.key is String && e.value is bool) m[e.key! as String] = e.value! as bool;
        }
      }
    } on FormatException {
      // Un guardado que no se entiende se ignora.
    }
    return _sinApp = m;
  }

  /// La muestra: en el San familiar, Nena no usa la app (la lleva quien organiza).
  static const Set<String> _sinAppDeMuestra = <String>{'familiar|g-nena'};

  /// Si [m] no usa la app en el san [sanId]: lo cambiado a mano, lo puesto al armar o la muestra.
  bool esSinApp(String sanId, Miembro m) {
    final bool? aMano = _sinAppLeido['$sanId|${m.clave}'];
    if (aMano != null) return aMano;
    final Armado? a = _armados[sanId];
    if (a != null) {
      for (final PersonaArmada p in a.personas) {
        if (p.miembro.clave == m.clave) return p.sinApp;
      }
    }
    return _sinAppDeMuestra.contains('$sanId|${m.clave}');
  }

  /// «Ahora tiene la app» (falso) o «La llevo yo» (verdadero).
  void ponerSinApp(String sanId, Miembro m, bool si) {
    _sinAppLeido['$sanId|${m.clave}'] = si;
    _almacen.guardar(claveSinApp, jsonEncode(_sinAppLeido));
    notifyListeners();
  }

  /// Quien organiza anota que [m] (sin la app) ya le pagó la cuota de la fecha en curso.
  void anotarPagoPor(San san, Miembro m) {
    final int k = _fechaActual(san);
    final RegistroPago r = RegistroPago(
      sanId: san.id,
      entrega: k,
      de: m.clave,
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: _soloDia(sinTerminar.hoy),
      anotadoPor: yo.clave,
    );
    _libro[r.clave] = r;
    _conocer(m);
    _guardarLibro();
    notifyListeners();
  }

  /// Quién anotó el pago de [m] en la fecha en curso de [san] (su nombre corto), o nulo.
  String? anotadoPorEnCurso(San san, Miembro m) {
    final int k = _fechaActual(san);
    for (final RegistroPago r in _libro.values) {
      if (r.sanId == san.id && r.entrega == k && r.de == m.clave && r.anotadoPor.isNotEmpty) {
        if (r.anotadoPor == yo.clave) return yo.corto;
        return miembroDelLibro(san, r.anotadoPor)?.corto ?? '';
      }
    }
    return null;
  }

  // ---------- 0.10: lo que se arma en /armar ----------

  final Map<String, Armado> _armados = <String, Armado>{};

  /// Lo que la organizadora ya armó para el san [id], o nulo si no ha tocado nada.
  Armado? armadoDe(String id) => _armados[id];

  void guardarArmado(String id, Armado armado) {
    _armados[id] = armado;
  }

  void limpiarArmados() {
    _armados.clear();
    _clavesArmado.clear();
    _sorteos.clear();
  }

  final Map<String, SorteoGuardado> _sorteos = <String, SorteoGuardado>{};

  /// El último sorteo que se hizo en /armar para el san [id] (para repetirlo y comprobarlo).
  SorteoGuardado? sorteoDe(String id) =>
      _sorteos[id] ??
      (id == 'contabilidad'
          ? SorteoGuardado(_contabilidadBase.clave!, _listaDeContabilidad)
          : null);

  void guardarSorteo(String id, Armado antes, String clave) {
    _sorteos[id] = SorteoGuardado(clave, antes);
    _guardarSorteos();
  }

  static const String claveSorteos = 'misan.sorteos.v1';

  /// Lo que se sorteó (clave y lista que entró) sobrevive a recargar la página.
  void _guardarSorteos() {
    _almacen.guardar(
      claveSorteos,
      jsonEncode(<String, Object?>{
        'v': 1,
        'sorteos': <String, Object?>{
          for (final MapEntry<String, SorteoGuardado> e in _sorteos.entries)
            e.key: <String, Object?>{'clave': e.value.clave, 'antes': armadoAJson(e.value.antes)},
        },
      }),
    );
  }

  void _leerSorteos() {
    final String? texto = _almacen.leer(claveSorteos);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['sorteos'] is! Map) return;
      final Map<String, SorteoGuardado> leidos = <String, SorteoGuardado>{};
      (crudo['sorteos'] as Map<Object?, Object?>).forEach((Object? k, Object? v) {
        if (k is String && v is Map) {
          final Map<String, Object?> m = Map<String, Object?>.from(v);
          leidos[k] = SorteoGuardado(m['clave']! as String,
              armadoDeJson(Map<String, Object?>.from(m['antes']! as Map<Object?, Object?>)));
        }
      });
      _sorteos
        ..clear()
        ..addAll(leidos);
    } catch (_) {
      // Guardado dañado: se ignora.
    }
  }

  // ---------- 0.13: lo que pide quien recibe el enlace ----------

  final Map<String, PedidoPropio> _pedidosPropios = <String, PedidoPropio>{};
  final Set<String> _eleccionesCerradas = <String>{};

  /// El pedido de esta persona en el san con ese [codigo] de invitación, o nulo.
  PedidoPropio? pedidoPropio(String codigo) => _pedidosPropios[codigo];

  /// Los códigos de los sanes donde esta persona pidió su puesto y todavía no la aceptan.
  List<String> get pedidosPendientes => <String>[
        for (final MapEntry<String, PedidoPropio> e in _pedidosPropios.entries)
          if (!e.value.aceptado && !_eleccionesCerradas.contains(e.key)) e.key,
      ];

  void ponerPedidoPropio(String codigo, PedidoPropio pedido) {
    _pedidosPropios[codigo] = pedido;
    notifyListeners();
  }

  void quitarPedidoPropio(String codigo) {
    _pedidosPropios.remove(codigo);
    notifyListeners();
  }

  /// Si la fecha límite de ese san ya pasó (en la maqueta, con un botón de demostración).
  /// También se cierra sola cuando «hoy» (el reloj de la app) pasó de la fecha límite.
  bool eleccionCerrada(String codigo) {
    if (_eleccionesCerradas.contains(codigo)) return true;
    final DateTime? hasta = sanDeInvitacion(codigo)?.eleccion?.hasta;
    if (hasta == null) return false;
    final DateTime hoy = sinTerminar.hoy;
    return DateTime(hoy.year, hoy.month, hoy.day).isAfter(DateTime(hasta.year, hasta.month, hasta.day));
  }

  void cerrarEleccionPropia(String codigo) {
    _eleccionesCerradas.add(codigo);
    notifyListeners();
  }

  void limpiarPedidosPropios() {
    _pedidosPropios.clear();
    _eleccionesCerradas.clear();
  }

  // ---------- 0.15.7: dividir mi número ----------

  final List<DivisionDeNumero> _divisiones = <DivisionDeNumero>[];
  int _seqDivision = 0;

  /// Las divisiones como están: lo de cada solicitud, con el pago tal como está en el libro.
  List<DivisionDeNumero> get divisiones => List<DivisionDeNumero>.unmodifiable(_vistasDivisiones);

  List<DivisionDeNumero> get _vistasDivisiones =>
      <DivisionDeNumero>[for (final DivisionDeNumero d in _divisiones) _divisionConPago(d)];

  /// [d] con su pago leído del libro (el pago de una división vive solo ahí). Sin renglón en el
  /// libro, el pago está por hacer (o no hace falta) y el comprobante es solo el que se adjuntó.
  DivisionDeNumero _divisionConPago(DivisionDeNumero d) {
    final RegistroPago? p = _libro[RegistroPago.claveDeTramite(d.contexto.clave, d.id)];
    if (p == null) return d;
    if (p.estado == EstadoMovimiento.confirmado) {
      return d.copia(
          pagoEstado: EstadoPagoDivision.confirmado,
          pagoComprobante: p.comprobante,
          cuandoConfirmo: p.cuando);
    }
    if (p.estado == EstadoMovimiento.enviado) {
      return d.copia(pagoEstado: EstadoPagoDivision.enviado, pagoComprobante: p.comprobante);
    }
    return d;
  }

  /// Escribe en el libro el pago de la persona nueva a quien divide.
  void _anotarPagoDivision(DivisionDeNumero d, EstadoMovimiento e, {required bool comprobante}) {
    final Miembro nueva = miembroDeDivision(d);
    final RegistroPago r = RegistroPago(
      sanId: d.contexto.clave,
      entrega: -1,
      de: nueva.clave,
      para: d.contexto.de.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante,
      tramite: d.id,
      monto: d.pagoMonto,
    );
    _libro[r.clave] = r;
    _conocer(nueva);
    _conocer(d.contexto.de);
    _guardarLibro();
  }

  static const String claveDivisiones = 'misan.divisiones.v1';

  void _guardarDivisiones() {
    _almacen.guardar(
      claveDivisiones,
      jsonEncode(<String, Object?>{
        'v': 1,
        'divisiones': <Object?>[for (final DivisionDeNumero d in _divisiones) divisionAJson(d)],
      }),
    );
  }

  void _leerDivisiones() {
    _divisiones.clear();
    _miembrosDeDivision.clear();
    final String? texto = _almacen.leer(claveDivisiones);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['divisiones'] is! List) return;
      for (final Object? o in crudo['divisiones']! as List<Object?>) {
        _divisiones.add(divisionDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>)));
      }
      _seqDivision = _divisiones.length;
    } catch (_) {
      // Guardado dañado: se empieza sin divisiones.
      _divisiones.clear();
    }
  }

  DivisionDeNumero? divisionPorId(String id) {
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// La división abierta de Yokasta en ese san (una a la vez), o nula.
  DivisionDeNumero? divisionActiva(String clave) {
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.contexto.clave == clave && d.contexto.de == yo && d.abierta) return d;
    }
    return null;
  }

  /// Lo que Yokasta ya pasó (en mitades) por divisiones aceptadas en ese san.
  int mitadesCedidas(String clave) {
    int n = 0;
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.contexto.clave == clave &&
          d.contexto.de == yo &&
          d.fase == EstadoDivision.aceptada) {
        n += d.mitadesPasa;
      }
    }
    return n;
  }

  /// Las divisiones que esperan a quien organiza uno de los sanes de Yokasta: solo si
  /// puede organizarlo, y nunca las suyas.
  List<DivisionDeNumero> get divisionesPorOrganizar => <DivisionDeNumero>[
        for (final DivisionDeNumero d in _vistasDivisiones)
          if (d.abierta && !d.orgAcepto && _laOrganizaYokasta(d)) d,
      ];

  /// Yokasta puede aceptar [d]: el san es de los que organiza y no es ella quien divide.
  bool _laOrganizaYokasta(DivisionDeNumero d) {
    if (d.contexto.de == yo) return false;
    final San? san = sanDeDivision(d.contexto.sanId);
    return san != null && puedeOrganizar(san);
  }

  /// Las divisiones ya aceptadas por las dos partes en ese san, en el orden en que se aceptaron.
  List<DivisionDeNumero> divisionesAceptadas(String clave) => <DivisionDeNumero>[
        for (final DivisionDeNumero d in _vistasDivisiones)
          if (d.contexto.clave == clave && d.fase == EstadoDivision.aceptada) d,
      ];

  final Map<String, Miembro> _miembrosDeDivision = <String, Miembro>{};

  /// La persona nueva que entra al san por [d]: siempre la misma para esa división.
  Miembro miembroDeDivision(DivisionDeNumero d) => _miembrosDeDivision.putIfAbsent(
      d.id, () => miembroImportado(d.nombre, d.celular, id: '${d.contexto.clave}-${d.id}-persona'));

  /// La invitación a llevar parte de un número que te hicieron a ti (la de Avisos), o nula.
  DivisionDeNumero? get invitacionParaTi {
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.paraTi && d.abierta && !d.otraAcepto) return d;
    }
    return null;
  }

  /// La última invitación que te hicieron a ti, aunque ya la hayas respondido.
  DivisionDeNumero? get ultimaInvitacionParaTi {
    for (final DivisionDeNumero d in _vistasDivisiones.reversed) {
      if (d.paraTi) return d;
    }
    return null;
  }

  /// Demostración: la división de otra persona que espera a quien organiza, en un san que
  /// Yokasta organiza y todavía no empezó. Reutiliza la que ya está abierta.
  DivisionDeNumero? sembrarDivisionPorOrganizar() {
    for (final DivisionDeNumero d in divisionesPorOrganizar) {
      return d;
    }
    for (final San san in <San>[...sanesQueAdministras, sanDeDivision('cooperativa')!]) {
      if (san.proximo > 0) continue;
      for (final Participacion p in san.participaciones) {
        final ContextoDivision? c = contextoDeSan(san, de: p.miembro);
        if (p.miembro == yo || c == null || !c.puedeDividir) continue;
        if (_vistasDivisiones.any((DivisionDeNumero d) =>
            d.abierta && d.contexto.clave == c.clave && d.contexto.de == p.miembro)) {
          continue;
        }
        final DivisionDeNumero d = crearDivision(c,
            nombre: 'Nena Rosario', celular: '+18095550166', mitadesPasa: c.mitades > 2 ? 2 : 1); // idiomas: no
        _cambiarDivision(d.id, (DivisionDeNumero x) => x.copia(otraAcepto: true));
        return divisionPorId(d.id);
      }
    }
    return null;
  }

  /// Demostración: Rafael R. (o quien se pueda) pide salir de un san que Yokasta organiza y ya
  /// anda. Reutiliza la solicitud abierta; nulo si ninguno de esos sanes lo permite.
  SalidaDeSan? sembrarSalidaPorOrganizar() {
    for (final SalidaDeSan s in salidasPorOrganizar) {
      return s;
    }
    final List<(San, Miembro)> opciones = <(San, Miembro)>[];
    for (final San san in sanesQueAdministras) {
      final ContextoDivision? c = contextoDeSan(san);
      if (c == null || !c.empezo) continue;
      for (final Participacion p in san.participaciones) {
        if (p.miembro == yo) continue;
        if (salidaAbiertaDe(san.id, p.miembro) != null) continue;
        if (!cuentaDeSalida(san, p.miembro).puedeSalir) continue;
        opciones.add((san, p.miembro));
      }
    }
    if (opciones.isEmpty) return null;
    final (San, Miembro) elegida = opciones.firstWhere(
      ((San, Miembro) o) => o.$2 == Gente.rafael,
      orElse: () => opciones.first,
    );
    return pedirSalir(elegida.$1, elegida.$2);
  }

  /// Demostración: te invitan a llevar la mitad de un número (lo que sale en Avisos).
  DivisionDeNumero sembrarInvitacionParaTi() {
    final DivisionDeNumero? ya = invitacionParaTi;
    if (ya != null) return ya;
    final DivisionDeNumero d = crearDivision(
      const ContextoDivision(
        clave: 'invitacion-rafael',
        sanNombre: 'San de la cuadra', // idiomas: no
        mitades: 2,
        cuotaNumero: 1000,
        cobroNumero: 10000,
        empezo: false,
        organiza: Gente.ana,
        enlace: 'misan.do/u/CUADRA2026',
        de: Gente.rafael,
      ),
      nombre: yo.nombre,
      celular: yo.telefono,
      mitadesPasa: 1,
    );
    _cambiarDivision(d.id, (DivisionDeNumero x) => DivisionDeNumero(
          id: x.id,
          contexto: x.contexto,
          nombre: x.nombre,
          celular: x.celular,
          mitadesPasa: x.mitadesPasa,
          paraTi: true,
        ));
    return divisionPorId(d.id)!;
  }

  DivisionDeNumero crearDivision(
    ContextoDivision contexto, {
    required String nombre,
    required String celular,
    required int mitadesPasa,
  }) {
    // Validación de verdad: nadie queda con 0, con menos de ½ ni con 1½.
    if (!contexto.parteValida(mitadesPasa)) {
      throw ArgumentError('Esa división dejaría a alguien con una cantidad que no se puede.');
    }
    _seqDivision++;
    final DivisionDeNumero d = DivisionDeNumero(
      id: 'division-$_seqDivision',
      contexto: contexto,
      nombre: nombre,
      celular: leerCelular(celular) ?? celular,
      mitadesPasa: mitadesPasa,
    );
    _divisiones.add(d);
    _guardarDivisiones();
    notifyListeners();
    return d;
  }

  /// Cambia lo guardado de una división (su pago se escribe en el libro, no aquí). [cambio]
  /// recibe la división como está, con su pago.
  void _cambiarDivision(String id, DivisionDeNumero Function(DivisionDeNumero) cambio) {
    final int i = _divisiones.indexWhere((DivisionDeNumero d) => d.id == id);
    if (i < 0) return;
    final DivisionDeNumero antes = _divisiones[i];
    final DivisionDeNumero vista = _divisionConPago(antes);
    final DivisionDeNumero nueva = cambio(vista);
    // Lo que viene del libro no se copia a la división: se queda lo que ella tenía.
    _divisiones[i] = identical(vista, antes)
        ? nueva
        : nueva.copia(
            pagoEstado: nueva.pagoEstado == vista.pagoEstado ? antes.pagoEstado : nueva.pagoEstado,
            pagoComprobante:
                nueva.pagoComprobante == vista.pagoComprobante ? antes.pagoComprobante : nueva.pagoComprobante,
          );
    _guardarDivisiones();
    notifyListeners();
  }

  void cancelarDivision(String id) => _cambiarDivision(id, (DivisionDeNumero d) => d.copia(cancelada: true));

  /// La otra persona responde a la invitación.
  void respondeLaOtra(String id, {required bool acepta}) => _cambiarDivision(
      id,
      (DivisionDeNumero d) =>
          !d.abierta ? d : (acepta ? d.copia(otraAcepto: true) : d.copia(otraRechazo: true)));

  /// Quien organiza responde. Con el san ya andando, aceptar no cambia nada: las cuentas de lo
  /// ya pagado se cuadran aparte y la solicitud sigue pendiente. Devuelve verdadero si aceptó
  /// de verdad.
  bool respondeQuienOrganiza(String id, {required bool acepta}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || !d.abierta) return false;
    // Solo responde quien organiza ese san, y nunca quien divide.
    if (!_laOrganizaYokasta(d)) return false;
    return _responde(d, acepta: acepta);
  }

  /// Demostración: simula que quien organiza (otra persona) responde. No pasa por el rol de
  /// quien divide: la división se acepta como si lo hiciera la otra persona.
  bool simulaQuienOrganiza(String id, {required bool acepta}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || !d.abierta) return false;
    return _responde(d, acepta: acepta);
  }

  bool _responde(DivisionDeNumero d, {required bool acepta}) {
    final String id = d.id;
    if (!acepta) {
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgRechazo: true));
      return false;
    }
    if (d.contexto.empezo) return _aceptarAndando(d);
    // Si quien divide ya no lleva esos números, no se calla: queda «No se pudo aplicar…».
    // (Una invitación todavía en formación no es un san de la persona: ahí no se comprueba.)
    final San? san = sanPorId(d.contexto.clave);
    final int unidades = san == null ? 1 : d.mitadesPasa * san.escala ~/ 2;
    if (san != null && (unidades <= 0 || san.numerosDe(d.contexto.de) < unidades)) {
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgAcepto: true, sinAplicar: true));
      return false;
    }
    _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgAcepto: true));
    return true;
  }

  /// Con el san ya andando: quien divide no puede haber cobrado, y la persona nueva le paga su
  /// parte de lo ya pagado. Hasta que le llegue ese pago, la división no se aplica.
  bool _aceptarAndando(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    if (san == null) return false;
    final int unidades = d.mitadesPasa * san.escala ~/ 2;
    if (unidades <= 0 || san.numerosDe(d.contexto.de) < unidades) {
      _cambiarDivision(d.id, (DivisionDeNumero x) => x.copia(orgAcepto: true, sinAplicar: true));
      return false;
    }
    final CuentaDeSalida c = cuentaDeSalida(san, d.contexto.de);
    if (c.yaCobro) return false;
    _cambiarDivision(
      d.id,
      (DivisionDeNumero x) => x.copia(
        orgAcepto: true,
        pagoMonto: c.pagado * d.mitadesPasa ~/ d.contexto.mitades,
        pagoCuotas: c.cuotas,
        desdeEntrega: cierreDeSalida(san, d.contexto.de, sinTerminar.hoy).desde,
        pagoEstado: EstadoPagoDivision.esperando,
      ),
    );
    // Si quien divide no ha pagado nada, no hay nada que devolver: queda confirmado en el libro.
    if (c.pagado == 0) {
      _anotarPagoDivision(divisionPorId(d.id)!, EstadoMovimiento.confirmado, comprobante: false);
      notifyListeners();
    }
    return true;
  }

  /// [d] con lo que la persona nueva le pagaría a quien divide, calculado ahora con el libro.
  DivisionDeNumero conPagoCalculado(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    if (san == null) return d;
    final CuentaDeSalida c = cuentaDeSalida(san, d.contexto.de);
    return d.copia(pagoMonto: c.pagado * d.mitadesPasa ~/ d.contexto.mitades, pagoCuotas: c.cuotas);
  }

  /// Quien divide ya cobró: ese número ya no se puede dividir.
  bool yaCobroQuienDivide(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    return san != null && cuentaDeSalida(san, d.contexto.de).yaCobro;
  }

  /// La persona nueva adjunta el comprobante de su pago. Solo lo hace quien paga: tú, si la
  /// invitación es para ti; [comoQuienPaga] es para la demostración, que hace de la otra persona.
  bool adjuntarComprobanteDivision(String id, {bool comoQuienPaga = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.esperando) return false;
    if (!d.paraTi && !comoQuienPaga) return false;
    _cambiarDivision(id, (DivisionDeNumero x) => x.copia(pagoComprobante: true));
    return true;
  }

  /// La persona nueva avisa que ya pagó: queda en el libro como enviado. Sin comprobante no se
  /// puede marcar pagado, y solo lo marca quien paga (véase [adjuntarComprobanteDivision]).
  bool divisionPagada(String id, {bool comoQuienPaga = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.esperando || !d.pagoComprobante) return false;
    if (!d.paraTi && !comoQuienPaga) return false;
    _anotarPagoDivision(d, EstadoMovimiento.enviado, comprobante: true);
    notifyListeners();
    return true;
  }

  /// Quien divide confirma que le llegó (o no): queda en el libro. Al confirmarse, la división
  /// vale desde la primera fecha del san posterior a hoy; si en medio cambió lo ya pagado, el
  /// monto se recalcula y la persona nueva tiene que pagar el nuevo (no se confirma).
  /// [comoQuienDivide] es para la demostración.
  bool confirmarPagoDivision(String id, {required bool llego, bool comoQuienDivide = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.enviado) return false;
    if (d.contexto.de != yo && !comoQuienDivide) return false;
    final San? san = sanPorId(d.contexto.clave);
    final String clave = RegistroPago.claveDeTramite(d.contexto.clave, d.id);
    if (llego && san != null) {
      final ({int desde, int monto, int cuotas}) c = cierreDeSalida(san, d.contexto.de, sinTerminar.hoy);
      final int monto = c.monto * d.mitadesPasa ~/ d.contexto.mitades;
      if (monto != d.pagoMonto) {
        _libro.remove(clave);
        _guardarLibro();
        _cambiarDivision(
          id,
          (DivisionDeNumero x) => x.copia(
            pagoMonto: monto,
            pagoCuotas: c.cuotas,
            pagoComprobante: false,
            pagoEstado: EstadoPagoDivision.esperando,
          ),
        );
        return false;
      }
      _anotarPagoDivision(d, EstadoMovimiento.confirmado,
          comprobante: _libro[clave]?.comprobante ?? d.pagoComprobante);
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(desdeEntrega: c.desde));
      return true;
    }
    _anotarPagoDivision(d, llego ? EstadoMovimiento.confirmado : EstadoMovimiento.noLlego,
        comprobante: _libro[clave]?.comprobante ?? d.pagoComprobante);
    // Si no llegó, hay que mandar otro comprobante.
    _cambiarDivision(
        id,
        (DivisionDeNumero x) => llego
            ? x
            : x.copia(pagoEstado: EstadoPagoDivision.esperando, pagoComprobante: false));
    return llego;
  }

  void limpiarDivisiones() {
    _divisiones.clear();
    _miembrosDeDivision.clear();
    _libro.removeWhere((String k, RegistroPago x) => x.tramite.startsWith('division'));
    _seqDivision = 0;
  }

  // ---------- 0.16.2: salir del san, sacar a alguien y cubrir una cuota ----------

  final List<SalidaDeSan> _salidas = <SalidaDeSan>[];
  int _seqSalida = 0;

  static const String claveSalidas = 'misan.salidas.v1';

  /// Las salidas como están: lo de cada solicitud, con el pago tal como está en el libro.
  List<SalidaDeSan> get salidas => List<SalidaDeSan>.unmodifiable(_vistasSalidas);

  List<SalidaDeSan> get _vistasSalidas =>
      <SalidaDeSan>[for (final SalidaDeSan s in _salidas) _salidaConPago(s)];

  /// [s] con su pago leído del libro (el pago de una salida vive solo ahí): enviado es «dice que
  /// pagó», y el comprobante es el del pago. Sin renglón, el comprobante es solo el adjuntado.
  SalidaDeSan _salidaConPago(SalidaDeSan s) {
    final RegistroPago? p = _libro[RegistroPago.claveDeTramite(s.sanId, s.id)];
    if (p == null) return s;
    if (s.estado == EstadoSalida.aceptada && p.estado == EstadoMovimiento.enviado) {
      return s.copia(estado: EstadoSalida.pagoEnviado, comprobante: p.comprobante);
    }
    if (s.estado == EstadoSalida.completada) return s.copia(comprobante: p.comprobante);
    return s;
  }

  /// Escribe en el libro el pago de quien toma el número a quien sale.
  void _anotarPagoSalida(SalidaDeSan s, EstadoMovimiento e, {required bool comprobante}) {
    final RegistroPago r = RegistroPago(
      sanId: s.sanId,
      entrega: -1,
      de: s.tomador!.clave,
      para: s.quien.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante,
      tramite: s.id,
      monto: s.monto,
    );
    _libro[r.clave] = r;
    _conocer(s.tomador!);
    _conocer(s.quien);
    _guardarLibro();
  }


  SalidaDeSan? salidaPorId(String id) {
    for (final SalidaDeSan s in _vistasSalidas) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// La solicitud de salida abierta de [m] en [sanId], o nula (una a la vez por persona).
  SalidaDeSan? salidaAbiertaDe(String sanId, Miembro m) {
    for (final SalidaDeSan s in _vistasSalidas) {
      if (s.sanId == sanId && s.quien == m && s.abierta) return s;
    }
    return null;
  }

  /// Las salidas ya hechas de ese san, en el orden en que se hicieron.
  List<SalidaDeSan> salidasCompletas(String sanId) => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.sanId == sanId && s.completada) s,
      ];

  /// Las solicitudes de salida que esperan a quien organiza (de un san que la persona organiza).
  List<SalidaDeSan> get salidasPorOrganizar => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.estado == EstadoSalida.pedida && _laOrganizaYokastaSan(s.sanId)) s,
      ];

  bool _laOrganizaYokastaSan(String sanId) {
    final San? san = sanPorId(sanId);
    return san != null && puedeOrganizar(san);
  }

  /// Lo que se está haciendo con un número: a quien decide le sirven las solicitudes abiertas con
  /// el pago en camino.
  List<SalidaDeSan> get salidasEnCurso => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.estado == EstadoSalida.aceptada || s.estado == EstadoSalida.pagoEnviado) s,
      ];

  /// Quien participa pide salir (o quien organiza saca a [quien]). Nulo si no se puede: esa
  /// persona ya cobró, debe cuotas atrasadas, no está en el san o ya tiene una solicitud abierta.
  SalidaDeSan? pedirSalir(San san, Miembro quien, {Miembro? inicia}) {
    if (salidaAbiertaDe(san.id, quien) != null) return null;
    if (san.numerosDe(quien) <= 0) return null;
    if (!cuentaDeSalida(san, quien).puedeSalir) return null;
    final SalidaDeSan s = SalidaDeSan(
      id: 'salida-${++_seqSalida}',
      sanId: san.id,
      sanNombre: san.nombre,
      quien: quien,
      inicia: inicia ?? quien,
    );
    _salidas.add(s);
    _guardarSalidas();
    notifyListeners();
    return s;
  }

  void _cambiarSalida(String id, SalidaDeSan Function(SalidaDeSan) cambio) {
    final int i = _salidas.indexWhere((SalidaDeSan s) => s.id == id);
    if (i < 0) return;
    _salidas[i] = cambio(_salidas[i]);
    _guardarSalidas();
    notifyListeners();
  }

  /// Quien pidió la salida (quien sale, o quien organiza si la sacó) la cancela, mientras no haya
  /// pagado nadie. [como] es quien llama; por defecto, la persona de la sesión.
  bool cancelarSalida(String id, {Miembro? como}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || (s.estado != EstadoSalida.pedida && s.estado != EstadoSalida.aceptada)) {
      return false;
    }
    if (s.inicia != (como ?? yo)) return false;
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(estado: EstadoSalida.cancelada));
    return true;
  }

  /// Quien organiza no acepta la salida.
  bool rechazarSalida(String id) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pedida || !_laOrganizaYokastaSan(s.sanId)) {
      return false;
    }
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(estado: EstadoSalida.rechazada));
    return true;
  }

  /// Quien organiza decide quién toma el número: otra persona o quien organiza. Fija lo que se le
  /// devuelve a quien sale (lo ya pagado) y desde qué entrega paga quien toma el número.
  bool aceptarSalida(String id, {required Miembro tomador}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pedida || !_laOrganizaYokastaSan(s.sanId)) return false;
    final San? san = sanPorId(s.sanId);
    if (san == null || tomador == s.quien) return false;
    if (noPuedeTomarElNumero(san, tomador, s.quien) != null) return false;
    final CuentaDeSalida c = cuentaDeSalida(san, s.quien);
    if (!c.puedeSalir) return false;
    _cambiarSalida(
      id,
      (SalidaDeSan x) => x.copia(
        estado: EstadoSalida.aceptada,
        tomador: tomador,
        monto: c.pagado,
        cuotas: c.cuotas,
        unidades: c.unidades,
        desdeEntrega: c.desdeEntrega,
      ),
    );
    return true;
  }

  /// Quien toma el número adjunta el comprobante de su pago. [comoQuienPaga] es para la demostración.
  bool adjuntarComprobanteSalida(String id, {bool comoQuienPaga = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.aceptada) return false;
    if (s.tomador != yo && !comoQuienPaga) return false;
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(comprobante: true));
    return true;
  }

  /// Quien toma el número avisa que ya pagó: queda en el libro como enviado. Sin comprobante no
  /// se puede marcar pagado, y solo lo marca quien paga.
  bool salidaPagada(String id, {bool comoQuienPaga = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.aceptada || !s.comprobante) return false;
    if (s.tomador != yo && !comoQuienPaga) return false;
    _anotarPagoSalida(s, EstadoMovimiento.enviado, comprobante: true);
    notifyListeners();
    return true;
  }

  /// Quien sale confirma que le llegó el pago: desde ahí el número es de quien lo toma, a partir
  /// de la primera fecha del san posterior a hoy. Si en medio cambió lo que había pagado, el monto
  /// se recalcula y quien toma el número tiene que pagar el nuevo (no se confirma).
  /// [comoQuienSale] es para la demostración, que hace de la otra persona.
  bool confirmarSalida(String id, {bool comoQuienSale = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pagoEnviado) return false;
    if (s.quien != yo && !comoQuienSale) return false;
    final San? san = sanPorId(s.sanId);
    if (san == null) return false;
    final ({int desde, int monto, int cuotas}) c = cierreDeSalida(san, s.quien, sinTerminar.hoy);
    final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
    if (c.monto != s.monto) {
      _libro.remove(clave);
      _guardarLibro();
      _cambiarSalida(
        id,
        (SalidaDeSan x) => x.copia(
          estado: EstadoSalida.aceptada,
          monto: c.monto,
          cuotas: c.cuotas,
          comprobante: false,
        ),
      );
      return false;
    }
    _anotarPagoSalida(s, EstadoMovimiento.confirmado,
        comprobante: _libro[clave]?.comprobante ?? s.comprobante);
    _cambiarSalida(
      id,
      (SalidaDeSan x) => x.copia(
        estado: EstadoSalida.completada,
        desdeEntrega: c.desde,
        cuandoSalio: _soloDia(sinTerminar.hoy),
      ),
    );
    return true;
  }

  /// Quien sale dice que no le llegó: la salida sigue esperando el pago.
  bool noLlegoSalida(String id, {bool comoQuienSale = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pagoEnviado) return false;
    if (s.quien != yo && !comoQuienSale) return false;
    final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
    _anotarPagoSalida(s, EstadoMovimiento.noLlego,
        comprobante: _libro[clave]?.comprobante ?? s.comprobante);
    notifyListeners();
    return true;
  }

  /// Los traspasos de números de [san]: los de las salidas hechas (y, con el san andando, los de
  /// las divisiones ya pagadas). El libro los usa para no reescribir lo que pasó antes.
  List<Traspaso> traspasosDe(San san) => <Traspaso>[
        for (final DivisionDeNumero d in divisionesAceptadas(san.id))
          if (d.contexto.empezo)
            Traspaso(
              id: d.id,
              de: d.contexto.de,
              a: miembroDeDivision(d),
              unidades: d.mitadesPasa * san.escala ~/ 2,
              desde: d.desdeEntrega,
              monto: d.pagoMonto,
              cuando: d.cuandoConfirmo ?? _soloDia(sinTerminar.hoy),
              comprobante: d.pagoComprobante,
            ),
        for (final SalidaDeSan s in salidasCompletas(san.id))
          Traspaso(
            id: s.id,
            de: s.quien,
            a: s.tomador!,
            unidades: s.unidades,
            desde: s.desdeEntrega,
            monto: s.monto,
            cuando: s.cuandoSalio ?? _soloDia(sinTerminar.hoy),
            nota: s.notaDeSalida,
            comprobante: s.comprobante,
          ),
      ];

  /// Las cuotas que quien organiza cubrió en [sanId]: salen del libro (los renglones con quien
  /// cubrió). [san] es el san ya armado, si se tiene a mano.
  List<Cubierta> cubiertasDe(String sanId, {San? san}) {
    final San? s = san ?? sanPorId(sanId);
    final List<Cubierta> r = <Cubierta>[];
    for (final RegistroPago x in _libro.values) {
      if (x.sanId != sanId || !x.cubierta) continue;
      final Miembro? deudor = s == null ? _personasDelLibro[x.de] : miembroDelLibro(s, x.de);
      final Miembro? cubrio = s == null ? _personasDelLibro[x.cubrio] : miembroDelLibro(s, x.cubrio);
      if (deudor == null || cubrio == null) continue;
      r.add(Cubierta(
        id: x.clave,
        sanId: sanId,
        entrega: x.entrega,
        deudor: deudor,
        cubrio: cubrio,
        cuando: x.cuando,
        pagada: x.devuelta,
        enviada: x.devueltaEnviada,
      ));
    }
    return r;
  }

  /// Quien organiza cubre una cuota atrasada: a quien cobra ya le llegó y la persona le debe esa
  /// cuota a quien organiza. Queda escrito en el libro. Nulo si no puede (no organiza el san, o
  /// ya está cubierta).
  Cubierta? cubrirCuota(San san, int entrega, Miembro deudor) {
    if (!puedeOrganizar(san) || deudor == san.organizadora) return null;
    // Solo se cubre una cuota que de verdad está sin pagar: vencida y sin pago, o la de la
    // entrega en curso sin nada enviado ni confirmado.
    final bool vencidaSinPagar =
        deudasDe(san, deudor).any((DeudaDeCuota d) => d.entrega == entrega && d.cubierta == null);
    bool enCursoSinPagar = false;
    if (!vencidaSinPagar && entrega == _fechaActual(san)) {
      final List<EntregaDelSan> es = entregasDe(san);
      if (entrega >= 0 && entrega < es.length) {
        final List<(Miembro, Miembro, int)> suyas = <(Miembro, Miembro, int)>[
          for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[entrega], traspasosDe(san)))
            if (t.$1 == deudor) t,
        ];
        enCursoSinPagar = suyas.isNotEmpty &&
            suyas.every(((Miembro, Miembro, int) t) {
              final EstadoMovimiento? e = pagoEn(san, entrega, deudor, t.$2)?.estado;
              return e != EstadoMovimiento.confirmado && e != EstadoMovimiento.enviado;
            });
      }
    }
    if (!vencidaSinPagar && !enCursoSinPagar) return null;
    final String clave = RegistroPago.claveDe(san.id, entrega, deudor.clave, RegistroPago.todos);
    if (_libro[clave]?.cubierta ?? false) return null;
    // Lo que hubiera de esa cuota (un «No me llegó») queda dentro de la cubierta.
    _libro.removeWhere((String k, RegistroPago x) =>
        x.sanId == san.id && x.entrega == entrega && x.de == deudor.clave && x.tramite.isEmpty);
    _libro[clave] = RegistroPago(
      sanId: san.id,
      entrega: entrega,
      de: deudor.clave,
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: _soloDia(sinTerminar.hoy),
      cubrio: san.organizadora.clave,
    );
    _conocer(deudor);
    _conocer(san.organizadora);
    _guardarLibro();
    notifyListeners();
    for (final Cubierta c in cubiertasDe(san.id, san: san)) {
      if (c.id == clave) return c;
    }
    return null;
  }

  /// La persona le pagó a quien cubrió su cuota (lo confirma quien cubrió). Queda en el libro.
  /// Solo lo confirma quien cubrió ([comoQuienCubrio] es para la demostración).
  bool cubiertaPagada(String id, {bool comoQuienCubrio = false}) {
    final RegistroPago? x = _libro[id];
    if (x == null || !x.cubierta || x.devuelta) return false;
    if (x.cubrio != yo.clave && !comoQuienCubrio) return false;
    _libro[id] = x.copia(devuelta: true, devueltaCuando: _soloDia(sinTerminar.hoy));
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Quien debía avisa que ya le pagó a quien cubrió su cuota (falta que lo confirme). Solo lo
  /// marca quien debe ([comoQuienPaga] es para la demostración).
  bool marcarDevolucionEnviada(String id, {bool comoQuienPaga = false}) {
    final RegistroPago? x = _libro[id];
    if (x == null || !x.cubierta || x.devuelta || x.devueltaEnviada) return false;
    if (x.de != yo.clave && !comoQuienPaga) return false;
    _libro[id] = x.copia(devueltaEnviada: true);
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// La cuota tuya que quien organiza cubrió en la entrega en curso de [san] y todavía no le
  /// pagas, o nula.
  Cubierta? cubiertaDeLaSesion(San san) {
    final int k = _fechaActual(san);
    for (final Cubierta c in cubiertasDe(san.id, san: san)) {
      if (c.entrega == k && c.deudor == yo && !c.pagada) return c;
    }
    return null;
  }

  void _guardarSalidas() {
    _almacen.guardar(
      claveSalidas,
      jsonEncode(<String, Object?>{
        'v': 1,
        'salidas': <Object?>[for (final SalidaDeSan s in _salidas) salidaAJson(s)],
      }),
    );
  }

  void _leerSalidas() {
    _salidas.clear();
    final String? texto = _almacen.leer(claveSalidas);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1) return;
      for (final Object? o in (crudo['salidas'] as List<Object?>? ?? <Object?>[])) {
        _salidas.add(salidaDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>)));
      }
      _seqSalida = _salidas.length;
    } catch (_) {
      _salidas.clear();
    }
  }

  /// Borra las salidas y las cuotas cubiertas (para las pruebas).
  void limpiarSalidas() {
    _salidas.clear();
    _libro.removeWhere((String k, RegistroPago x) => x.cubierta || x.tramite.startsWith('salida'));
    _seqSalida = 0;
  }

  /// La clave con la que se sorteó a quienes no pidieron fecha en el último «Acomodar» de [id].
  final Map<String, String> _clavesArmado = <String, String>{};

  String? claveDeArmado(String id) => _clavesArmado[id];

  void guardarClaveArmado(String id, String? clave) {
    if (clave == null) {
      _clavesArmado.remove(id);
    } else {
      _clavesArmado[id] = clave;
    }
  }

  // ---------- 0.9: plantillas ----------

  final List<PlantillaSan> _plantillas = <PlantillaSan>[];
  int _seqPlantilla = 0;

  /// Las plantillas guardadas (en memoria; vacía al empezar).
  List<PlantillaSan> get plantillas => List<PlantillaSan>.unmodifiable(_plantillas);

  /// Guarda [san] como plantilla; si ya hay una con ese nombre, la reemplaza.
  PlantillaSan guardarPlantilla(San san) {
    final PlantillaSan p = plantillaDe(san);
    _plantillas.removeWhere((PlantillaSan q) => q.nombre == p.nombre);
    _plantillas.add(p);
    notifyListeners();
    return p;
  }

  void borrarPlantillas() {
    _plantillas.clear();
    notifyListeners();
  }

  /// El san en formación que sale de una plantilla «por números». [primeraFecha] es, por defecto,
  /// la siguiente de la misma regla después de la última del san de origen.
  San sanDesdePlantilla(
    PlantillaSan p, {
    DateTime? primeraFecha,
    String? nombre,
    List<Participacion>? gente,
  }) {
    _seqPlantilla++;
    final DateTime primera = primeraFecha ?? fechaSiguiente(p.calendario, p.ultimaFecha);
    return San(
      id: 'plantilla-$_seqPlantilla',
      nombre: nombre ?? p.nombre,
      rol: Rol.administras,
      cuota: p.valor,
      frecuencia: p.calendario.frecuencia.name,
      numeros: p.cupo,
      ganancia: 0,
      entrega: p.valor * p.cupo ~/ p.escala,
      fechaCuota: fechaSinDia(primera),
      proximo: 0,
      tuNumero: 0,
      administradora: yo.corto,
      gracia: 2,
      orden: p.orden,
      ordenFecha: '',
      ordenPor: yo.corto,
      clave: generarClave(),
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      modalidad: ModalidadSan.porNumeros,
      pagoVia: p.pagoVia,
      asignaNumeros: AsignaNumeros.organizadora,
      valorNumero: p.valor,
      topeNumeros: p.tope,
      numerosPorFecha: p.porFecha,
      escala: p.escala,
      moneda: p.moneda,
      participaciones: gente ??
          <Participacion>[
            for (final IntegrantePlantilla i in p.integrantes)
              Participacion(i.miembro, i.numeros, recibeVia: i.recibeVia),
          ],
      calendario: p.calendario,
      primerPago: primera,
    );
  }

  /// La invitación que sale de una plantilla «igual para todos» o de «cada quien al entrar».
  SanNuevo invitacionDesdePlantilla(PlantillaSan p, {DateTime? primeraFecha}) => SanNuevo(
        nombre: p.nombre,
        cuota: p.valor,
        participantes: p.fechas,
        calendario: p.calendario,
        primerPago: primeraFecha ?? fechaSiguiente(p.calendario, p.ultimaFecha),
        organiza: yo,
        orden: p.orden,
        codigo: generarClave(),
        modalidad: p.modalidad,
        pagoVia: p.pagoVia,
        topeNumeros: p.tope,
        numerosPorFecha: p.porFecha,
        asignaNumeros: p.asigna,
        medios: p.escala == 2,
        gananciaPct: p.gananciaPct,
        moneda: p.moneda,
      );

  // ---------- 0.9: «¿Vas en el próximo?» ----------

  final Map<String, int> _diasAvisoRenovacion = <String, int>{};
  final Set<String> _preguntados = <String>{};
  final Map<String, DateTime> _programados = <String, DateTime>{};
  final Map<String, Map<Miembro, RespuestaRenovacion>> _respuestas =
      <String, Map<Miembro, RespuestaRenovacion>>{};

  /// Cuántos días antes de la última entrega se pregunta (15 por defecto).
  int diasAvisoRenovacion(San san) => _diasAvisoRenovacion[san.id] ?? 15;

  void ponerDiasAvisoRenovacion(San san, int dias) {
    _diasAvisoRenovacion[san.id] = dias;
    notifyListeners();
  }

  /// La fecha desde la que toca preguntar.
  DateTime fechaDeRenovacion(San san) =>
      ultimaFechaDe(san).subtract(Duration(days: diasAvisoRenovacion(san)));

  /// Hoy (el de la maqueta) ya se está en la ventana de aviso y el san no ha terminado.
  bool enVentanaDeRenovacion(San san) {
    final DateTime h = hoy;
    final DateTime desde = fechaDeRenovacion(san);
    return !h.isBefore(desde) && !h.isAfter(ultimaFechaDe(san));
  }

  bool renovacionPreguntada(San san) => _preguntados.contains(san.id);

  DateTime? renovacionProgramada(San san) => _programados[san.id];

  /// Marca que ya se les preguntó (o que quedó programado para [programada]).
  void preguntarRenovacion(San san, {DateTime? programada}) {
    _preguntados.add(san.id);
    if (programada != null) {
      _programados[san.id] = programada;
    } else {
      _programados.remove(san.id);
    }
    notifyListeners();
  }

  RespuestaRenovacion respuestaDe(San san, Miembro m) =>
      _respuestas[san.id]?[m] ?? RespuestaRenovacion.sinResponder;

  /// Respuestas de demostración: todos «sí», salvo Junior M. y Nena R. (otra cantidad), Darío S.,
  /// Wanda E. y Kelvin M. («no») y Altagracia R. y Luis R. (sin responder).
  void simularRespuestas(San san) {
    final Map<Miembro, RespuestaRenovacion> r = <Miembro, RespuestaRenovacion>{};
    for (final Participacion p in san.participaciones) {
      final Miembro m = p.miembro;
      if (m == Gente.junior) {
        r[m] = const RespuestaRenovacion.otraCantidad(4);
      } else if (m == Gente.nena) {
        r[m] = const RespuestaRenovacion.otraCantidad(8);
      } else if (m == Gente.dario || m == Gente.wanda || m == Gente.kelvin) {
        r[m] = RespuestaRenovacion.no;
      } else if (m == Gente.altagracia || m == Gente.luis) {
        r[m] = RespuestaRenovacion.sinResponder;
      } else {
        r[m] = RespuestaRenovacion.si;
      }
    }
    _respuestas[san.id] = r;
    notifyListeners();
  }

  void limpiarRenovacion() {
    _diasAvisoRenovacion.clear();
    _preguntados.clear();
    _programados.clear();
    _respuestas.clear();
  }

  // ---------- Plus y recordatorios ----------

  /// Tienes Plus en algún san.
  bool get plus => _sanesPlus.isNotEmpty;

  bool plusEn(String sanId) => _sanesPlus.contains(sanId);

  Set<String> get sanesPlus => Set<String>.unmodifiable(_sanesPlus);

  /// [sanId] es el id de un san o `'nuevo'` (el san que se está creando).
  void activarPlus(String sanId) {
    _sanesPlus.add(sanId);
    notifyListeners();
  }

  void desactivarPlus() {
    _sanesPlus.clear();
    // Sin Plus no quedan marcados WhatsApp ni SMS (índices 2 y 3); notificación y correo siguen.
    _canales[2] = false;
    _canales[3] = false;
    for (final List<bool> c in _canalesRec.values) {
      c[2] = false;
      c[3] = false;
    }
    notifyListeners();
  }

  /// Recordatorios por san (los que administras): «Por dónde» y los 5 avisos.
  final Map<String, List<bool>> _canalesRec = <String, List<bool>>{
    for (final String id in idsSanesAdministrados) id: <bool>[true, false, false, false],
  };
  final Map<String, List<bool>> _avisosRec = <String, List<bool>>{
    for (final String id in idsSanesAdministrados)
      id: List<bool>.filled(5, id == 'oficina'),
  };

  List<bool> canalesRecordatorioDe(String id) =>
      List<bool>.unmodifiable(_canalesRec[id] ?? <bool>[true, false, false, false]);

  void ponerCanalRecordatorio(String id, int i, bool valor) {
    _canalesRec[id]![i] = valor;
    notifyListeners();
  }

  List<bool> avisosDe(String id) =>
      List<bool>.unmodifiable(_avisosRec[id] ?? List<bool>.filled(5, false));

  void ponerAviso(String id, int i, bool valor) {
    _avisosRec[id]![i] = valor;
    notifyListeners();
  }

  bool _recordatoriosActivos(String id) =>
      _canalesRec[id]!.contains(true) && _avisosRec[id]!.contains(true);

  /// «Apagados» o «Activos · por notificación».
  String resumenRecordatorios(String id) => _recordatoriosActivos(id)
      ? tr('Activos · por {textoCanales}', {'textoCanales': textoCanales(_canalesRec[id]!)})
      : tr('Apagados');

  /// Cuántos de los sanes que administras tienen recordatorios activos.
  int get recordatoriosActivos =>
      idsSanesAdministrados.where(_recordatoriosActivos).length;

  /// Vuelve los recordatorios y los avisos a ti a como arrancan.
  void reiniciarCanalesRecordatorio() {
    for (final String id in idsSanesAdministrados) {
      _canalesRec[id] = <bool>[true, false, false, false];
      _avisosRec[id] = List<bool>.filled(5, id == 'oficina');
    }
    _canales
      ..[0] = true
      ..[1] = false
      ..[2] = false
      ..[3] = false;
  }

  // ---------- Tu cuenta de cobro ----------

  CuentaCobro get cuenta => _cuenta;

  void guardarCuenta(CuentaCobro nueva) {
    _cuenta = nueva;
    notifyListeners();
  }

  // ---------- Avisos (canales y motivos) ----------

  /// Teléfono, WhatsApp, SMS y correo.
  List<bool> get canales => List<bool>.unmodifiable(_canales);

  void ponerCanal(int i, bool valor) {
    _canales[i] = valor;
    notifyListeners();
  }

  String get correo => _correo;

  void ponerCorreo(String valor) {
    _correo = valor;
    notifyListeners();
  }

  List<bool> get tipos => List<bool>.unmodifiable(_tipos);

  void ponerTipo(int i, bool valor) {
    _tipos[i] = valor;
    notifyListeners();
  }

  /// «Por notificación y correo».
  String get resumenCanales =>
      _canales.contains(true) ? tr('Por {textoCanales}', {'textoCanales': textoCanales(_canales)}) : tr('Sin avisos');

  // ---------- Sesión e invitaciones ----------

  bool get sesion => _sesion;

  void cerrarSesion() {
    _sesion = false;
    notifyListeners();
  }

  void abrirSesion() {
    _sesion = true;
    notifyListeners();
  }

  /// Avatar elegido por la persona de la sesión (0 a 7); null usa las iniciales.
  int? _avatarYo;
  int? get avatarYo => _avatarYo;

  void ponerAvatar(int? indice) {
    _avatarYo = indice;
    notifyListeners();
  }

  /// Solo quien recibe el turno de la quincena puede confirmar los pagos de ese san.
  /// La persona de la sesión es Yokasta.
  bool puedeConfirmar(San san) {
    if (san.seRifa) return puedeOrganizar(san);
    if (san.porNumeros) return transferenciasQueRecibe(san).isNotEmpty;
    return san.turnoProximo.miembro == yo;
  }

  /// Las transferencias de la próxima fecha que le llegan a la persona de la sesión.
  List<Transferencia> transferenciasQueRecibe(San san) => <Transferencia>[
        for (final Transferencia t in planDePagos(
            san: san, cobranEsaFecha: san.cobros[san.proximaFecha]))
          if (t.para == yo) t,
      ];

  /// Lo que le toca pagar a la persona de la sesión en la próxima fecha (vacío si ese día cobra).
  /// Se calcula «directo»: la parte de la organizadora nunca pasa por ella misma.
  List<Transferencia> pagosDeLaSesion(San san) => <Transferencia>[
        for (final Transferencia t in planDePagos(
            san: san,
            cobranEsaFecha: san.cobros[san.proximaFecha],
            todosVia: PagoVia.directo))
          if (t.de == yo) t,
      ];

  /// Lo que Yokasta paga en cada san, por fecha: la misma lista alimenta Inicio («Te toca») y
  /// Pagos («Tus pagos»), para que nunca se contradigan.
  List<PagoDeYokasta> pagosDeYokasta() {
    final List<PagoDeYokasta> r = <PagoDeYokasta>[
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe(familiar.fechaCuota),
        monto: familiar.cuota,
        para: familiar.turnoProximo.miembro.corto,
        estado: switch (pagoFamiliar) {
          PagoFamiliar.pendiente => EstadoPagoYo.porPagar,
          PagoFamiliar.enviado => EstadoPagoYo.enviado,
          PagoFamiliar.confirmado => EstadoPagoYo.confirmado,
        },
      ),
    ];
    final DateTime? entrega = proximaEntrega(barrio);
    if (entrega != null) {
      r.add(PagoDeYokasta(
        san: barrio,
        fecha: entrega,
        monto: barrio.cuotaDe(yo),
        para: '',
        estado: EstadoPagoYo.propiaLaRecoges,
      ));
    }
    r.add(PagoDeYokasta(
      san: oficina,
      fecha: fechaDe(oficina.fechaCuota),
      monto: oficina.cuota,
      para: '',
      estado: EstadoPagoYo.propiaCuentaPagada,
    ));
    final List<Transferencia> deConta = pagosDeLaSesion(contabilidad);
    if (deConta.isNotEmpty) {
      r.add(PagoDeYokasta(
        san: contabilidad,
        fecha: contabilidad.fechasCobro[contabilidad.proximaFecha],
        monto: deConta.fold(0, (int a, Transferencia x) => a + x.monto),
        para: deConta.length == 1
            ? deConta.first.para.corto
            : deConta.map((Transferencia x) => '${x.para.corto} ${contabilidad.dinero(x.monto)}').join(tr(' y a ')),
        // Cómo va tu pago: lo que diga el libro.
        estado: switch (pagoEn(contabilidad, contabilidad.proximaFecha, yo, deConta.first.para)
            ?.estado) {
          EstadoMovimiento.confirmado => EstadoPagoYo.confirmado,
          EstadoMovimiento.enviado => EstadoPagoYo.enviado,
          _ => EstadoPagoYo.porPagar,
        },
      ));
    }
    // Solo los sanes que la persona tiene.
    r.removeWhere((PagoDeYokasta p) => !sanesTodos.contains(p.san));
    r.sort((PagoDeYokasta a, PagoDeYokasta b) => a.fecha.compareTo(b.fecha));
    return r;
  }

  /// Los pagos de otros sanes que Yokasta ya hizo y se confirmaron, del más nuevo al más viejo
  /// (sin contar las cuotas propias).
  List<PagoDeYokasta> pagosHechosDeYokasta() {
    final List<PagoDeYokasta> r = <PagoDeYokasta>[
      PagoDeYokasta(
        san: oficina,
        fecha: fechaDe('30 nov'),
        monto: oficina.cuota,
        para: Gente.wanda.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '25 nov',
      ),
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe('28 nov'),
        monto: familiar.cuota,
        para: Gente.rafael.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '27 nov',
      ),
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe('21 nov'),
        monto: familiar.cuota,
        para: Gente.altagracia.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '20 nov',
      ),
    ];
    // Contabilidad, primera fecha (27 nov): a quién le tocó pagar según el plan de ese día.
    final List<Transferencia> primera = <Transferencia>[
      for (final Transferencia t in planDePagos(
          san: contabilidad, cobranEsaFecha: contabilidad.cobros[0], todosVia: PagoVia.directo))
        if (t.de == yo) t,
    ];
    if (primera.isNotEmpty) {
      r.add(PagoDeYokasta(
        san: contabilidad,
        fecha: contabilidad.fechasCobro[0],
        monto: primera.fold(0, (int a, Transferencia x) => a + x.monto),
        para: primera.map((Transferencia x) => x.para.corto).join(tr(' y ')),
        estado: EstadoPagoYo.confirmado,
        pagoEl: '27 nov',
      ));
    }
    // Solo los sanes que la persona tiene.
    r.removeWhere((PagoDeYokasta p) => !sanesTodos.contains(p.san));
    r.sort((PagoDeYokasta a, PagoDeYokasta b) => b.fecha.compareTo(a.fecha));
    return r;
  }

  /// Si otros pueden invitarte por tu número (y saber que ya tienes cuenta).
  bool get invitablePorNumero => _invitablePorNumero;

  void ponerInvitable(bool valor) {
    _invitablePorNumero = valor;
    notifyListeners();
  }

  // ---------- Teléfono del registro ----------

  /// En formato internacional: «+18095550142».
  String get telefono => _telefono;

  void ponerTelefono(String celular) {
    _telefono = leerCelular(celular) ?? celular;
    notifyListeners();
  }

  /// El último país que se eligió al escribir un celular (el de siempre es República Dominicana).
  Pais get paisCelular =>
      _paisCelular ?? paisPorIso(_almacen.leer(clavePaisCelular) ?? '') ?? paisPorDefecto;

  set paisCelular(Pais p) {
    _paisCelular = p;
    _almacen.guardar(clavePaisCelular, p.iso);
  }

  Pais? _paisCelular;

  static const String clavePaisCelular = 'misan.pais.celular';

  /// «+1 (809) •••-0123».
  String get telefonoEnmascarado => enmascararTelefono(_telefono);

  /// Termina el registro: abre la sesión y, si venía de una invitación con un pedido hecho antes
  /// de tener cuenta, lo envía ahora. Devuelve el san al que venía, si había.
  SanNuevo? terminarRegistro() {
    abrirSesion();
    final SanNuevo? san = registro.entrandoA;
    final PedidoPropio? pedido = registro.pedidoPendiente;
    registro.entrandoA = null;
    registro.pedidoPendiente = null;
    if (san != null && pedido != null) ponerPedidoPropio(san.codigo, pedido);
    return san;
  }

  // ---------- Bandeja de avisos ----------

  /// Los avisos de la bandeja, coherentes con el estado de las cuotas.
  List<Aviso> get bandeja {
    final String quien = familiar.turnoProximo.miembro.corto;
    final bool wandaPorConfirmar = cuotasOficina.any((CuotaMiembro c) =>
        c.miembro == Gente.wanda && c.estado == EstadoCuota.porConfirmar);
    final List<Aviso> lista = <Aviso>[
      ..._avisosDeRifa,
      ..._avisosDeRevision,
      if (invitacionParaTi case final DivisionDeNumero d)
        Aviso(
          id: 'division-${d.id}',
          tipo: TipoAviso.invitacion,
          grupo: GrupoAviso.hoy,
          texto: d.lineaInvitacion,
          hora: '10:15 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 15),
          ruta: '/division/invitada',
        ),
      if (wandaPorConfirmar)
        Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.captura,
          grupo: GrupoAviso.hoy,
          texto: tr('Wanda E. te envió la cuota del {fechaCuota}. Falta que la confirmes.', {'fechaCuota': oficina.fechaCuota}),
          hora: '9:40 a. m.',
          cuando: DateTime(2026, 12, 3, 9, 40),
          ruta: '/validar',
        )
      else
        Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('Confirmaste la cuota del {fechaCuota} de Wanda E.', {'fechaCuota': oficina.fechaCuota}),
          hora: '9:40 a. m.',
          cuando: DateTime(2026, 12, 3, 9, 40),
          ruta: '/cuotas',
        ),
      if (pagoFamiliar == PagoFamiliar.enviado)
        Aviso(
          id: 'familiar-enviado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('Enviaste tu cuota a {quien} · falta que confirme', {'quien': quien}),
          hora: '10:02 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 2),
          ruta: '/pagos',
        ),
      if (pagoFamiliar == PagoFamiliar.confirmado)
        Aviso(
          id: 'familiar-confirmado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('{quien} confirmó tu cuota', {'quien': quien}),
          hora: '10:20 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 20),
          ruta: '/pagos',
        ),
      Aviso(
        id: 'familiar-recordatorio',
        tipo: TipoAviso.recordatorio,
        grupo: GrupoAviso.semana,
        texto: tr('Tu cuota de {dinero} del San familiar vence el {fechaConDia}', {'dinero': familiar.dinero(familiar.cuota), 'fechaConDia': fechaConDia(familiar.fechaCuota)}),
        hora: fechaCorta(DateTime(2026, 12, 1)),
          cuando: DateTime(2026, 12, 1, 9, 0),
        ruta: '/pagar',
      ),
      Aviso(
        id: 'almacen-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: tr('{corto} te invitó a «{nombre}»', {'corto': sanAlmacen.organiza.corto, 'nombre': sanAlmacen.nombre}),
        hora: '7:50 a. m.',
        cuando: DateTime(2026, 12, 3, 7, 50),
        ruta: '/u/R9T4ALMC',
      ),
      Aviso(
        id: 'primas-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: tr('{corto} te invitó a «{nombre}»', {'corto': sanPrimas.organiza.corto, 'nombre': sanPrimas.nombre}),
        hora: '8:15 a. m.',
          cuando: DateTime(2026, 12, 3, 8, 15),
        ruta: '/invitacion',
      ),
      Aviso(
        id: 'primas-acepto',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.semana,
        texto: tr('Massiel U. aceptó entrar a San del equipo (2 de 8)'),
        hora: 'mar 1 dic', // idiomas: no
          cuando: DateTime(2026, 12, 1, 12, 0),
        ruta: '/invitar',
      ),
      Aviso(
        id: 'primas-no-quiso',
        tipo: TipoAviso.cancelado,
        grupo: GrupoAviso.semana,
        texto: tr('Pedro A. no quiso entrar a San del equipo'),
        hora: 'lun 30 nov', // idiomas: no
          cuando: DateTime(2026, 11, 30, 12, 0),
        ruta: '/invitar',
      ),
      Aviso(
        id: 'cambio-turno',
        tipo: TipoAviso.cambio,
        grupo: GrupoAviso.semana,
        texto: tr('Franklin T. pidió cambiar su turno con Yudelka B.'),
        hora: tr('ayer'),
          cuando: DateTime(2026, 12, 2, 17, 0),
        ruta: '/cambio',
      ),
      Aviso(
        id: 'turno-15dic',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.antes,
        texto: tr('Te toca cobrar el 15 dic: te llegan {dinero} (tu turno de {dinero2} menos tu cuota).', {'dinero': oficina.dinero(18000), 'dinero2': oficina.dinero(20000)}),
        hora: 'sáb 28 nov', // idiomas: no
          cuando: DateTime(2026, 11, 28, 9, 0),
        ruta: '/san/oficina',
      ),
      Aviso(
        id: 'rafael-recibio',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.antes,
        alguienRecibio: true,
        texto: tr('Rafael R. recibió {dinero} del San familiar', {'dinero': familiar.dinero(4000)}),
        hora: 'sáb 28 nov', // idiomas: no
          cuando: DateTime(2026, 11, 28, 15, 0),
        ruta: '/familiar',
      ),
    ];
    // Cada grupo va de lo más reciente a lo más viejo, por la fecha real del aviso.
    lista.sort((Aviso a, Aviso b) {
      final int g = a.grupo.index.compareTo(b.grupo.index);
      return g != 0 ? g : b.cuando.compareTo(a.cuando);
    });
    return lista;
  }

  bool leido(Aviso a) => _leidos.contains(a.id);

  int get sinLeer => bandeja.where((Aviso a) => !leido(a)).length;

  void marcarLeido(Aviso a) {
    if (_leidos.add(a.id)) notifyListeners();
  }

  void marcarTodoLeido() {
    _leidos.addAll(bandeja.map((Aviso a) => a.id));
    notifyListeners();
  }

  // ---------- Historial de una persona ----------

  static const List<String> _horas = <String>[
    '8:12 a. m.', '9:40 a. m.', '11:05 a. m.', '1:30 p. m.', '4:15 p. m.', '7:20 p. m.',
  ];

  /// Cuotas de [m] en [san], la más reciente primero. Sale del libro, como Cuotas y el cuadre.
  List<CuotaHistorial> historialDe(San san, Miembro m) {
    if (san.porNumeros) return _historialNumeros(san, m);
    if (san.seRifa && san.turnos.isEmpty) return _historialRifa(san, m);
    final bool semanal = san.frecuencia == 'semanal';
    final List<Turno> turnos = san.turnos.where((Turno t) => t.numero <= san.proximo).toList();
    // Días antes de la fecha en que se suele confirmar.
    final int antes = semanal ? 0 : 4;
    final Set<int> tarde = <int>{
      if (san.id == 'oficina' && m == Gente.junior) 2,
      if (san.id == 'oficina' && m == Gente.pedro) 3,
    };
    final List<CuotaHistorial> filas = <CuotaHistorial>[];
    for (int i = 0; i < turnos.length; i++) {
      final Turno t = turnos[i];
      final bool ultima = i == turnos.length - 1;
      final Miembro recibe = t.miembro;
      final String quien = recibe == yo ? 'tú' : recibe.corto; // idiomas: no
      if (recibe == m) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.propia));
        continue;
      }
      if (ultima) {
        filas.add(_filaActual(san, t, m, quien));
        continue;
      }
      final RegistroPago? p = pagoEn(san, i, m, recibe);
      if (p == null ||
          (p.cubierta && !p.devuelta) ||
          p.estado == EstadoMovimiento.noLlego ||
          p.estado == EstadoMovimiento.pideOtro) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.atrasado, conAtraso: true));
        continue;
      }
      if (p.estado == EstadoMovimiento.enviado) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.porConfirmar, conCaptura: p.comprobante));
        continue;
      }
      final DateTime dia = fechaDe(t.fecha).subtract(Duration(days: antes));
      filas.add(CuotaHistorial(
        fecha: t.fecha,
        estado: EstadoCuota.confirmado,
        conAtraso: tarde.contains(i),
        confirmo: quien,
        confirmadoEn: '${fechaSinDia(dia)} ${_horas[(i + m.nombre.length) % _horas.length]}',
        conCaptura: true,
      ));
    }
    return filas.reversed.toList();
  }

  /// La fila de una entrega ya pasada en los sanes por números y que se rifan, según el libro.
  CuotaHistorial _filaPasada(San san, int i, Miembro m, String fecha, Miembro recibe, DateTime dia) {
    final RegistroPago? p = _pagoSuyo(san, i, m);
    if (p == null || p.estado == EstadoMovimiento.noLlego || p.estado == EstadoMovimiento.pideOtro) {
      return CuotaHistorial(fecha: fecha, estado: EstadoCuota.atrasado, conAtraso: true);
    }
    if (p.estado == EstadoMovimiento.enviado) {
      return CuotaHistorial(fecha: fecha, estado: EstadoCuota.porConfirmar, conCaptura: p.comprobante);
    }
    return CuotaHistorial(
      fecha: fecha,
      estado: EstadoCuota.confirmado,
      confirmo: recibe == yo ? 'tú' : recibe.corto, // idiomas: no
      confirmadoEn: tr('{fechaSinDia} 10:05 a. m.', {'fechaSinDia': fechaSinDia(dia)}),
      conCaptura: true,
    );
  }

  /// Historial de [m] en un san que se rifa en cada entrega (no tiene turnos): una fila por entrega
  /// hecha, y la entrega en curso con lo que «Confirmar pagos» haya marcado (confirmado o «no llegó»).
  List<CuotaHistorial> _historialRifa(San san, Miembro m) {
    final List<DateTime> fechas = san.fechasCobro;
    if (fechas.isEmpty) return <CuotaHistorial>[];
    final List<Rifa> hechas = rifasDe(san);
    final int actual = hechas.length.clamp(0, fechas.length - 1);
    final Miembro recibe = san.organizadora;
    final List<CuotaHistorial> filas = <CuotaHistorial>[];
    for (int i = 0; i <= actual; i++) {
      final String fecha = fechaSinDia(fechas[i]);
      if (i < hechas.length) {
        if (hechas[i].salieron.any((Boleto b) => b.miembro == m)) {
          filas.add(CuotaHistorial(fecha: fecha, estado: EstadoCuota.propia));
        } else {
          filas.add(_filaPasada(san, i, m, fecha, recibe, fechas[i]));
        }
      } else {
        filas.add(_filaDeRevision(san, m, fecha) ??
            CuotaHistorial(fecha: fecha, estado: EstadoCuota.pendiente));
      }
    }
    return filas.reversed.toList();
  }

  List<CuotaHistorial> _historialNumeros(San san, Miembro m) {
    final List<DateTime> fechas = san.fechasCobro;
    final List<List<Cobro>> cobros = san.cobros;
    // En el san que se rifa la entrega en curso es la que sigue a las rifas ya hechas: es donde
    // «Confirmar pagos» deja lo confirmado y lo que «no llegó».
    final int prox = san.seRifa && fechas.isNotEmpty
        ? rifasDe(san).length.clamp(0, fechas.length - 1)
        : san.proximaFecha;
    final List<CuotaHistorial> filas = <CuotaHistorial>[];
    final DateTime hoyApp = sinTerminar.hoy;
    // Hasta la próxima fecha, y las que el reloj de la app ya pasó.
    for (int i = 0; i < fechas.length && (i <= prox || !fechas[i].isAfter(hoyApp)); i++) {
      final String fecha = fechaSinDia(fechas[i]);
      if (cobros[i].any((Cobro c) => c.miembro == m)) {
        filas.add(CuotaHistorial(fecha: fecha, estado: EstadoCuota.propia));
        continue;
      }
      if (i < prox) {
        filas.add(_filaPasada(san, i, m, fecha, cobros[i].first.miembro, fechas[i]));
      } else {
        // Solo la próxima fecha tiene lo confirmado en «Confirmar pagos»; las que el reloj ya pasó
        // después de ella siguen sin confirmar.
        filas.add((i == prox ? _filaDeRevision(san, m, fecha) : null) ??
            CuotaHistorial(fecha: fecha, estado: EstadoCuota.pendiente));
      }
    }
    return filas.reversed.toList();
  }

  /// La fila de la entrega en curso de un san de turnos: la misma que sale en Cuotas.
  CuotaHistorial _filaActual(San san, Turno t, Miembro m, String quien) {
    CuotaMiembro? c;
    for (final CuotaMiembro q in cuotasDe(san)) {
      if (q.miembro.clave == m.clave) c = q;
    }
    if (c == null) return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.pendiente);
    if (c.estado == EstadoCuota.confirmado) {
      final String d = c.detalle;
      final bool deMuestra = d.startsWith('Confirmado el ');
      // Lo confirmas tú en «Confirmar pagos»; tu propio pago lo confirma quien cobra.
      final bool porTi = m != yo;
      final String cuando = deMuestra
          ? '${d.substring(14)} ${_horas[(m.nombre.length + 3) % _horas.length]}'
          : '${fechaSinDia(hoy)} ${porTi ? '10:05 a. m.' : '10:20 a. m.'}';
      return CuotaHistorial(
        fecha: t.fecha,
        estado: EstadoCuota.confirmado,
        confirmo: quien,
        confirmadoEn: cuando,
        conCaptura: true,
        deRevision: !deMuestra && porTi,
      );
    }
    if (c.estado == EstadoCuota.propia) return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.propia);
    if (c.estado == EstadoCuota.atrasado) {
      return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.atrasado, conAtraso: true);
    }
    return CuotaHistorial(fecha: t.fecha, estado: c.estado, conCaptura: c.estado != EstadoCuota.pendiente);
  }
}

final EstadoApp estado = _crearEstado();

/// Verdadero cuando [estado] ya existe: mientras se crea, [sanesTodos] no puede mirar las
/// divisiones (se llamaría a sí mismo).
bool _estadoCreado = false;

EstadoApp _crearEstado() {
  final EstadoApp e = EstadoApp();
  _estadoCreado = true;
  return e;
}
