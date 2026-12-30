import 'dart:typed_data';

import 'datos.dart';
import 'idioma.dart';
import 'paises.dart';
import 'xlsx/escribir_xlsx.dart';
import 'xlsx/leer_xlsx.dart';

/// Importar y exportar a Excel (CSV): funciones puras, sin pantalla.

const String _bom = '﻿';

const List<String> _meses = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic', // idiomas: clave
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

/// El celular en formato internacional («+18095550141»), o nulo si no se entiende. Con «+» o «00»
/// el país se reconoce solo; sin ellos, [porDefecto] o, si no hay, los dominicanos de 10 dígitos
/// de antes (809, 829, 849). Véase `leerCelular`.
String? normalizarTelefono(String texto, {Pais? porDefecto}) =>
    leerCelular(texto, porDefecto: porDefecto);

int _anio(String s) {
  final int n = int.parse(s);
  return s.length <= 2 ? 2000 + n : n;
}

/// Acepta «27/01/2027», «27/01/27», «2027-01-27», «27 ene 2027», «27-ene-27», «27-ene-2027» y pegadas: «27ene2027».
/// 0.35.4: también la fecha larga de Excel («jueves, 17 de diciembre de 2026», «17 de diciembre de 2026») y «set»
/// por septiembre («12-set-2027»). Nulo si no se entiende.
DateTime? leerFecha(String texto) {
  final String t = _plano(texto)
      .replaceFirst(RegExp(r'^(lunes|martes|miercoles|jueves|viernes|sabado|domingo),?\s+'), '')
      .replaceAll(' de ', ' ');
  int? dia, mes, anio;
  final RegExpMatch? a = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2}|\d{4})$').firstMatch(t);
  final RegExpMatch? b = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
  final RegExpMatch? c = RegExp(r'^(\d{1,2})[\s-]*([a-z]{3,10})\.?[\s-]*(\d{2}|\d{4})$').firstMatch(t);
  if (a != null) {
    dia = int.parse(a.group(1)!);
    mes = int.parse(a.group(2)!);
    anio = _anio(a.group(3)!);
  } else if (b != null) {
    anio = int.parse(b.group(1)!);
    mes = int.parse(b.group(2)!);
    dia = int.parse(b.group(3)!);
  } else if (c != null) {
    dia = int.parse(c.group(1)!);
    final String mes3 = c.group(2)!.substring(0, 3);
    int i = _meses.indexOf(mes3 == 'set' ? 'sep' : mes3);
    // En otro idioma, también los meses como los escribe la app («17 Dec 2026»).
    if (i < 0) i = _meses.indexWhere((String m) => _plano(tr(m)).replaceAll('.', '') == c.group(2));
    if (i < 0) return null;
    mes = i + 1;
    anio = _anio(c.group(3)!);
  } else {
    return null;
  }
  if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return null;
  final DateTime f = DateTime(anio, mes, dia);
  if (f.month != mes || f.day != dia) return null;
  return f;
}

/// Días de calendario de [a] a [b] (negativo si [b] va antes), sin que el cambio de hora los mueva.
int _diasEntre(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Las fechas ya leídas, sin los días y meses al revés.
class FechasReparadas {
  const FechasReparadas(this.fechas, this.porTexto, this.corregidas);

  /// Una por cada texto distinto, en el orden del archivo (solo las que se entendieron).
  final List<DateTime> fechas;

  /// Cada texto distinto con la fecha que le tocó.
  final Map<String, DateTime> porTexto;

  /// Cuántas se leyeron con el mes y el día cambiados.
  final int corregidas;
}

/// Excel a veces guarda «12/1/2027» como el 1 de diciembre. Recorre las fechas distintas en el orden
/// del archivo: un texto tipo `a/b/aaaa` tiene hasta dos lecturas (día/mes y mes/día) y se elige la
/// válida más cercana que no quede antes de la fecha anterior ya elegida; si ninguna sirve, la de
/// día/mes. Si leídas como día/mes ya vienen en orden, no se toca nada.
/// 0.35.4: lo de «la más cercana que no quede antes» solo vale si el archivo va ordenado por fecha. Las
/// «fijas» son las que no tienen dos lecturas; si no vienen en orden (el archivo va, por ejemplo, por
/// nombre), una fecha con dos lecturas pasa a mes/día solo si su día/mes cae LEJOS de lo que va de la
/// menor fija a la mayor y su mes/día cae dentro; si no, queda día/mes. «Lejos» es más allá del mayor
/// salto entre dos fijas seguidas (y de 31 días): la primera y la última fecha de un san caen a días de
/// las fijas, no a meses, y esas no se tocan (san quincenal del 5 y el 20: «5/1/2027» es el 5 de enero).
/// 0.38.1: en un archivo por fecha, la PRIMERA fecha con dos lecturas (no tiene anterior) se decide con la racha de
/// fechas dudosas que empieza en ella, recorrida hacia atrás desde la siguiente fecha con una sola lectura: en cada
/// una, la mayor lectura que no quede después de la que sigue. Si no hay esa fecha o una de la racha no tiene lectura
/// que sirva, día/mes como antes. Las demás fechas de la racha siguen con la regla hacia delante.
FechasReparadas repararFechas(List<String> textos) {
  final List<String> distintos = <String>[];
  for (final String x in textos) {
    final String s = x.trim();
    if (s.isNotEmpty && !distintos.contains(s)) distintos.add(s);
  }
  final List<(String, DateTime?, DateTime?)> lecturas = <(String, DateTime?, DateTime?)>[];
  for (final String s in distintos) {
    final DateTime? dm = leerFecha(s);
    DateTime? md;
    final RegExpMatch? m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2}|\d{4})$').firstMatch(s.trim());
    if (m != null) {
      final int a = int.parse(m.group(1)!);
      final int b = int.parse(m.group(2)!);
      if (a != b && a >= 1 && a <= 12 && b >= 1 && b <= 31) {
        final DateTime f = DateTime(_anio(m.group(3)!), a, b);
        if (f.month == a && f.day == b) md = f;
      }
    }
    lecturas.add((s, dm, md));
  }
  bool enOrden = true;
  DateTime? previa;
  for (final (String, DateTime?, DateTime?) l in lecturas) {
    final DateTime? d = l.$2 ?? l.$3;
    if (d == null) continue;
    if (previa != null && d.isBefore(previa)) enOrden = false;
    previa = d;
  }
  final List<DateTime> fijas = <DateTime>[
    for (final (String, DateTime?, DateTime?) l in lecturas)
      if (l.$2 != null && l.$3 == null) l.$2!,
  ];
  bool fijasEnOrden = true;
  for (int i = 1; i < fijas.length; i++) {
    if (fijas[i].isBefore(fijas[i - 1])) fijasEnOrden = false;
  }
  final List<DateTime> fijasOrdenadas = <DateTime>[...fijas]..sort();
  bool entreFijas(DateTime d) =>
      fijasOrdenadas.isNotEmpty && !d.isBefore(fijasOrdenadas.first) && !d.isAfter(fijasOrdenadas.last);
  int margenDias = 31;
  for (int i = 1; i < fijasOrdenadas.length; i++) {
    final int salto = _diasEntre(fijasOrdenadas[i - 1], fijasOrdenadas[i]);
    if (salto > margenDias) margenDias = salto;
  }
  bool lejosDeFijas(DateTime d) =>
      fijasOrdenadas.isNotEmpty &&
      (_diasEntre(d, fijasOrdenadas.first) > margenDias || _diasEntre(fijasOrdenadas.last, d) > margenDias);
  final List<DateTime> fechas = <DateTime>[];
  final Map<String, DateTime> porTexto = <String, DateTime>{};
  int corregidas = 0;
  DateTime? anterior;
  /// La primera fecha con dos lecturas (sin anterior) en [i]: se toma la racha de fechas dudosas que empieza ahí
  /// hasta la primera con una sola lectura (`luego`) y se recorre HACIA ATRÁS con `tope = luego`: en cada posición
  /// se queda la mayor de sus lecturas que no quede después del tope, y esa pasa a ser el tope. Nulo (día/mes, como
  /// antes) si no hay `luego` o alguna posición no tiene lectura que sirva.
  DateTime? primeraHaciaAtras(int i) {
    final List<int> racha = <int>[];
    DateTime? luego;
    for (int j = i; j < lecturas.length; j++) {
      final DateTime? a = lecturas[j].$2;
      final DateTime? b = lecturas[j].$3;
      if (a != null && b != null) {
        racha.add(j);
      } else if (a != null || b != null) {
        luego = a ?? b;
        break;
      }
    }
    if (luego == null) return null;
    DateTime tope = luego;
    for (final int j in racha.reversed) {
      final List<DateTime> sirven = <DateTime>[
        for (final DateTime? d in <DateTime?>[lecturas[j].$2, lecturas[j].$3])
          if (d != null && !d.isAfter(tope)) d,
      ];
      if (sirven.isEmpty) return null;
      sirven.sort();
      tope = sirven.last;
    }
    return tope;
  }

  for (int i = 0; i < lecturas.length; i++) {
    final (String, DateTime?, DateTime?) l = lecturas[i];
    final DateTime? dm = l.$2;
    final DateTime? md = l.$3;
    DateTime? elegida = dm ?? md;
    if (!enOrden && fijasEnOrden && dm != null && md != null && anterior == null) {
      // 0.38.1: la primera fecha con dos lecturas no tiene anterior: se decide hacia atrás desde la siguiente fija.
      elegida = primeraHaciaAtras(i) ?? dm;
    } else if (!enOrden && !fijasEnOrden && dm != null && md != null) {
      // El archivo no va por fecha: solo se cambia la que cae lejos de las fijas y al revés cae dentro.
      elegida = lejosDeFijas(dm) && entreFijas(md) ? md : dm;
    } else if (!enOrden && dm != null && md != null && anterior != null) {
      final DateTime antes = anterior;
      final List<DateTime> buenas = <DateTime>[
        if (!dm.isBefore(antes)) dm,
        if (!md.isBefore(antes)) md,
      ];
      if (buenas.isNotEmpty) {
        buenas.sort((DateTime x, DateTime y) => x.difference(antes).compareTo(y.difference(antes)));
        elegida = buenas.first;
      } else {
        elegida = dm;
      }
    }
    if (elegida == null) continue;
    if (dm != null && md != null && elegida == md) corregidas++;
    fechas.add(elegida);
    porTexto[l.$1] = elegida;
    anterior = elegida;
  }
  return FechasReparadas(fechas, porTexto, corregidas);
}

/// «27/01/2027».
String fechaDMA(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// «27 ene 2027».
String fechaConAnio(DateTime d) => '${d.day} ${tr(_meses[d.month - 1])} ${d.year}';

/// Una fila de la tabla tal como se leyó: sin juzgarla todavía.
/// Lo que se leyó de una celda de cantidad de números.
class CantidadLeida {
  const CantidadLeida(this.enteros, {this.medio = false, this.fraccion = false});

  final int? enteros;
  final bool medio;
  final bool fraccion;
}

/// Lee «5», «0.5», «0,5», «.5», «½», «1/2», «medio», «1.5», «1,5», «1½», «1 1/2». Otra fracción
/// («0.25», «1/3») queda marcada con `fraccion`. Los centavos de «5.00» se quitan.
CantidadLeida leerCantidad(String texto) {
  final String t = _plano(texto).replaceAll('\u00a0', ' ').trim();
  if (t.isEmpty) return const CantidadLeida(null);
  if (RegExp(r'^medio( numero)?$').hasMatch(t)) return const CantidadLeida(0, medio: true);
  final RegExpMatch? m = RegExp(r'^(\d+)?\s*½$').firstMatch(t);
  if (m != null) return CantidadLeida(int.parse(m.group(1) ?? '0'), medio: true);
  final RegExpMatch? f = RegExp(r'^(?:(\d+)\s+)?(\d+)\s*/\s*(\d+)$').firstMatch(t);
  if (f != null) {
    final int e = int.parse(f.group(1) ?? '0');
    final int a = int.parse(f.group(2)!);
    final int b = int.parse(f.group(3)!);
    if (b != 0 && a * 2 == b) return CantidadLeida(e, medio: true);
    return CantidadLeida(e, fraccion: true);
  }
  final RegExpMatch? d = RegExp(r'^(\d*)[.,](\d{1,2})$').firstMatch(t);
  if (d != null) {
    final int e = int.parse(d.group(1)!.isEmpty ? '0' : d.group(1)!);
    final String dec = d.group(2)!;
    if (dec == '5' || dec == '50') return CantidadLeida(e, medio: true);
    if (dec == '0' || dec == '00') return CantidadLeida(e);
    return CantidadLeida(e, fraccion: true);
  }
  final String digitos = t.replaceAll(RegExp(r'[^0-9]'), '');
  return CantidadLeida(digitos.isEmpty ? null : int.parse(digitos));
}

class FilaImportada {
  const FilaImportada({
    this.nombre = '',
    this.telefono = '',
    this.numeros,
    this.total,
    this.fechaTexto = '',
    this.medio = false,
    this.fraccion = false,
  });

  final String nombre;
  final String telefono;

  /// La parte entera de los números («1» en «1½»; 0 en «½»); nulo si la celda está vacía.
  final int? numeros;

  /// Si a [numeros] se le suma medio número («½», «0,5», «1/2», «medio», «1.5»).
  final bool medio;

  /// Si la celda trae otra fracción («0.25», «1/3»): lo mínimo es medio número.
  final bool fraccion;

  /// Lo que lleva, en mitades de número (nulo si falta). «1½» son 3.
  int? get unidades => numeros == null && !medio ? null : (numeros ?? 0) * 2 + (medio ? 1 : 0);
  final int? total;
  final String fechaTexto;

  FilaImportada copiar({
    String? nombre,
    String? telefono,
    int? numeros,
    bool sinTotal = false,
    String? fechaTexto,
    CantidadLeida? cantidad,
  }) =>
      FilaImportada(
        nombre: nombre ?? this.nombre,
        telefono: telefono ?? this.telefono,
        numeros: cantidad != null ? cantidad.enteros : (numeros ?? this.numeros),
        total: sinTotal ? null : total,
        fechaTexto: fechaTexto ?? this.fechaTexto,
        medio: cantidad != null ? cantidad.medio : (numeros != null ? false : medio),
        fraccion: cantidad != null ? cantidad.fraccion : (numeros != null ? false : fraccion),
      );

  /// Lo que lleva, para escribirlo en una celda: «5», «0.5», «1.5».
  String get cantidadEditable =>
      numeros == null && !medio ? '' : (medio ? '${numeros ?? 0}.5' : '$numeros');

  /// El teléfono ya normalizado, o nulo si es inválido o está vacío.
  String? get telefonoOk => normalizarTelefono(telefono);
  DateTime? get fecha => fechaTexto.trim().isEmpty ? null : leerFecha(fechaTexto);

  /// Si la columna de fecha trae un texto en vez de una fecha: «primero», «primer» o «1ro» pide
  /// la primera fecha (0); «último», «ultimo» o «final» pide la última (-1). Cualquier otro texto
  /// no es pedido (ni error): la persona queda sin fecha.
  int? get pedido {
    if (fechaTexto.trim().isEmpty || fecha != null) return null;
    final String s = _plano(fechaTexto);
    if (s.contains('primer') || s.contains('1ro') || s.contains('1er')) return 0;
    if (s.contains('ultimo') || s.contains('final')) return -1;
    return null;
  }
}

/// La tabla leída: sus filas y si la primera fila eran títulos.
class TablaLeida {
  const TablaLeida(this.filas, this.conTitulos, {this.totalEsCobro = false});

  final List<FilaImportada> filas;
  final bool conTitulos;

  /// La columna de montos es lo que cobra cada quien («Montos», «Cobra»), no lo que paga.
  final bool totalEsCobro;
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
  return _leerTabla(texto);
}

/// 0.34.0: si el texto de una celda es un celular: 10 dígitos, u 11 empezando en 1, con o sin guiones, espacios,
/// puntos, paréntesis o «+».
bool pareceCelular(String texto) {
  final String t = texto.trim();
  if (t.isEmpty || !RegExp(r'^[\d\s\-().+]+$').hasMatch(t)) return false;
  final String d = t.replaceAll(RegExp(r'[^0-9]'), '');
  return d.length == 10 || (d.length == 11 && d.startsWith('1'));
}

/// Una columna cuyos datos son celulares (la mayoría de sus celdas llenas) es la de teléfono, diga lo que diga su
/// título («Numero», «Cel», «Contacto»).
bool _esColumnaDeTelefonos(List<List<String>> filas, int i) {
  int llenas = 0;
  int celulares = 0;
  for (final List<String> f in filas.skip(1)) {
    if (i >= f.length || f[i].trim().isEmpty) continue;
    llenas++;
    if (pareceCelular(f[i])) celulares++;
  }
  return llenas > 0 && celulares * 2 > llenas;
}

/// Una columna cuyos datos son fechas es la de fechas, diga lo que diga su título («Cobra»).
bool _esColumnaDeFechas(List<List<String>> filas, int i) {
  for (final List<String> f in filas.skip(1)) {
    if (i < f.length && f[i].trim().isNotEmpty) return leerFecha(f[i].trim()) != null;
  }
  return false;
}

/// El separador de una línea: el que más aparece (tabulador, punto y coma o coma).
String _separadorDe(String linea) {
  int cuenta(String c) => c.allMatches(linea).length;
  String sep = '\t';
  int mejor = cuenta('\t');
  if (cuenta(';') > mejor) {
    sep = ';';
    mejor = cuenta(';');
  }
  if (cuenta(',') > mejor) {
    sep = ',';
  }
  return sep;
}

// idiomas: claves
const List<String> _titulosDeLaPlantilla = <String>[
  'Nombre', 'Números', 'Teléfono', 'Fecha de cobro', 'Fecha de cobro (opcional)',
];
// idiomas: dentro

/// El título de una columna, sin tildes ni mayúsculas. Los de la plantilla en otro idioma se leen como en español:
/// quien bajó la plantilla en inglés la puede volver a subir.
String _titulo(String celda) {
  final String p = _plano(celda);
  for (final String t in _titulosDeLaPlantilla) {
    if (p.isNotEmpty && p == _plano(tr(t))) return _plano(t);
  }
  return p;
}

/// 0.35.4: si una fila tiene pinta de títulos: al menos dos celdas con texto, una de nombre (los mismos títulos
/// de nombre que reconoce [leerTabla]) y ningún dígito.
bool _esFilaDeTitulos(List<String> celdas) {
  final List<String> p = <String>[for (final String c in celdas) _titulo(c)];
  if (p.where((String c) => c.isNotEmpty).length < 2) return false;
  if (p.any((String c) => RegExp(r'\d').hasMatch(c))) return false;
  return p.any((String c) =>
      c.contains('nombre') ||
      c.contains('participante') ||
      c.contains('integrante') ||
      c.contains('persona') ||
      c.contains('miembro'));
}

/// 0.35.4: la fila de títulos cuando encima hay un título («San Navideño 2026»): entre las primeras 5 filas no
/// vacías, la primera con pinta de títulos, y solo si todas las de arriba tienen como mucho una celda con texto.
/// 0 si no hay ninguna así (todo sigue como siempre).
int _filaDeTitulos(List<List<String>> filas) {
  int vistas = 0;
  for (int i = 0; i < filas.length; i++) {
    final int llenas = filas[i].where((String c) => c.trim().isNotEmpty).length;
    if (llenas == 0) continue;
    if (vistas >= 5) return 0;
    vistas++;
    if (_esFilaDeTitulos(filas[i])) return i;
    if (llenas > 1) return 0;
  }
  return 0;
}

/// Los rótulos de la fila de sumas (sin tildes, en minúsculas y sin «:» al final).
// idiomas: fuera
const Set<String> _rotulosDeSumas = <String>{
  'total',
  'totales',
  'total general',
  'subtotal',
  'subtotales',
  'suma',
  'sumas',
};
// idiomas: dentro

TablaLeida _leerTabla(String texto) {
  final List<String> todas = texto
      .replaceAll(_bom, '')
      .split(RegExp(r'\r?\n'))
      .where((String l) => l.trim().isNotEmpty)
      .toList();
  if (todas.isEmpty) return const TablaLeida(<FilaImportada>[], false);
  // 0.35.4: lo que hay encima de la fila de títulos (un título como «San Navideño 2026») se descarta. Cada
  // candidata se parte con su propio separador.
  int titulos = 0;
  for (int i = 1; i < todas.length && i < 5; i++) {
    final String s = _separadorDe(todas[i]);
    if (_filaDeTitulos(<List<String>>[for (final String l in todas.take(i + 1)) _celdas(l, s)]) == i) {
      titulos = i;
      break;
    }
  }
  final List<String> lineas = todas.sublist(titulos);
  final String sep = _separadorDe(lineas.first);
  final List<List<String>> filas = <List<String>>[for (final String l in lineas) _celdas(l, sep)];

  // Columnas por título.
  final Map<String, int> col = <String, int>{};
  void poner(String campo, int i) => col.putIfAbsent(campo, () => i);
  final List<String> primera = <String>[for (final String c in filas.first) _titulo(c)];
  bool totalEsCobro = false;
  for (int i = 0; i < primera.length; i++) {
    final String c = primera[i];
    if (c.isEmpty || c == 'cobra en total') continue;
    // 0.34.0: una columna de celulares es la de teléfono aunque su título diga «Numero».
    if (!c.contains('nombre') && !c.contains('participante') && _esColumnaDeTelefonos(filas, i)) {
      poner('telefono', i);
      continue;
    }
    if (c.contains('nombre') ||
        c.contains('participante') ||
        c.contains('integrante') ||
        c.contains('persona') ||
        c.contains('miembro')) {
      poner('nombre', i);
    } else if (c.contains('tel') ||
        c.contains('cel') ||
        c.contains('whatsapp') ||
        c.contains('movil')) {
      poner('telefono', i);
    } else if (c.contains('num') || c.contains('cant')) {
      poner('numeros', i);
    } else if (_esColumnaDeFechas(filas, i)) {
      poner('fecha', i);
    } else if (c.contains('total') ||
        c.contains('monto') ||
        c.contains('paga') ||
        c.contains('cobra') ||
        c.contains('recibe')) {
      if (!col.containsKey('total')) {
        totalEsCobro = !c.contains('paga') &&
            (c.contains('monto') || c.contains('cobra') || c.contains('recibe'));
      }
      poner('total', i);
    } else if (c.contains('fecha') || c.contains('entrega')) {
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
    // «10,000.00» y «10.000,50»: se quitan los centavos, no los miles.
    final String sinCentavos = s.replaceFirst(RegExp(r'[.,]\d{1,2}\s*$'), '');
    final String d = sinCentavos.replaceAll(RegExp(r'[^0-9]'), '');
    return d.isEmpty ? null : int.parse(d);
  }

  final List<FilaImportada> r = <FilaImportada>[];
  for (final List<String> f in conTitulos ? filas.skip(1) : filas) {
    if (f.every((String c) => c.trim().isEmpty)) continue;
    final String nombre = celda(f, 'nombre');
    final String plano = _plano(nombre);
    // La fila de abajo con las sumas. 0.35.4: también «Total general», «TOTAL:», «Subtotal», «Suma»…
    if (_rotulosDeSumas.contains(plano.replaceAll(RegExp(r'[\s:.]+$'), ''))) continue;
    final CantidadLeida cant = leerCantidad(celda(f, 'numeros'));
    r.add(FilaImportada(
      nombre: nombre,
      telefono: celda(f, 'telefono'),
      numeros: cant.enteros,
      medio: cant.medio,
      fraccion: cant.fraccion,
      total: entero(celda(f, 'total')),
      fechaTexto: celda(f, 'fecha'),
    ));
  }
  return TablaLeida(r, conTitulos, totalEsCobro: conTitulos && totalEsCobro);
}

/// Las filas con las fechas que Excel guardó al revés ya corregidas, y cuántas eran.
({List<FilaImportada> filas, int corregidas}) repararFilas(List<FilaImportada> filas) {
  final FechasReparadas r =
      repararFechas(<String>[for (final FilaImportada f in filas) f.fechaTexto]);
  FilaImportada reparada(FilaImportada f) {
    final DateTime? d = r.porTexto[f.fechaTexto.trim()];
    if (d == null || leerFecha(f.fechaTexto) == d) return f;
    return f.copiar(fechaTexto: fechaDMA(d));
  }

  return (filas: <FilaImportada>[for (final FilaImportada f in filas) reparada(f)], corregidas: r.corregidas);
}

/// El valor del número (lo que paga por fecha) si Total ÷ Números da igual en todas las filas;
/// si no, nulo. Con [totalEsCobro], el total es lo que cobra y hay que dividirlo entre las [fechas].
int? valorDeFilas(List<FilaImportada> filas, {bool totalEsCobro = false, int fechas = 0}) {
  if (totalEsCobro && fechas <= 0) return null;
  int? valor;
  bool alguno = false;
  for (final FilaImportada f in filas) {
    final int? n = f.unidades;
    final int? t = f.total;
    if (n == null || n <= 0 || t == null) continue;
    if ((t * 2) % n != 0) return null;
    int v = t * 2 ~/ n;
    if (totalEsCobro) {
      if (v % fechas != 0) return null;
      v = v ~/ fechas;
    }
    if (valor != null && valor != v) return null;
    valor = v;
    alguno = true;
  }
  return alguno ? valor : null;
}

/// Lo que está mal en una fila (la primera cosa), o nulo si está bien. [multiploTotal] es cuántas
/// veces el valor está en el total de una fila (1 si es lo que paga por fecha; las fechas si es lo
/// que cobra); nulo para no revisar el total.
String? problemaDeFila(FilaImportada f, int valor,
    {required bool hayFechas, int? multiploTotal = 1}) {
  if (f.nombre.trim().isEmpty) return tr('Falta el nombre');
  final String? celularMalo = problemaDeCelular(f.telefono);
  if (celularMalo != null) return celularMalo;
  final int? n = f.unidades;
  // Medio o enteros: ½, 1, 2, 3… (1.5 y 2.5 no se aceptan, ni 0.25).
  if (f.fraccion || (n != null && !cantidadValida(n, 2))) return textoMediosOEnteros;
  if (n == null || n <= 0) return tr('Falta la cantidad de números');
  if (multiploTotal != null && f.total != null && f.total != n * valor * multiploTotal ~/ 2) {
    return tr('El total no cuadra: {cantidadTexto} {v1} {pesos}', {'cantidadTexto': cantidadTexto(n, 2), 'v1': n <= 2 ? tr('es') : tr('son'), 'pesos': pesos(n * valor * multiploTotal ~/ 2)});
  }
  // Un texto que no es fecha ni «primero»/«último»: se dice antes de crear (nada se ignora en silencio).
  if (f.fechaTexto.trim().isNotEmpty && f.fecha == null && f.pedido == null) {
    return tr('No entendimos la fecha “{fechaTexto}”. Corrígela o déjala vacía.', {'fechaTexto': f.fechaTexto.trim()});
  }
  return null;
}

/// Los renglones de quien aparece en más de una fecha (el mismo teléfono o, si no hay, el mismo
/// nombre): cada persona cobra en una sola fecha. No se juntan: se marcan para que se corrijan.
Set<int> filasEnDosFechas(List<FilaImportada> filas) {
  String clave(FilaImportada f) {
    final String tel = leerCelular(f.telefono) ?? f.telefono.replaceAll(RegExp(r'[^0-9]'), '');
    return tel.isNotEmpty ? 't$tel' : 'n${_plano(f.nombre)}';
  }

  final Map<String, Set<DateTime>> fechas = <String, Set<DateTime>>{};
  for (final FilaImportada f in filas) {
    final DateTime? d = f.fecha;
    if (f.nombre.trim().isEmpty || d == null) continue;
    (fechas[clave(f)] ??= <DateTime>{}).add(d);
  }
  return <int>{
    for (int i = 0; i < filas.length; i++)
      if (filas[i].nombre.trim().isNotEmpty && (fechas[clave(filas[i])]?.length ?? 0) > 1) i,
  };
}

/// Los avisos por fecha: cada fecha debe sumar lo mismo. Vacío si todo cuadra o no hay fechas. 0.34.0: un solo
/// aviso con hasta 3 ejemplos: «Cada fecha tiene que sumar los mismos números: el 17 dic 2026 suma 9 y el 24 dic
/// 2026 suma 11.»
List<String> problemasDeFechas(List<FilaImportada> filas) {
  final Map<DateTime, int> sumas = <DateTime, int>{};
  for (final FilaImportada f in filas) {
    final DateTime? d = f.fecha;
    if (d == null || f.unidades == null) continue;
    sumas[d] = (sumas[d] ?? 0) + f.unidades!;
  }
  if (sumas.length < 2 || sumas.values.toSet().length == 1) return <String>[];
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
  final List<DateTime> distintas = <DateTime>[
    for (final DateTime d in fechas)
      if (sumas[d] != comun) d,
  ];
  List<DateTime> ejemplos = distintas.take(3).toList();
  if (ejemplos.length == 1) {
    // Con una sola distinta se pone al lado una de las que sí suman lo de las demás.
    final DateTime otra = fechas.firstWhere((DateTime d) => sumas[d] == comun);
    ejemplos = <DateTime>[otra, ejemplos.first]..sort();
  }
  final List<String> partes = <String>[
    for (final DateTime d in ejemplos) tr('el {fechaConAnio} suma {cantidadSola}', {'fechaConAnio': fechaConAnio(d), 'cantidadSola': cantidadSola(sumas[d]!, 2)}),
  ];
  final String lista = partes.length == 1
      ? partes.first
      : tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
  return <String>[tr('Cada fecha tiene que sumar los mismos números: {lista}.', {'lista': lista})];
}

/// 0.34.0: si TODAS las filas traen fecha y cada fecha suma lo mismo (S, en mitades de número) y S × fechas = el
/// total, devuelve S: es lo que cobra cada fecha. Nulo si no se puede saber así.
int? porFechaDeFilas(List<FilaImportada> filas) {
  final Map<DateTime, int> sumas = <DateTime, int>{};
  int total = 0;
  for (final FilaImportada f in filas) {
    final int? u = f.unidades;
    if (u == null || u <= 0) continue;
    final DateTime? d = f.fecha;
    if (d == null) return null;
    sumas[d] = (sumas[d] ?? 0) + u;
    total += u;
  }
  if (sumas.isEmpty || sumas.values.toSet().length != 1) return null;
  final int s = sumas.values.first;
  return s * sumas.length == total ? s : null;
}

/// 0.34.0: las fechas del Excel, en orden, si el san tiene que ser «a la medida»: todas las filas traen fecha,
/// cada fecha suma lo mismo y esas fechas NO calzan con un calendario semanal, quincenal o mensual de los que
/// la app sabe hacer. Nulo si calzan (todo sigue como siempre) o si no se puede saber.
List<DateTime>? fechasAMedida(List<FilaImportada> filas) {
  if (porFechaDeFilas(filas) == null) return null;
  final List<DateTime> distintas = <DateTime>{
    for (final FilaImportada f in filas)
      if (f.fecha != null) f.fecha!,
  }.toList()
    ..sort();
  if (distintas.length < 2) return null;
  final DateTime p = distintas.first;
  final Set<int> dias = <int>{for (final DateTime d in distintas) d.day};
  final List<Calendario> candidatos = <Calendario>[
    Calendario(Frecuencia.mensual, <int>[p.day]),
    Calendario(Frecuencia.semanal, <int>[p.weekday]),
    if (dias.length == 2) Calendario(Frecuencia.quincenal, dias.toList()..sort()),
  ];
  bool iguales(List<DateTime> a, List<DateTime> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].year != b[i].year || a[i].month != b[i].month || a[i].day != b[i].day) return false;
    }
    return true;
  }

  for (final Calendario c in candidatos) {
    if (iguales(fechasDePago(c, p, distintas.length), distintas)) return null;
  }
  return distintas;
}

String _celdaCsv(String s) =>
    s.contains(',') || s.contains('"') || s.contains('\n') ? '"${s.replaceAll('"', '""')}"' : s;

/// El CSV del san, con BOM UTF-8 y separador coma. Los montos van sin «RD\$» ni comas de miles
/// para que Excel los sume; las fechas, dd/mm/aaaa (dos fechas, separadas por « y »).
String exportarCsv(San san) {
  final StringBuffer b = StringBuffer(_bom);
  for (final List<String> f in filasDeSan(san)) {
    b.write(f.map(_celdaCsv).join(','));
    b.write('\r\n');
  }
  return b.toString();
}

/// «5», «0.5», «1.5»: la cantidad para una celda de Excel.
String _decimalDeUnidades(int unidades, int escala) {
  if (escala != 2) return '$unidades';
  return unidades.isOdd ? '${unidades ~/ 2}.5' : '${unidades ~/ 2}';
}

/// Las filas del san para exportar: títulos y una fila por persona, con los montos sin «RD\$».
List<List<String>> filasDeSan(San san) {
  final List<DateTime> fechas = san.fechasCobro;
  final List<List<Cobro>> cobros = san.cobros;
  final bool conGanancia = san.gananciaPct > 0;
  return <List<String>>[
    <String>[
      tr('Nombre'),
      tr('Teléfono'),
      tr('Números'),
      conMoneda(tr('Paga por fecha'), san.moneda),
      conMoneda(tr('Cobra en total'), san.moneda),
      tr('Fecha de cobro'),
      if (conGanancia) conMoneda(tr('Comisión de quien organiza'), san.moneda),
    ],
    for (final Participacion p in san.participaciones)
      <String>[
        p.miembro.nombre,
        p.miembro.telefono,
        _decimalDeUnidades(p.numeros, san.escala),
        '${san.cuotaDeUnidades(p.numeros)}',
        '${san.cobroDeUnidades(p.numeros)}',
        <String>[
          for (int i = 0; i < cobros.length && i < fechas.length; i++)
            if (cobros[i].any((Cobro c) => c.miembro == p.miembro)) fechaDMA(fechas[i]),
        ].join(tr(' y ')),
        if (conGanancia)
          '${p.miembro == san.organizadora ? 0 : san.gananciaDe(san.cobroDeUnidades(p.numeros))}',
      ],
  ];
}

/// La hoja «Quién le paga a quién»: una fila por pago, sin las fechas de antes de MiSan.
List<List<String>> filasDeReparto(San san) {
  final List<DateTime> fechas = san.fechasCobro;
  final int antes = san.migracion == 'hecha' ? (san.migradoHasta ?? 0) : 0;
  return <List<String>>[
    <String>[tr('Fecha'), tr('Cobra'), tr('Le paga'), conMoneda(tr('Monto'), san.moneda)],
    for (int i = antes < 0 ? 0 : antes; i < fechas.length && i < san.cobros.length; i++)
      for (final Transferencia t in repartoDeFecha(san, i))
        <String>[fechaDMA(fechas[i]), t.para.nombre, t.de.nombre, celdaNumerica(t.monto)],
  ];
}

/// El .xlsx del san: la hoja «San» (lo mismo que el CSV, la que se vuelve a importar) y, si hay pagos, la de
/// quién le paga a quién.
Uint8List exportarXlsx(San san) {
  final List<List<String>> reparto = filasDeReparto(san);
  return escribirXlsxHojas(<String, List<List<String>>>{
    'San': filasDeSan(san), // idiomas: no
    if (reparto.length > 1) tr('Quién le paga a quién'): reparto,
  });
}

/// Las filas del modelo descargable: títulos y tres ejemplos con nombres inventados.
List<List<String>> filasDelModelo() => <List<String>>[
      <String>[tr('Nombre'), tr('Teléfono'), tr('Números'), tr('Fecha de cobro')],
      <String>['Ana Pérez', '809-555-0101', '5', fechaConAnio(DateTime(2026, 12, 17))], // idiomas: no
      <String>['Luis Gómez', '809-555-0102', '3', fechaConAnio(DateTime(2026, 12, 17))], // idiomas: no
      <String>['Marta Díaz', '809-555-0103', '2', fechaConAnio(DateTime(2026, 12, 24))], // idiomas: no
    ];

/// La plantilla de «Desde Excel» en el modo conectado: los títulos que la app lee y dos filas de
/// ejemplo con nombres y celulares inventados. La fecha de cobro es opcional: vacía, se asigna sola.
const String nombreDePlantilla = 'MiSan - plantilla.xlsx'; // idiomas: no

List<List<String>> filasDeLaPlantilla() => <List<String>>[
      <String>[tr('Nombre'), tr('Números'), tr('Teléfono'), tr('Fecha de cobro (opcional)')],
      <String>['Ana Pérez', '2', '809-555-0101', fechaConAnio(DateTime(2026, 12, 17))], // idiomas: no
      <String>['Luis Gómez', '1', '809-555-0102', ''], // idiomas: no
    ];

Uint8List plantillaXlsx() => escribirXlsx(filasDeLaPlantilla(), hoja: 'San');

/// Lo que se trae de Excel al crear un san conectado: las filas ya revisadas, el valor del número y si
/// cada persona entra con su enlace o la lleva quien organiza.
class DatosExcel {
  const DatosExcel(
      {required this.filas,
      required this.valor,
      required this.conEnlace,
      this.yoFila,
      this.misUnidades,
      this.migrar = false});

  /// 0.40.0: la lista viene de «Migrar un san»: el san ya empezó y acepta fechas pasadas.
  final bool migrar;

  /// Si quien organiza no está en la lista: los números que lleva aparte (en unidades; nulo = un número).
  final int? misUnidades;

  /// La posición (en [filas]) de la fila que es quien organiza; nulo si no está en la lista.
  final int? yoFila;

  final List<FilaImportada> filas;
  final int valor;
  final bool conEnlace;
}

/// El archivo «Modelo MiSan.xlsx».
Uint8List modeloXlsx() => escribirXlsx(filasDelModelo(), hoja: 'San');

/// Convierte un .xlsx en el texto con tabuladores que entiende [leerTabla]. En la columna cuyo
/// título es de fecha, un número entre 20000 y 80000 es una fecha de Excel y sale como `d/m/aaaa`
/// (así las fechas al revés pasan después por [repararFechas]). Lanza [FormatException] si el
/// archivo no se puede leer.
/// 0.35.4: una columna con «monto» o «total» en el título nunca es de fechas («Monto de entrega»); si encima
/// de los títulos hay un título («San Navideño 2026»), las columnas se miran en la fila de títulos; y en una
/// columna de fechas, una celda combinada en vertical («D2:D4») lleva su fecha a las celdas vacías de abajo.
String tablaDeXlsx(Uint8List bytes) {
  final ({List<List<String>> filas, List<(int, int, int, int)> uniones}) leido = leerXlsxConUniones(bytes);
  final List<List<String>> filas = leido.filas;
  final int titulos = _filaDeTitulos(filas);
  final Set<int> columnasDeFecha = <int>{};
  if (filas.isNotEmpty) {
    for (int c = 0; c < filas[titulos].length; c++) {
      final String h = _titulo(filas[titulos][c]);
      if ((h.contains('fecha') || h.contains('entrega')) && !h.contains('monto') && !h.contains('total')) {
        columnasDeFecha.add(c);
      }
    }
  }
  // Las fechas combinadas en vertical (una sola columna): la de arriba va a las vacías de abajo.
  for (final (int, int, int, int) u in leido.uniones) {
    final (int arriba, int col, int abajo, int col2) = u;
    if (col != col2 || !columnasDeFecha.contains(col) || arriba <= titulos || arriba >= filas.length) continue;
    if (col >= filas[arriba].length) continue;
    final String v = filas[arriba][col];
    if (v.trim().isEmpty) continue;
    for (int r = arriba + 1; r <= abajo && r < filas.length; r++) {
      if (col < filas[r].length && filas[r][col].trim().isEmpty) filas[r][col] = v;
    }
  }
  String limpia(String s) => s.replaceAll(RegExp(r'[\t\r\n]+'), ' ');
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < filas.length; i++) {
    final List<String> celdas = <String>[];
    for (int c = 0; c < filas[i].length; c++) {
      String v = filas[i][c];
      if (i > titulos && columnasDeFecha.contains(c) && RegExp(r'^\d{5}$').hasMatch(v.trim())) {
        final int n = int.parse(v.trim());
        if (n >= 20000 && n <= 80000) {
          final DateTime d = DateTime.utc(1899, 12, 30).add(Duration(days: n));
          v = '${d.day}/${d.month}/${d.year}';
        }
      }
      celdas.add(limpia(v));
    }
    b.write(celdas.join('\t'));
    b.write('\n');
  }
  return b.toString();
}

int _seqPersona = 0;

/// Un identificador nuevo para una persona que entra a MiSan (no se repite en esta sesión).
String nuevoIdDePersona() =>
    'p-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${(++_seqPersona).toRadixString(36)}';

/// Una persona traída de Excel, sin cuenta de cobro todavía. [id] es el suyo si ya lo tenía.
Miembro miembroImportado(String nombre, String? telefono, {String? id}) {
  final List<String> partes =
      nombre.trim().split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
  final String corto = partes.length > 1
      ? '${partes.first} ${partes[1].substring(0, 1).toUpperCase()}.'
      : (partes.isEmpty ? '' : partes.first);
  return Miembro(
    nombre.trim(),
    corto,
    inicialesDe(nombre.trim()),
    telefono: leerCelular(telefono ?? '') ?? telefono ?? '',
    cuenta: CuentaCobro(
        banco: '', tipo: '', numero: '', titular: nombre.trim(), documento: ''),
    id: id ?? nuevoIdDePersona(),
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
/// (sin sorteo); quien no trae fecha queda sin fecha. Todo se revisa en /armar.
San sanDeImportacion(List<FilaImportada> filas, int valor,
    {String? nombre, String? id}) {
  final List<Miembro> gente = <Miembro>[
    for (final FilaImportada f in filas) miembroImportado(f.nombre, f.telefonoOk),
  ];
  final bool hayMedios = filas.any((FilaImportada f) => f.medio);
  final int escala = hayMedios ? 2 : 1;
  // Con medio número todo va en mitades de número: las sumas salen exactas.
  int unidadesDe(FilaImportada f) => hayMedios ? f.unidades! : f.numeros!;
  final List<Participacion> part = <Participacion>[
    for (int i = 0; i < filas.length; i++) Participacion(gente[i], unidadesDe(filas[i])),
  ];
  final int total = part.fold(0, (int a, Participacion p) => a + p.numeros);
  // El máximo por persona es lo que lleva quien más lleva, hasta 10 números; quien pasa de ahí
  // entra con excepción.
  final int masQueNadie = part.fold(1, (int a, Participacion p) => p.numeros > a ? p.numeros : a);
  final int tope = masQueNadie > 10 * escala ? 10 * escala : masQueNadie;
  final bool hayFechas = filas.any((FilaImportada f) => f.fecha != null);
  List<DateTime>? fechasFijas;
  List<List<Cobro>>? cobrosFijos;
  int porFecha = total % escala == 0
      ? escala * tamanoDeFecha(total ~/ escala)
      : tamanoDeFecha(total);
  Calendario calendario = calendarioDeFrecuencia('mensual');
  DateTime primera = hoy;
  if (hayFechas) {
    final List<DateTime> distintas = <DateTime>{
      for (final FilaImportada f in filas)
        if (f.fecha != null) f.fecha!
    }.toList()
      ..sort();
    fechasFijas = distintas;
    cobrosFijos = <List<Cobro>>[
      for (final DateTime d in distintas)
        <Cobro>[
          for (int i = 0; i < filas.length; i++)
            if (filas[i].fecha == d) Cobro(gente[i], unidadesDe(filas[i])),
        ],
    ];
    // Lo que suma cada fecha: la suma que más se repite (con empate, la mayor).
    final Map<int, int> veces = <int, int>{};
    for (final List<Cobro> f in cobrosFijos) {
      final int s = f.fold(0, (int a, Cobro c) => a + c.numeros);
      veces[s] = (veces[s] ?? 0) + 1;
    }
    int comun = veces.keys.first;
    for (final MapEntry<int, int> e in veces.entries) {
      if (e.value > veces[comun]! || (e.value == veces[comun] && e.key > comun)) comun = e.key;
    }
    porFecha = comun;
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
    id: id ?? 'excel-${++_seqImportacion}',
    nombre: nombre ?? tr('San de Excel'),
    rol: Rol.administras,
    cuota: valor,
    frecuencia: fechasAMedida(filas) != null ? frecuenciaAMedida : calendario.frecuencia.name,
    numeros: total,
    ganancia: 0,
    entrega: valor * total ~/ escala,
    fechaCuota: fechaSinDia(primera),
    proximo: 0,
    tuNumero: 0,
    administradora: yo.corto,
    gracia: 2,
    orden: OrdenSan.acuerdo,
    ordenFecha: '',
    ordenPor: yo.corto,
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
    escala: escala,
    pedidos: <int, int>{
      for (int i = 0; i < filas.length; i++)
        if (filas[i].pedido != null) i: filas[i].pedido!,
    },
  );
}
