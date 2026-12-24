import '../idioma.dart';
import '../servidor/modo.dart' show modoReal;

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
