import 'dart:convert' show utf8;
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

enum Rol { administras, participas }

enum EstadoTurno { recibio, proximo, futuro }

enum EstadoCuota { confirmado, porConfirmar, pendiente, atrasado, noLlego, propia }

enum OrdenSan { sorteo, papelitos, acuerdo }

enum PagoFamiliar { pendiente, enviado, confirmado }

enum TipoDocumento { cedula, pasaporte }

enum EstadoCambio { pendiente, aprobado, rechazado }

const List<String> _diasSemana = <String>['dom', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb'];
const List<String> _mesesCortos = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// Hoy en la maqueta: jueves 3 de diciembre de 2026.
final DateTime hoyMaqueta = DateTime(2026, 12, 3);

/// DateTime(2026, 12, 5) -> «sáb 5 dic».
String fechaCorta(DateTime d) =>
    '${_diasSemana[d.weekday % 7]} ${d.day} ${_mesesCortos[d.month - 1]}';

/// «5 dic» -> DateTime. De julio a diciembre es 2026; de enero a junio, 2027.
DateTime fechaDe(String corta) {
  final List<String> partes = corta.trim().split(' ');
  final int dia = int.parse(partes[0]);
  final int mes = _mesesCortos.indexOf(partes[1]) + 1;
  return DateTime(mes >= 7 ? 2026 : 2027, mes, dia);
}

/// «5 dic» -> «sáb 5 dic».
String fechaConDia(String corta) => fechaCorta(fechaDe(corta));

enum Frecuencia { quincenal, semanal, mensual }

const List<String> _diasLargos = <String>[
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
];

/// Lunes a viernes ya terminan en «s» en plural.
bool _terminaEnS(int dia) => dia >= 1 && dia <= 5;

/// Nombre del día de la semana (1 = lunes ... 7 = domingo): «sábado».
String nombreDiaSemana(int dia) => _diasLargos[(dia - 1) % 7];

const List<String> _mesesLargos = <String>[
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
  'octubre', 'noviembre', 'diciembre',
];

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
        return d.join(' y ');
      case Frecuencia.semanal:
        return 'los ${nombreDiaSemana(dias.first)}${_terminaEnS(dias.first) ? '' : 's'}';
      case Frecuencia.mensual:
        return 'el día ${dias.first}';
    }
  }

  /// «quincenal (12 y 27)».
  String get frecuenciaTexto {
    final String f = frecuencia == Frecuencia.quincenal
        ? 'quincenal'
        : (frecuencia == Frecuencia.semanal ? 'semanal' : 'mensual');
    return '$f ($descripcion)';
  }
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
        return e.nombre.isEmpty ? 'extra' : 'extra · ${e.nombre}';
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
      return e.nombre.isEmpty ? 'extra' : 'extra · ${e.nombre}';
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
        if (_diaReal(2027, e.mes, n) == dia) return 'Ese día ya es de pago';
      }
    }
    if (!vistos.add(e.mes * 100 + dia)) return 'Ese día ya es de pago';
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
      if (participantes.isEven) return '$k meses';
      return k == 1 ? '1 mes y medio' : '$k meses y medio';
    case Frecuencia.semanal:
      return '$participantes semanas';
    case Frecuencia.mensual:
      return '$participantes meses';
  }
}

/// Un san que todavía se está armando: la gente entra con un código o un enlace.
class SanNuevo {
  const SanNuevo({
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
  });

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

  int get entrega => cuota * participantes;

  List<DateTime> get fechas => fechasDePago(calendario, primerPago, participantes);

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
        return 'Se sortea cuando estén todos';
      case OrdenSan.papelitos:
        return 'Se saca con papelitos, en persona';
      case OrdenSan.acuerdo:
        return 'Lo acuerdan entre todos';
    }
  }

  /// «Quincenal, los 12 y 27».
  String get frecuenciaLinea {
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        return 'Quincenal, los ${calendario.descripcion}';
      case Frecuencia.semanal:
        return 'Semanal, ${calendario.descripcion}';
      case Frecuencia.mensual:
        return 'Mensual, ${calendario.descripcion}';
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
          : '${items.sublist(0, items.length - 1).join(', ')} y ${items.last}';
      lineas.add(
          'En ${_mesesLargos[m - 1]} hay ${deMes.length} ${deMes.length == 1 ? 'pago extra' : 'pagos extra'}: $lista');
    }
    return lineas;
  }

  /// «5 dic» de la primera fecha y «27 feb» de la última.
  String _sinDia(DateTime d) => fechaCorta(d).substring(4);

  /// «Al entrar te comprometes a pagar RD$1,500 cada 12 y 27 durante 4 meses.»
  /// Con pagos extra cuenta todas las cuotas: «... 8 cuotas de RD$1,500 entre el 5 dic y el 27 feb.»
  String get compromiso {
    if (calendario.extras.isNotEmpty) {
      final List<DateTime> f = fechas;
      return 'Al entrar te comprometes a pagar $participantes cuotas de ${rd(cuota)} '
          'entre el ${_sinDia(f.first)} y el ${_sinDia(f.last)}.';
    }
    final String cada;
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        cada = 'cada ${calendario.descripcion}';
        break;
      case Frecuencia.semanal:
        cada = 'cada ${nombreDiaSemana(calendario.dias.first)}';
        break;
      case Frecuencia.mensual:
        cada = 'el día ${calendario.dias.first} de cada mes';
        break;
    }
    return 'Al entrar te comprometes a pagar ${rd(cuota)} $cada durante $duracion.';
  }

  /// «RD$1,500 quincenal (12 y 27)».
  String get cuotaTexto => '${rd(cuota)} ${calendario.frecuenciaTexto}';
}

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

/// El san de muestra de «Invita a tu gente»: lo organizas tú y solo estás tú.
final SanNuevo sanPrimasTuyo = SanNuevo(
  nombre: 'San de las primas',
  cuota: 1500,
  participantes: 8,
  calendario: const Calendario(Frecuencia.quincenal, <int>[12, 27]),
  primerPago: DateTime(2027, 1, 12),
  organiza: Gente.yokasta,
);

/// 20000 -> «20,000».
String miles(int valor) {
  final String s = valor.abs().toString();
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return valor < 0 ? '-${b.toString()}' : b.toString();
}

/// 2000 -> «RD$2,000».
String rd(int valor) => 'RD\$${miles(valor)}';

/// «Ana Lucía Féliz» -> «AF».
String inicialesDe(String nombre) {
  final List<String> partes =
      nombre.trim().split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  if (partes.length == 1) return partes.first.substring(0, 1).toUpperCase();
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
    return 'Pasaporte •••• $fin';
  }
}

class Miembro {
  const Miembro(
    this.nombre,
    this.corto,
    this.iniciales, {
    this.aceptoWhatsApp = true,
    this.avatar,
    required this.cuenta,
  });
  final String nombre;
  final String corto;
  final String iniciales;
  final bool aceptoWhatsApp;

  /// Índice (0 a 7) del avatar elegido; null si usa iniciales.
  final int? avatar;
  final CuentaCobro cuenta;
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
  });

  final String id;
  final String nombre;
  final Rol rol;
  final int cuota;
  final String frecuencia;
  final int numeros;

  /// 0 = sin ganancia.
  final int ganancia;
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

  Turno get turnoProximo => turnos.firstWhere((Turno t) => t.numero == proximo);
  Turno get tuTurno => turnos.firstWhere((Turno t) => t.numero == tuNumero);

  String get resumen {
    final String g = ganancia == 0 ? 'sin ganancia' : 'ganancia ${rd(ganancia)}';
    return '${rd(cuota)} $frecuencia · $numeros números · $g';
  }

  /// «Próximo: tú recibes el 15 dic» o «Próximo: Carolina M. recibe el sáb 5 dic».
  String get proximoTexto {
    final Turno t = turnoProximo;
    final String f = frecuencia == 'semanal' ? 'el ${fechaConDia(t.fecha)}' : 'el ${t.fecha}';
    return proximo == tuNumero
        ? 'Próximo: tú recibes $f'
        : 'Próximo: ${t.miembro.corto} recibe $f';
  }

  EstadoTurno estadoDe(Turno t) {
    if (t.numero < proximo) return EstadoTurno.recibio;
    if (t.numero == proximo) return EstadoTurno.proximo;
    return EstadoTurno.futuro;
  }
}

class Gente {
  Gente._();

  /// Todas las personas de muestra.
  static const List<Miembro> todos = <Miembro>[
    ana, ramon, massiel, pedro, wanda, junior, yokasta, yudelka, franklin, dario,
    altagracia, rafael, carolina, luis, mildred, nena, kelvin,
  ];

  static const Miembro ana = Miembro('Ana Lucía Féliz', 'Ana Lucía F.', 'AF',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7701234561',
          titular: 'Ana Lucía Féliz', documento: '00100000017'));
  static const Miembro ramon = Miembro('Ramón Peña', 'Ramón P.', 'RP', avatar: 0,
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9602345672',
          titular: 'Ramón Peña', documento: '00200112233'));
  static const Miembro massiel = Miembro('Massiel Ureña', 'Massiel U.', 'MU', avatar: 3,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Corriente', numero: '0345678904',
          titular: 'Massiel Ureña', documento: '00300987617'));
  static const Miembro pedro = Miembro('Pedro Almonte', 'Pedro A.', 'PA', avatar: 2,
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1045678123',
          titular: 'Pedro Almonte', documento: '00400334421'));
  static const Miembro wanda = Miembro('Wanda Encarnación', 'Wanda E.', 'WE',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3301298745',
          titular: 'Wanda Encarnación', documento: '00500110093'));
  static const Miembro junior = Miembro('Junior Matos', 'Junior M.', 'JM',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5501234098',
          titular: 'Junior Matos', documento: '00600221139'));
  static const Miembro yokasta = Miembro('Yokasta Rodríguez', 'Yokasta R.', 'YR',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '2001234417',
          titular: 'Yokasta Rodríguez', documento: '00112345673'));
  static const Miembro yudelka = Miembro('Yudelka Batista', 'Yudelka B.', 'YB',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7809876540',
          titular: 'Yudelka Batista', documento: '00700445513'));
  static const Miembro franklin = Miembro('Franklin Tavárez', 'Franklin T.', 'FT',
      aceptoWhatsApp: false,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0456789012',
          titular: 'Franklin Tavárez', documento: '00800556672'));
  static const Miembro dario = Miembro('Darío Santana', 'Darío S.', 'DS',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9608765431',
          titular: 'Darío Santana', documento: '00900667783'));

  static const Miembro altagracia = Miembro('Altagracia Rodríguez', 'Altagracia R.', 'AR',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7703456789',
          titular: 'Altagracia Rodríguez', documento: '01000778892'));
  static const Miembro rafael = Miembro('Rafael Rodríguez', 'Rafael R.', 'RR',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9604567801',
          titular: 'Rafael Rodríguez', documento: '01100455219'));
  static const Miembro carolina = Miembro('Carolina Mejía', 'Carolina M.', 'CM',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0123456789',
          titular: 'Carolina Mejía', documento: '00198765430'));
  static const Miembro luis = Miembro('Luis Rodríguez', 'Luis R.', 'LR',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1046789012',
          titular: 'Luis Rodríguez', documento: '01200788345'));
  static const Miembro mildred = Miembro('Mildred Peña', 'Mildred P.', 'MP',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5502345671',
          titular: 'Mildred Peña', documento: '01300566799'));
  static const Miembro nena = Miembro('Nena Rodríguez', 'Nena R.', 'NR',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3302987651',
          titular: 'Nena Rodríguez', documento: '01400912455'));
  static const Miembro kelvin = Miembro('Kelvin Mejía', 'Kelvin M.', 'KM',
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
  clave: '7K3Q-92XD',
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

San sanPorId(String id) => id == 'familiar' ? familiar : oficina;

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
    h = (((h << 24) & 0xFFFFFFFF) + h * 403) & 0xFFFFFFFF;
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
    required this.ruta,
  });

  final String id;
  final TipoAviso tipo;
  final GrupoAviso grupo;
  final String texto;

  /// Hora si es de hoy; si no, el día («ayer», «mar 1 dic»).
  final String hora;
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
  });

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

const String _horaConfirmacion = 'hoy, 10:05 a. m.';

/// Lo que la persona va escribiendo en el registro (solo en memoria).
class DatosRegistro {
  String nombre = '';
  TipoDocumento tipoDocumento = TipoDocumento.cedula;

  /// Solo dígitos si es cédula; letras y números en mayúsculas si es pasaporte.
  String documento = '';
  String? paisPasaporte;
  String correo = '';

  /// «SMS» o «WhatsApp».
  String canalCodigo = 'SMS';

  /// Si viene de un enlace de invitación, el san al que va a entrar al terminar.
  SanNuevo? entrandoA;
}

/// Lo que cambia al tocar. Las pantallas escuchan con ListenableBuilder.
class EstadoApp extends ChangeNotifier {
  final Set<String> _confirmados = <String>{};
  final Set<String> _noLlego = <String>{};
  final Set<String> _otraCaptura = <String>{};
  final Set<String> _leidos = <String>{'turno-15dic', 'rafael-recibio'};
  String _telefono = '8095550123';
  final DatosRegistro registro = DatosRegistro();
  bool _sesion = true;
  bool _invitablePorNumero = true;
  EstadoCambio _cambio = EstadoCambio.pendiente;
  PagoFamiliar _pagoFamiliar = PagoFamiliar.pendiente;
  bool _captura = false;
  bool _pidioCambio = false;
  bool _plus = false;
  final List<bool> _avisos = <bool>[true, true, true, true, true];
  CuentaCobro _cuenta = Gente.yokasta.cuenta;
  final List<bool> _canales = <bool>[true, true, false, false];
  String _correo = '';
  final List<bool> _tipos = <bool>[true, true, true, true];

  // ---------- Cuotas del san de la oficina ----------

  List<CuotaMiembro> get cuotasOficina {
    return oficina.cuotas.map((CuotaMiembro c) {
      final String n = c.miembro.nombre;
      final bool revisable =
          c.estado == EstadoCuota.porConfirmar ||
          c.estado == EstadoCuota.pendiente ||
          c.estado == EstadoCuota.atrasado;
      if (revisable && _confirmados.contains(n)) {
        return CuotaMiembro(c.miembro, EstadoCuota.confirmado, 'Confirmado $_horaConfirmacion');
      }
      if (c.estado == EstadoCuota.porConfirmar && _otraCaptura.contains(n)) {
        return CuotaMiembro(c.miembro, EstadoCuota.pendiente, 'Le pediste otra captura');
      }
      if (c.estado == EstadoCuota.porConfirmar && _noLlego.contains(n)) {
        return CuotaMiembro(c.miembro, EstadoCuota.noLlego, 'Marcado $_horaConfirmacion');
      }
      return c;
    }).toList();
  }

  int _contar(bool Function(EstadoCuota e) f) =>
      cuotasOficina.where((CuotaMiembro c) => f(c.estado)).length;

  /// Confirmadas más la propia (que cuenta como pagada).
  int get confirmadosOficina =>
      _contar((EstadoCuota e) => e == EstadoCuota.confirmado || e == EstadoCuota.propia);

  int get porConfirmarOficina => _contar((EstadoCuota e) => e == EstadoCuota.porConfirmar);

  /// Pendientes, atrasadas y las que no llegaron.
  int get debenOficina => _contar((EstadoCuota e) =>
      e == EstadoCuota.pendiente || e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);

  int atrasadosDe(San san) {
    if (san.id != 'oficina') return 0;
    return _contar((EstadoCuota e) => e == EstadoCuota.atrasado);
  }

  void confirmarPago(Miembro m) {
    _noLlego.remove(m.nombre);
    _otraCaptura.remove(m.nombre);
    _confirmados.add(m.nombre);
    notifyListeners();
  }

  void deshacerConfirmacion(Miembro m) {
    _confirmados.remove(m.nombre);
    notifyListeners();
  }

  void marcarNoLlego(Miembro m) {
    _confirmados.remove(m.nombre);
    _otraCaptura.remove(m.nombre);
    _noLlego.add(m.nombre);
    notifyListeners();
  }

  /// Quien recibe le pide otra captura a quien pagó: la cuota vuelve a pendiente.
  void pedirOtraCaptura(Miembro m) {
    _confirmados.remove(m.nombre);
    _noLlego.remove(m.nombre);
    _otraCaptura.add(m.nombre);
    notifyListeners();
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

  PagoFamiliar get pagoFamiliar => _pagoFamiliar;

  bool get esperando => _pagoFamiliar == PagoFamiliar.enviado;

  bool get capturaAdjunta => _captura;

  void adjuntarCaptura() {
    _captura = true;
    notifyListeners();
  }

  void enviarPagoFamiliar() {
    _pagoFamiliar = PagoFamiliar.enviado;
    notifyListeners();
  }

  /// Simula que Carolina M. confirma tu pago (no hay servidor en esta maqueta).
  void simularConfirmacionFamiliar() {
    _pagoFamiliar = PagoFamiliar.confirmado;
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

  // ---------- Plus y recordatorios ----------

  bool get plus => _plus;

  void activarPlus() {
    _plus = true;
    notifyListeners();
  }

  void desactivarPlus() {
    _plus = false;
    notifyListeners();
  }

  List<bool> get avisos => List<bool>.unmodifiable(_avisos);

  void ponerAviso(int i, bool valor) {
    _avisos[i] = valor;
    notifyListeners();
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

  /// «Teléfono y WhatsApp».
  String get resumenCanales {
    const List<String> nombres = <String>['Teléfono', 'WhatsApp', 'SMS', 'Correo'];
    final List<String> activos = <String>[
      for (int i = 0; i < nombres.length; i++)
        if (_canales[i]) nombres[i],
    ];
    if (activos.isEmpty) return 'Sin avisos';
    if (activos.length == 1) return activos.first;
    final String ultimo = activos.last;
    return '${activos.sublist(0, activos.length - 1).join(', ')} y $ultimo';
  }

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

  /// Si otros pueden invitarte por tu número (y saber que ya tienes cuenta).
  bool get invitablePorNumero => _invitablePorNumero;

  void ponerInvitable(bool valor) {
    _invitablePorNumero = valor;
    notifyListeners();
  }

  // ---------- Teléfono del registro ----------

  /// Diez dígitos, sin guiones.
  String get telefono => _telefono;

  void ponerTelefono(String digitos) {
    _telefono = digitos;
    notifyListeners();
  }

  /// «809-•••-0123».
  String get telefonoEnmascarado {
    final String t = _telefono;
    if (t.length != 10) return t;
    return '${t.substring(0, 3)}-•••-${t.substring(6)}';
  }

  // ---------- Bandeja de avisos ----------

  /// Los avisos de la bandeja, coherentes con el estado de las cuotas.
  List<Aviso> get bandeja {
    final String quien = familiar.turnoProximo.miembro.corto;
    final bool wandaPorConfirmar = cuotasOficina.any((CuotaMiembro c) =>
        c.miembro == Gente.wanda && c.estado == EstadoCuota.porConfirmar);
    return <Aviso>[
      if (wandaPorConfirmar)
        const Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.captura,
          grupo: GrupoAviso.hoy,
          texto: 'Wanda E. te envió la cuota del 15 dic. Falta que la confirmes.',
          hora: '9:40 a. m.',
          ruta: '/validar',
        )
      else
        const Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: 'Confirmaste la cuota del 15 dic de Wanda E.',
          hora: '9:40 a. m.',
          ruta: '/cuotas',
        ),
      if (_pagoFamiliar == PagoFamiliar.enviado)
        Aviso(
          id: 'familiar-enviado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: 'Enviaste tu cuota a $quien · falta que confirme',
          hora: '10:02 a. m.',
          ruta: '/pagos',
        ),
      if (_pagoFamiliar == PagoFamiliar.confirmado)
        Aviso(
          id: 'familiar-confirmado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: '$quien confirmó tu cuota',
          hora: '10:20 a. m.',
          ruta: '/pagos',
        ),
      Aviso(
        id: 'familiar-recordatorio',
        tipo: TipoAviso.recordatorio,
        grupo: GrupoAviso.semana,
        texto: 'Tu cuota de ${rd(familiar.cuota)} del San familiar vence el ${fechaConDia(familiar.fechaCuota)}',
        hora: fechaCorta(DateTime(2026, 12, 1)),
        ruta: '/pagar',
      ),
      Aviso(
        id: 'primas-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: '${sanPrimas.organiza.corto} te invitó a «${sanPrimas.nombre}»',
        hora: '8:15 a. m.',
        ruta: '/invitacion',
      ),
      Aviso(
        id: 'primas-sorteo',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.hoy,
        texto:
            'Sorteo hecho en San de las primas: te tocó el número 4, recibes el ${fechaCorta(sanPrimas.fechas[3])}',
        hora: '8:30 a. m.',
        ruta: '/san/primas',
      ),
      const Aviso(
        id: 'primas-acepto',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.semana,
        texto: 'Yokasta R. aceptó entrar a San de las primas (5 de 8)',
        hora: 'mar 1 dic',
        ruta: '/invitar',
      ),
      const Aviso(
        id: 'primas-no-quiso',
        tipo: TipoAviso.cancelado,
        grupo: GrupoAviso.semana,
        texto: 'Pedro A. no quiso entrar a San de las primas',
        hora: 'lun 30 nov',
        ruta: '/invitar',
      ),
      const Aviso(
        id: 'cambio-turno',
        tipo: TipoAviso.cambio,
        grupo: GrupoAviso.semana,
        texto: 'Franklin T. pidió cambiar su turno con Yudelka B.',
        hora: 'ayer',
        ruta: '/cambio',
      ),
      const Aviso(
        id: 'turno-15dic',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.antes,
        texto: 'Te toca recibir el 15 dic: RD\$20,000 del San de la oficina',
        hora: 'sáb 28 nov',
        ruta: '/san/oficina',
      ),
      const Aviso(
        id: 'rafael-recibio',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.antes,
        texto: 'Rafael R. recibió RD\$4,000 del San familiar',
        hora: 'sáb 28 nov',
        ruta: '/familiar',
      ),
    ];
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

  /// Cuotas de [m] en [san], la más reciente primero. Sale de los mismos datos que Cuotas.
  List<CuotaHistorial> historialDe(San san, Miembro m) {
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
      final String quien = recibe == Gente.yokasta ? 'tú' : recibe.corto;
      if (recibe == m) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.propia));
        continue;
      }
      if (ultima) {
        filas.add(_filaActual(san, t, m, quien));
        continue;
      }
      if (san.id == 'oficina' && m == Gente.dario && i == 4) {
        filas.add(CuotaHistorial(
            fecha: t.fecha, estado: EstadoCuota.atrasado, conAtraso: true));
        continue;
      }
      final DateTime dia = fechaDe(t.fecha).subtract(Duration(days: antes));
      filas.add(CuotaHistorial(
        fecha: t.fecha,
        estado: EstadoCuota.confirmado,
        conAtraso: tarde.contains(i),
        confirmo: quien,
        confirmadoEn: '${fechaCorta(dia).substring(4)} ${_horas[(i + m.nombre.length) % _horas.length]}',
        conCaptura: true,
      ));
    }
    return filas.reversed.toList();
  }

  CuotaHistorial _filaActual(San san, Turno t, Miembro m, String quien) {
    if (san.id == 'oficina') {
      final CuotaMiembro c = cuotasOficina.firstWhere((CuotaMiembro q) => q.miembro == m);
      switch (c.estado) {
        case EstadoCuota.confirmado:
          final String d = c.detalle;
          String cuando;
          if (d.startsWith('Confirmado el ')) {
            cuando = '${d.substring(14)} ${_horas[(m.nombre.length + 3) % _horas.length]}';
          } else {
            cuando = '${fechaCorta(hoyMaqueta).substring(4)} 10:05 a. m.';
          }
          return CuotaHistorial(
            fecha: t.fecha,
            estado: EstadoCuota.confirmado,
            confirmo: quien,
            confirmadoEn: cuando,
            conCaptura: true,
          );
        case EstadoCuota.propia:
          return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.propia);
        case EstadoCuota.atrasado:
          return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.atrasado, conAtraso: true);
        case EstadoCuota.porConfirmar:
        case EstadoCuota.noLlego:
        case EstadoCuota.pendiente:
          return CuotaHistorial(fecha: t.fecha, estado: c.estado, conCaptura: c.estado != EstadoCuota.pendiente);
      }
    }
    // San familiar: solo tu cuota tiene estado propio; las demás son de muestra.
    if (m == Gente.yokasta) {
      switch (_pagoFamiliar) {
        case PagoFamiliar.pendiente:
          return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.pendiente);
        case PagoFamiliar.enviado:
          return CuotaHistorial(
              fecha: t.fecha, estado: EstadoCuota.porConfirmar, conCaptura: true);
        case PagoFamiliar.confirmado:
          return CuotaHistorial(
            fecha: t.fecha,
            estado: EstadoCuota.confirmado,
            confirmo: quien,
            confirmadoEn: '${fechaCorta(hoyMaqueta).substring(4)} 10:20 a. m.',
            conCaptura: true,
          );
      }
    }
    return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.pendiente);
  }
}

final EstadoApp estado = EstadoApp();
