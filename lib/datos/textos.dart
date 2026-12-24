import '../datos.dart';
import '../idioma.dart';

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
