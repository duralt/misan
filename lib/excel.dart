import 'datos.dart';

/// Importar y exportar a Excel (CSV): funciones puras, sin pantalla.

const String _bom = '﻿';

const List<String> _meses = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// Sin tildes ni mayúsculas.
String _plano(String s) {
  const String con = 'áàäâéèëêíìïîóòöôúùüûñ';
  const String sin = 'aaaaeeeeiiiioooouuuun';
  final StringBuffer b = StringBuffer();
  for (final int u in s.toLowerCase().runes) {
    final String ch = String.fromCharCode(u);
    final int i = con.indexOf(ch);
    b.write(i >= 0 ? sin[i] : ch);
  }
  return b.toString().trim();
}

/// Deja solo los dígitos. Con 11 que empiezan en 1 quita el 1. Es válido si son 10 y empiezan en
/// 809, 829 u 849. Devuelve «809-555-0141», o nulo si no es válido.
String? normalizarTelefono(String texto) {
  String d = texto.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 11 && d.startsWith('1')) d = d.substring(1);
  if (d.length != 10) return null;
  final String area = d.substring(0, 3);
  if (area != '809' && area != '829' && area != '849') return null;
  return '$area-${d.substring(3, 6)}-${d.substring(6)}';
}

/// Acepta «27/01/2027», «2027-01-27» y «27 ene 2027». Nulo si no se entiende.
DateTime? leerFecha(String texto) {
  final String t = _plano(texto);
  int? dia, mes, anio;
  final RegExpMatch? a = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(t);
  final RegExpMatch? b = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
  final RegExpMatch? c = RegExp(r'^(\d{1,2}) ([a-z]{3,10})\.? (\d{4})$').firstMatch(t);
  if (a != null) {
    dia = int.parse(a.group(1)!);
    mes = int.parse(a.group(2)!);
    anio = int.parse(a.group(3)!);
  } else if (b != null) {
    anio = int.parse(b.group(1)!);
    mes = int.parse(b.group(2)!);
    dia = int.parse(b.group(3)!);
  } else if (c != null) {
    dia = int.parse(c.group(1)!);
    final int i = _meses.indexOf(c.group(2)!.substring(0, 3));
    if (i < 0) return null;
    mes = i + 1;
    anio = int.parse(c.group(3)!);
  } else {
    return null;
  }
  if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return null;
  final DateTime f = DateTime(anio, mes, dia);
  if (f.month != mes || f.day != dia) return null;
  return f;
}

/// «27/01/2027».
String fechaDMA(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// «27 ene 2027».
String fechaConAnio(DateTime d) => '${d.day} ${_meses[d.month - 1]} ${d.year}';

/// Una fila de la tabla tal como se leyó: sin juzgarla todavía.
class FilaImportada {
  const FilaImportada({
    this.nombre = '',
    this.telefono = '',
    this.numeros,
    this.total,
    this.fechaTexto = '',
  });

  final String nombre;
  final String telefono;
  final int? numeros;
  final int? total;
  final String fechaTexto;

  FilaImportada copiar({
    String? nombre,
    String? telefono,
    int? numeros,
    bool sinTotal = false,
    String? fechaTexto,
  }) =>
      FilaImportada(
        nombre: nombre ?? this.nombre,
        telefono: telefono ?? this.telefono,
        numeros: numeros ?? this.numeros,
        total: sinTotal ? null : total,
        fechaTexto: fechaTexto ?? this.fechaTexto,
      );

  /// El teléfono ya normalizado, o nulo si es inválido o está vacío.
  String? get telefonoOk => normalizarTelefono(telefono);
  DateTime? get fecha => fechaTexto.trim().isEmpty ? null : leerFecha(fechaTexto);
}

/// La tabla leída: sus filas y si la primera fila eran títulos.
class TablaLeida {
  const TablaLeida(this.filas, this.conTitulos);

  final List<FilaImportada> filas;
  final bool conTitulos;
}

List<String> _celdas(String linea, String sep) {
  final List<String> r = <String>[];
  final StringBuffer actual = StringBuffer();
  bool entreComillas = false;
  for (int i = 0; i < linea.length; i++) {
    final String ch = linea[i];
    if (ch == '"') {
      if (entreComillas && i + 1 < linea.length && linea[i + 1] == '"') {
        actual.write('"');
        i++;
      } else {
        entreComillas = !entreComillas;
      }
    } else if (ch == sep && !entreComillas) {
      r.add(actual.toString());
      actual.clear();
    } else {
      actual.write(ch);
    }
  }
  r.add(actual.toString());
  return r;
}

/// Lee una tabla pegada de Excel o un CSV. El separador es el que más aparece en la primera línea
/// (tabulador, punto y coma o coma). Los títulos se reconocen por contenido; sin títulos, el orden
/// es Nombre, Teléfono, Números, Total, Fecha.
TablaLeida leerTabla(String texto) {
  final List<String> lineas = texto
      .replaceAll(_bom, '')
      .split(RegExp(r'\r?\n'))
      .where((String l) => l.trim().isNotEmpty)
      .toList();
  if (lineas.isEmpty) return const TablaLeida(<FilaImportada>[], false);
  int cuenta(String c) => c.allMatches(lineas.first).length;
  String sep = '\t';
  int mejor = cuenta('\t');
  if (cuenta(';') > mejor) {
    sep = ';';
    mejor = cuenta(';');
  }
  if (cuenta(',') > mejor) {
    sep = ',';
  }
  final List<List<String>> filas = <List<String>>[for (final String l in lineas) _celdas(l, sep)];

  // Columnas por título.
  final Map<String, int> col = <String, int>{};
  void poner(String campo, int i) => col.putIfAbsent(campo, () => i);
  final List<String> primera = <String>[for (final String c in filas.first) _plano(c)];
  for (int i = 0; i < primera.length; i++) {
    final String c = primera[i];
    if (c.isEmpty || c == 'cobra en total') continue;
    if (c.contains('nombre')) {
      poner('nombre', i);
    } else if (c.contains('tel') ||
        c.contains('cel') ||
        c.contains('whatsapp') ||
        c.contains('movil')) {
      poner('telefono', i);
    } else if (c.contains('num') || c.contains('cant')) {
      poner('numeros', i);
    } else if (c.contains('total') || c.contains('monto') || c.contains('paga')) {
      poner('total', i);
    } else if (c.contains('fecha') || c.contains('cobra')) {
      poner('fecha', i);
    }
  }
  // Una fila con dígitos es de datos, aunque un nombre parezca un título («Marcela»).
  if (primera.any((String c) => RegExp(r'\d').hasMatch(c))) col.clear();
  final bool conTitulos = col.isNotEmpty;
  if (!conTitulos) {
    col['nombre'] = 0;
    col['telefono'] = 1;
    col['numeros'] = 2;
    col['total'] = 3;
    col['fecha'] = 4;
  }
  String celda(List<String> f, String campo) {
    final int? i = col[campo];
    if (i == null || i >= f.length) return '';
    return f[i].trim();
  }

  int? entero(String s) {
    final String d = s.replaceAll(RegExp(r'[^0-9]'), '');
    return d.isEmpty ? null : int.parse(d);
  }

  final List<FilaImportada> r = <FilaImportada>[];
  for (final List<String> f in conTitulos ? filas.skip(1) : filas) {
    if (f.every((String c) => c.trim().isEmpty)) continue;
    r.add(FilaImportada(
      nombre: celda(f, 'nombre'),
      telefono: celda(f, 'telefono'),
      numeros: entero(celda(f, 'numeros')),
      total: entero(celda(f, 'total')),
      fechaTexto: celda(f, 'fecha'),
    ));
  }
  return TablaLeida(r, conTitulos);
}

/// El valor del número si Total ÷ Números da igual en todas las filas; si no, nulo.
int? valorDeFilas(List<FilaImportada> filas) {
  int? valor;
  bool alguno = false;
  for (final FilaImportada f in filas) {
    final int? n = f.numeros;
    final int? t = f.total;
    if (n == null || n <= 0 || t == null) continue;
    if (t % n != 0) return null;
    final int v = t ~/ n;
    if (valor != null && valor != v) return null;
    valor = v;
    alguno = true;
  }
  return alguno ? valor : null;
}

/// Lo que está mal en una fila (la primera cosa), o nulo si está bien.
String? problemaDeFila(FilaImportada f, int valor, {required bool hayFechas}) {
  if (f.nombre.trim().isEmpty) return 'Falta el nombre';
  if (f.telefono.trim().isNotEmpty && f.telefonoOk == null) return 'Revisa este teléfono';
  final int? n = f.numeros;
  if (n == null || n <= 0) return 'Falta la cantidad de números';
  if (f.total != null && f.total != n * valor) {
    return 'El total no cuadra: $n ${n == 1 ? 'número es' : 'números son'} ${rd(n * valor)}';
  }
  if (hayFechas ? f.fecha == null : f.fechaTexto.trim().isNotEmpty && f.fecha == null) {
    return 'No entendí esta fecha';
  }
  return null;
}

/// Los avisos por fecha: cada fecha debe sumar lo mismo. Vacío si todo cuadra o no hay fechas.
List<String> problemasDeFechas(List<FilaImportada> filas) {
  final Map<DateTime, int> sumas = <DateTime, int>{};
  for (final FilaImportada f in filas) {
    final DateTime? d = f.fecha;
    if (d == null || f.numeros == null) continue;
    sumas[d] = (sumas[d] ?? 0) + f.numeros!;
  }
  if (sumas.length < 2) return <String>[];
  final Map<int, int> frecuencia = <int, int>{};
  for (final int s in sumas.values) {
    frecuencia[s] = (frecuencia[s] ?? 0) + 1;
  }
  int comun = sumas.values.first;
  for (final MapEntry<int, int> e in frecuencia.entries) {
    final int actual = frecuencia[comun]!;
    if (e.value > actual || (e.value == actual && e.key > comun)) comun = e.key;
  }
  final List<DateTime> fechas = sumas.keys.toList()..sort();
  return <String>[
    for (final DateTime d in fechas)
      if (sumas[d] != comun)
        '${fechaConAnio(d)} suma ${sumas[d]} ${sumas[d] == 1 ? 'número' : 'números'}; las demás $comun',
  ];
}

String _celdaCsv(String s) =>
    s.contains(',') || s.contains('"') || s.contains('\n') ? '"${s.replaceAll('"', '""')}"' : s;

/// El CSV del san, con BOM UTF-8 y separador coma. Los montos van sin «RD\$» ni comas de miles
/// para que Excel los sume; las fechas, dd/mm/aaaa (dos fechas, separadas por « y »).
String exportarCsv(San san) {
  final List<DateTime> fechas = san.fechasCobro;
  final List<List<Cobro>> cobros = san.cobros;
  final StringBuffer b = StringBuffer(_bom);
  b.write('Nombre,Teléfono,Números,Paga por fecha,Cobra en total,Fecha de cobro\r\n');
  for (final Participacion p in san.participaciones) {
    final List<String> suyas = <String>[
      for (int i = 0; i < cobros.length && i < fechas.length; i++)
        if (cobros[i].any((Cobro c) => c.miembro == p.miembro)) fechaDMA(fechas[i]),
    ];
    b.write(<String>[
      _celdaCsv(p.miembro.nombre),
      _celdaCsv(p.miembro.telefono),
      '${p.numeros}',
      '${p.numeros * san.valorNumero}',
      '${p.numeros * san.cobroPorNumero}',
      _celdaCsv(suyas.join(' y ')),
    ].join(','));
    b.write('\r\n');
  }
  return b.toString();
}

/// Una persona traída de Excel, sin cuenta de cobro todavía.
Miembro miembroImportado(String nombre, String? telefono) {
  final List<String> partes =
      nombre.trim().split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
  final String corto = partes.length > 1
      ? '${partes.first} ${partes[1].substring(0, 1).toUpperCase()}.'
      : (partes.isEmpty ? '' : partes.first);
  return Miembro(
    nombre.trim(),
    corto,
    inicialesDe(nombre.trim()),
    telefono: telefono ?? '',
    cuenta: CuentaCobro(
        banco: '', tipo: '', numero: '', titular: nombre.trim(), documento: ''),
  );
}

int tamanoDeFecha(int total) {
  for (int d = 10; d >= 2; d--) {
    if (total % d == 0) return d;
  }
  return total <= 0 ? 1 : total;
}

int _seqImportacion = 0;

/// El san que sale de las filas ya revisadas. Con fechas, esas fechas y quién cobra en cada una
/// (sin sorteo); sin fechas, un san en formación con la gente puesta, para /asignar.
San sanDeImportacion(List<FilaImportada> filas, int valor, {String nombre = 'San de Excel'}) {
  final List<Miembro> gente = <Miembro>[
    for (final FilaImportada f in filas) miembroImportado(f.nombre, f.telefonoOk),
  ];
  final List<Participacion> part = <Participacion>[
    for (int i = 0; i < filas.length; i++) Participacion(gente[i], filas[i].numeros!),
  ];
  final int total = part.fold(0, (int a, Participacion p) => a + p.numeros);
  final int tope = part.fold(1, (int a, Participacion p) => p.numeros > a ? p.numeros : a);
  final bool hayFechas = filas.isNotEmpty && filas.every((FilaImportada f) => f.fecha != null);
  List<DateTime>? fechasFijas;
  List<List<Cobro>>? cobrosFijos;
  int porFecha = tamanoDeFecha(total);
  Calendario calendario = calendarioDeFrecuencia('mensual');
  DateTime primera = hoyMaqueta;
  if (hayFechas) {
    final List<DateTime> distintas = <DateTime>{for (final FilaImportada f in filas) f.fecha!}
        .toList()
      ..sort();
    fechasFijas = distintas;
    cobrosFijos = <List<Cobro>>[
      for (final DateTime d in distintas)
        <Cobro>[
          for (int i = 0; i < filas.length; i++)
            if (filas[i].fecha == d) Cobro(gente[i], filas[i].numeros!),
        ],
    ];
    porFecha = cobrosFijos.first.fold(0, (int a, Cobro c) => a + c.numeros);
    primera = distintas.first;
    final bool mismoDia = distintas.every((DateTime d) => d.day == primera.day);
    final bool semanas = distintas.length > 1 &&
        distintas.every((DateTime d) => d.weekday == primera.weekday) &&
        distintas[1].difference(distintas[0]).inDays == 7;
    calendario = mismoDia
        ? Calendario(Frecuencia.mensual, <int>[primera.day])
        : (semanas
            ? Calendario(Frecuencia.semanal, <int>[primera.weekday])
            : Calendario(Frecuencia.mensual, <int>[primera.day]));
  }
  final int nFechas = porFecha <= 0 ? 0 : total ~/ porFecha;
  return San(
    id: 'excel-${++_seqImportacion}',
    nombre: nombre,
    rol: Rol.administras,
    cuota: valor,
    frecuencia: calendario.frecuencia.name,
    numeros: total,
    ganancia: 0,
    entrega: valor * total,
    fechaCuota: fechaCorta(primera).substring(4),
    proximo: 0,
    tuNumero: 0,
    administradora: Gente.yokasta.corto,
    gracia: 2,
    orden: OrdenSan.acuerdo,
    ordenFecha: '',
    ordenPor: Gente.yokasta.corto,
    clave: 'EXCEL-$total-$nFechas',
    turnos: const <Turno>[],
    cuotas: const <CuotaMiembro>[],
    modalidad: ModalidadSan.porNumeros,
    pagoVia: PagoVia.directo,
    asignaNumeros: AsignaNumeros.organizadora,
    valorNumero: valor,
    topeNumeros: tope,
    numerosPorFecha: porFecha,
    participaciones: part,
    calendario: calendario,
    primerPago: primera,
    fechasFijas: fechasFijas,
    cobrosFijos: cobrosFijos,
  );
}
