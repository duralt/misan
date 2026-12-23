/// Los celulares de cualquier país.
///
/// Un celular se guarda SIEMPRE en formato internacional: «+» y solo dígitos, con el código del
/// país delante (`+18095550142`, `+34612345678`). Esta es la única pieza que sabe de países:
/// valida ([celularValido]), lee lo escrito o pegado ([leerCelular]), lo muestra
/// ([celularBonito], [celularEnmascarado]) y arma el enlace de WhatsApp ([urlWhatsApp]).
///
/// La lista de países está escrita aquí mismo (sin paquetes): `ISO|nombre|código|mínimo|máximo|áreas`.
/// El largo es el del número nacional (sin el código ni el 0 de marcar dentro del país). Los países
/// del plan de numeración de Norteamérica comparten el +1 y se distinguen por el prefijo de área.
library;

import 'idioma.dart';

class Pais {
  const Pais(this.iso, this._nombre, this.codigo, this.minimo, this.maximo, this.areas);

  /// «DO».
  final String iso;

  /// «República Dominicana».
  final String _nombre;
  String get nombre => tr(_nombre);

  /// El código de llamada, sin «+»: «1», «34».
  final String codigo;

  /// Largo mínimo y máximo del número nacional.
  final int minimo;
  final int maximo;

  /// Si no está vacía, el número nacional tiene que empezar por una de estas (809, 829, 849…).
  final List<String> areas;

  /// «+1».
  String get mas => '+$codigo';

  /// La bandera como emoji: dos letras regionales a partir del código ISO. [paisNorteamerica]
  /// no es un país: lleva el globo de las Américas.
  String get bandera => iso.length != 2
      ? '\u{1F30E}'
      : String.fromCharCodes(iso.codeUnits.map((int c) => 0x1F1E6 + c - 0x41));

  /// Un número de ejemplo de este país (solo dígitos, nacional).
  String get ejemplo => _ejemplos[iso] ?? _ejemploGenerico;

  String get _ejemploGenerico {
    final String base = areas.isEmpty ? '612345678901' : '${areas.first}5550123456789';
    return base.substring(0, minimo);
  }

  @override
  bool operator ==(Object other) => other is Pais && other.iso == iso;

  @override
  int get hashCode => iso.hashCode;
}

const Map<String, String> _ejemplos = <String, String>{
  'DO': '8095550142',
  'US': '2015550123',
  'PR': '7875550123',
  'CA': '4165550123',
  'ES': '612345678',
  'MX': '5512345678',
  'CO': '3123456789',
  'VE': '4123456789',
  'RU': '9123456789',
  'KZ': '7012345678',
};

const String _datos = """
DO|República Dominicana|1|10|10|809 829 849
US|Estados Unidos|1|10|10|201 202 203 205 206 207 208 209 210 212 213 214 215 216 217 218 219 220 223 224 225 227 228 229 231 234 235 239 240 248 251 252 253 254 256 260 262 267 269 270 272 274 276 279 281 283 301 302 303 304 305 307 308 309 310 312 313 314 315 316 317 318 319 320 321 323 324 325 326 327 329 330 331 332 334 336 337 339 341 346 347 350 351 352 353 360 361 363 364 369 380 385 386 401 402 404 405 406 407 408 409 410 412 413 414 415 417 419 423 424 425 430 432 434 435 440 442 443 445 447 448 458 463 464 469 470 472 475 478 479 480 484 501 502 503 504 505 507 508 509 510 512 513 515 516 517 518 520 530 531 534 539 540 541 551 557 559 561 562 563 564 567 570 571 572 573 574 575 580 582 585 586 601 602 603 605 606 607 608 609 610 612 614 615 616 617 618 619 620 623 626 628 629 630 631 636 640 641 645 646 650 651 656 657 659 660 661 662 667 669 678 680 681 682 686 689 701 702 703 704 706 707 708 712 713 714 715 716 717 718 719 720 724 725 726 727 728 730 731 732 734 737 738 740 743 747 748 754 757 760 762 763 765 769 770 771 772 773 774 775 779 781 785 786 801 802 803 804 805 806 808 810 812 813 814 815 816 817 818 820 821 826 828 830 831 832 835 838 839 840 843 845 847 848 850 854 856 857 858 859 860 862 863 864 865 870 872 878 901 903 904 906 907 908 909 910 912 913 914 915 916 917 918 919 920 925 928 929 930 931 934 936 937 938 940 941 943 945 947 948 949 951 952 954 956 959 970 971 972 973 975 978 979 980 983 984 985 986 989
PR|Puerto Rico|1|10|10|787 939
ES|España|34|9|9|
AF|Afganistán|93|9|9|
AL|Albania|355|8|9|
DE|Alemania|49|6|13|
AD|Andorra|376|6|9|
AO|Angola|244|9|9|
AI|Anguila|1|10|10|264
AG|Antigua y Barbuda|1|10|10|268
SA|Arabia Saudita|966|8|9|
DZ|Argelia|213|8|9|
AR|Argentina|54|10|11|
AM|Armenia|374|8|8|
AW|Aruba|297|7|7|
AU|Australia|61|9|9|
AT|Austria|43|7|13|
AZ|Azerbaiyán|994|8|9|
BS|Bahamas|1|10|10|242
BH|Baréin|973|8|8|
BD|Bangladés|880|8|10|
BB|Barbados|1|10|10|246
BE|Bélgica|32|8|9|
BZ|Belice|501|7|7|
BJ|Benín|229|8|10|
BM|Bermudas|1|10|10|441
BY|Bielorrusia|375|9|9|
BO|Bolivia|591|8|8|
BA|Bosnia y Herzegovina|387|8|8|
BW|Botsuana|267|7|8|
BR|Brasil|55|10|11|
BN|Brunéi|673|7|7|
BG|Bulgaria|359|8|9|
BF|Burkina Faso|226|8|8|
BI|Burundi|257|8|8|
BT|Bután|975|7|8|
CV|Cabo Verde|238|7|7|
KH|Camboya|855|8|9|
CM|Camerún|237|8|9|
CA|Canadá|1|10|10|204 226 236 249 250 257 263 289 306 343 354 365 367 368 382 403 416 418 428 431 437 438 450 468 474 506 514 519 548 579 581 584 587 604 613 639 647 672 683 705 709 742 753 778 780 782 807 819 825 867 873 879 902 905 942
QA|Catar|974|8|8|
TD|Chad|235|8|8|
CZ|Chequia|420|9|9|
CL|Chile|56|9|9|
CN|China|86|10|11|
CY|Chipre|357|8|8|
CO|Colombia|57|10|10|
KM|Comoras|269|7|7|
CG|Congo|242|9|9|
CD|Congo (Rep. Dem.)|243|9|9|
KP|Corea del Norte|850|8|10|
KR|Corea del Sur|82|9|10|
CI|Costa de Marfil|225|8|10|
CR|Costa Rica|506|8|8|
HR|Croacia|385|8|9|
CU|Cuba|53|8|8|
CW|Curazao|599|7|8|
DK|Dinamarca|45|8|8|
DM|Dominica|1|10|10|767
EC|Ecuador|593|8|9|
EG|Egipto|20|9|10|
SV|El Salvador|503|8|8|
AE|Emiratos Árabes Unidos|971|8|9|
ER|Eritrea|291|7|7|
SK|Eslovaquia|421|9|9|
SI|Eslovenia|386|8|8|
EE|Estonia|372|7|8|
SZ|Esuatini|268|8|8|
ET|Etiopía|251|9|9|
PH|Filipinas|63|10|10|
FI|Finlandia|358|6|11|
FJ|Fiyi|679|7|7|
FR|Francia|33|9|9|
GA|Gabón|241|7|8|
GM|Gambia|220|7|7|
GE|Georgia|995|9|9|
GH|Ghana|233|9|9|
GI|Gibraltar|350|8|8|
GD|Granada|1|10|10|473
GR|Grecia|30|10|10|
GL|Groenlandia|299|6|6|
GP|Guadalupe|590|9|9|
GU|Guam|1|10|10|671
GT|Guatemala|502|8|8|
GF|Guayana Francesa|594|9|9|
GN|Guinea|224|8|9|
GQ|Guinea Ecuatorial|240|9|9|
GW|Guinea-Bisáu|245|7|9|
GY|Guyana|592|7|7|
HT|Haití|509|8|8|
HN|Honduras|504|8|8|
HK|Hong Kong|852|8|8|
HU|Hungría|36|8|9|
IN|India|91|10|10|
ID|Indonesia|62|9|12|
IQ|Irak|964|10|10|
IR|Irán|98|10|10|
IE|Irlanda|353|7|11|
IS|Islandia|354|7|7|
KY|Islas Caimán|1|10|10|345
CK|Islas Cook|682|5|5|
FO|Islas Feroe|298|6|6|
FK|Islas Malvinas|500|5|5|
MP|Islas Marianas del Norte|1|10|10|670
MH|Islas Marshall|692|7|7|
SB|Islas Salomón|677|5|7|
TC|Islas Turcas y Caicos|1|10|10|649
VG|Islas Vírgenes Británicas|1|10|10|284
VI|Islas Vírgenes de EE. UU.|1|10|10|340
IL|Israel|972|8|9|
IT|Italia|39|8|11|
JM|Jamaica|1|10|10|876 658
JP|Japón|81|9|10|
JO|Jordania|962|8|9|
RU|Rusia|7|10|10|
KZ|Kazajistán|7|10|10|6 7
KE|Kenia|254|9|9|
KG|Kirguistán|996|9|9|
KI|Kiribati|686|5|8|
XK|Kosovo|383|8|9|
KW|Kuwait|965|8|8|
LA|Laos|856|8|10|
LS|Lesoto|266|8|8|
LV|Letonia|371|8|8|
LB|Líbano|961|7|8|
LR|Liberia|231|7|9|
LY|Libia|218|9|10|
LI|Liechtenstein|423|7|9|
LT|Lituania|370|8|8|
LU|Luxemburgo|352|8|9|
MO|Macao|853|8|8|
MK|Macedonia del Norte|389|8|8|
MG|Madagascar|261|9|10|
MY|Malasia|60|9|10|
MW|Malaui|265|7|9|
MV|Maldivas|960|7|7|
ML|Malí|223|8|8|
MT|Malta|356|8|8|
MA|Marruecos|212|9|9|
EH|Sahara Occidental|212|9|9|5288 5289
BQ|Bonaire|599|7|7|7
MQ|Martinica|596|9|9|
MU|Mauricio|230|7|8|
MR|Mauritania|222|8|8|
RE|Reunión|262|9|9|
YT|Mayotte|262|9|9|269 639
MX|México|52|10|10|
FM|Micronesia|691|7|7|
MD|Moldavia|373|8|8|
MC|Mónaco|377|8|9|
MN|Mongolia|976|8|8|
ME|Montenegro|382|8|9|
MS|Montserrat|1|10|10|664
MZ|Mozambique|258|8|9|
MM|Myanmar|95|8|10|
NA|Namibia|264|8|10|
NR|Nauru|674|7|7|
NP|Nepal|977|8|10|
NI|Nicaragua|505|8|8|
NE|Níger|227|8|8|
NG|Nigeria|234|8|10|
NU|Niue|683|4|4|
NF|Isla Norfolk|672|6|6|
NO|Noruega|47|8|8|
NC|Nueva Caledonia|687|6|6|
NZ|Nueva Zelanda|64|8|10|
OM|Omán|968|8|8|
NL|Países Bajos|31|9|9|
PK|Pakistán|92|10|10|
PW|Palaos|680|7|7|
PS|Palestina|970|9|9|
PA|Panamá|507|7|8|
PG|Papúa Nueva Guinea|675|7|8|
PY|Paraguay|595|9|9|
PE|Perú|51|8|9|
PF|Polinesia Francesa|689|8|8|
PL|Polonia|48|9|9|
PT|Portugal|351|9|9|
GB|Reino Unido|44|10|10|
CF|República Centroafricana|236|8|8|
RW|Ruanda|250|9|9|
RO|Rumania|40|9|9|
WS|Samoa|685|5|7|
AS|Samoa Americana|1|10|10|684
KN|San Cristóbal y Nieves|1|10|10|869
SM|San Marino|378|6|10|
PM|San Pedro y Miquelón|508|6|6|
VC|San Vicente y las Granadinas|1|10|10|784
SH|Santa Elena|290|4|4|
LC|Santa Lucía|1|10|10|758
ST|Santo Tomé y Príncipe|239|7|7|
SN|Senegal|221|9|9|
RS|Serbia|381|8|9|
SC|Seychelles|248|7|7|
SL|Sierra Leona|232|8|8|
SG|Singapur|65|8|8|
SX|Sint Maarten|1|10|10|721
SY|Siria|963|8|9|
SO|Somalia|252|7|9|
LK|Sri Lanka|94|9|9|
ZA|Sudáfrica|27|9|9|
SD|Sudán|249|9|9|
SS|Sudán del Sur|211|9|9|
SE|Suecia|46|7|9|
CH|Suiza|41|9|9|
SR|Surinam|597|6|7|
TH|Tailandia|66|8|9|
TW|Taiwán|886|8|9|
TZ|Tanzania|255|9|9|
TJ|Tayikistán|992|9|9|
TL|Timor Oriental|670|7|8|
TG|Togo|228|8|8|
TK|Tokelau|690|4|5|
TO|Tonga|676|5|7|
TT|Trinidad y Tobago|1|10|10|868
TN|Túnez|216|8|8|
TM|Turkmenistán|993|8|8|
TR|Turquía|90|10|10|
TV|Tuvalu|688|5|6|
UA|Ucrania|380|9|9|
UG|Uganda|256|9|9|
UY|Uruguay|598|8|8|
UZ|Uzbekistán|998|9|9|
VU|Vanuatu|678|5|7|
VE|Venezuela|58|10|10|
VN|Vietnam|84|9|10|
WF|Wallis y Futuna|681|6|6|
YE|Yemen|967|7|9|
DJ|Yibuti|253|8|8|
ZM|Zambia|260|9|9|
ZW|Zimbabue|263|9|9|
"""; // idiomas: columna 2

/// Todos los países, en el orden de la lista de arriba (los cuatro más usados primero).
final List<Pais> paises = _leerPaises();

List<Pais> _leerPaises() {
  final List<Pais> r = <Pais>[];
  for (final String linea in _datos.split('\n')) {
    if (linea.trim().isEmpty) continue;
    final List<String> p = linea.split('|');
    r.add(Pais(
      p[0],
      p[1],
      p[2],
      int.parse(p[3]),
      int.parse(p[4]),
      p[5].trim().isEmpty ? const <String>[] : p[5].trim().split(' '),
    ));
  }
  return r;
}

final Map<String, Pais> _porIso = <String, Pais>{for (final Pais p in paises) p.iso: p};

/// El país por su código ISO («DO»), o nulo.
Pais? paisPorIso(String iso) => _porIso[iso.toUpperCase()];

/// República Dominicana: el país de siempre.
final Pais paisPorDefecto = _porIso['DO']!;

/// Los países que van primero en el selector.
List<Pais> get paisesPrimeros =>
    <Pais>[for (final String i in <String>['DO', 'US', 'PR', 'ES']) _porIso[i]!];

String _sinTildes(String t) {
  const String con = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const String sin = 'aaaaaeeeeiiiiooooouuuunc';
  final StringBuffer b = StringBuffer();
  for (final int c in t.toLowerCase().runes) {
    final String ch = String.fromCharCode(c);
    final int i = con.indexOf(ch);
    b.write(i >= 0 ? sin[i] : ch);
  }
  return b.toString();
}

/// Los países para el selector: primero los cuatro de siempre y después todos por orden
/// alfabético; con [busca], solo los que coinciden por nombre, por código («34» o «+34») o por ISO.
List<Pais> paisesParaElegir([String busca = '']) {
  final String q = _sinTildes(busca.trim());
  final String qc = q.startsWith('+') ? q.substring(1) : q;
  final List<Pais> primeros = paisesPrimeros;
  final List<Pais> resto = <Pais>[
    for (final Pais p in paises)
      if (!primeros.contains(p)) p,
  ]..sort((Pais a, Pais b) => _sinTildes(a.nombre).compareTo(_sinTildes(b.nombre)));
  final List<Pais> todos = <Pais>[...primeros, ...resto];
  if (q.isEmpty) return todos;
  final bool numerica = RegExp(r'^[0-9]+$').hasMatch(qc);
  return <Pais>[
    for (final Pais p in todos)
      if (_sinTildes(p.nombre).contains(q) ||
          (numerica && p.codigo.startsWith(qc)) ||
          p.iso.toLowerCase() == q)
        p,
  ];
}

String _soloDigitos(String t) => t.replaceAll(RegExp(r'[^0-9]'), '');

/// ¿Es [digitos] (solo dígitos, nacional) un celular posible de [pais]? Largo dentro del rango
/// del país y, si el país tiene prefijos de área (República Dominicana: 809, 829 o 849), uno de ellos.
bool celularValido(Pais pais, String digitos) {
  if (!RegExp(r'^[0-9]+$').hasMatch(digitos)) return false;
  if (digitos.length < pais.minimo || digitos.length > pais.maximo) return false;
  if (pais.areas.isEmpty) return true;
  return pais.areas.any(digitos.startsWith);
}

/// «+» y dígitos del código del país y el número nacional.
String aE164(Pais pais, String digitos) => '+${pais.codigo}$digitos';

Pais _elegirPorArea(List<Pais> candidatos, String nacional) {
  if (candidatos.length == 1) return candidatos.first;
  Pais? mejor;
  int largo = 0;
  for (final Pais p in candidatos) {
    for (final String a in p.areas) {
      if (nacional.startsWith(a) && a.length > largo) {
        mejor = p;
        largo = a.length;
      }
    }
  }
  if (mejor != null) return mejor;
  for (final Pais p in candidatos) {
    if (p.areas.isEmpty) return p;
  }
  // Dentro del +1 el código de área decide: un área válida que no es de otro país es Estados Unidos.
  if (candidatos.first.codigo == '1') return paisDelMasUno(nacional) ?? paisNorteamerica;
  return candidatos.first;
}

/// Los códigos de área del +1 que NO son de Estados Unidos, cada uno con su país: República
/// Dominicana, Puerto Rico, Canadá, el Caribe y el Pacífico. Sale de la lista de países de arriba,
/// que se comprobó contra «List of North American Numbering Plan area codes» (Wikipedia, NANPA).
final Map<String, Pais> areasDelMasUno = <String, Pais>{
  for (final Pais p in paises)
    if (p.codigo == '1' && p.iso != 'US')
      for (final String a in p.areas) a: p,
};

/// El país de un número del +1 por su código de área (las 3 primeras cifras de [digitos]): el de la
/// tabla [areasDelMasUno]; si el área es válida (primera cifra de 2 a 9, no termina en 11) y no
/// está en la tabla, Estados Unidos. Con menos de 3 cifras, o un área imposible, nulo.
Pais? paisDelMasUno(String digitos) {
  final String d = _soloDigitos(digitos);
  if (d.length < 3) return null;
  final String area = d.substring(0, 3);
  final Pais? otro = areasDelMasUno[area];
  if (otro != null) return otro;
  if (!RegExp(r'^[2-9]').hasMatch(area) || area.endsWith('11')) return null;
  return paisPorIso('US');
}

/// Lo que se muestra para un «+1» cuya área no está en la lista: «+1» y «Norteamérica». No sale
/// en el selector de países.
const Pais paisNorteamerica = Pais('+1', 'Norteamérica', '1', 10, 10, <String>[]); // idiomas: clave

/// El país de un celular internacional («+34612345678»), aunque el número esté incompleto; nulo si
/// el código no es de ningún país.
Pais? paisDeE164(String texto) {
  final String t = texto.trim();
  final String d = t.startsWith('00') ? _soloDigitos(t).substring(2) : _soloDigitos(t);
  for (int n = 1; n <= 3 && n <= d.length; n++) {
    final String codigo = d.substring(0, n);
    final List<Pais> c = <Pais>[for (final Pais p in paises) if (p.codigo == codigo) p];
    if (c.isNotEmpty) return _elegirPorArea(c, d.substring(n));
  }
  return null;
}

/// Lee un celular escrito o pegado y lo devuelve en formato internacional, o nulo si no se
/// entiende. Si empieza por «+» o «00», el país se reconoce solo; si no, se toma [porDefecto].
/// Sin [porDefecto] solo se entienden los dominicanos de 10 dígitos (809, 829, 849) que se
/// guardaban antes, con o sin guiones y con o sin el 1 delante.
String? leerCelular(String texto, {Pais? porDefecto}) {
  final String t = texto.trim();
  if (t.isEmpty) return null;
  final String d = _soloDigitos(t);
  if (d.isEmpty) return null;
  if (t.startsWith('+') || t.startsWith('00')) {
    final String completo = t.startsWith('+') ? d : d.substring(2);
    final Pais? p = paisDeE164(completo);
    if (p == null) return null;
    final String nacional = completo.substring(p.codigo.length);
    return celularValido(p, nacional) ? '+$completo' : null;
  }
  final Pais pais = porDefecto ?? paisPorDefecto;
  String n = d;
  if (pais.codigo == '1' && n.length == 11 && n.startsWith('1')) n = n.substring(1);
  return celularValido(pais, n) ? aE164(pais, n) : null;
}

/// Lo que está mal en un celular escrito o pegado en una lista (Excel, foto), o nulo si está
/// vacío o bien. Sin país: «Falta el país de este celular.»; con «+», el error del país.
String? problemaDeCelular(String texto) {
  final String t = texto.trim();
  if (t.isEmpty || leerCelular(t) != null) return null;
  if (t.startsWith('+') || t.startsWith('00')) {
    final Pais? p = paisDeE164(t);
    if (p != null) return errorDeCelular(p);
  }
  return textoFaltaElPais;
}

String get textoFaltaElPais => tr('Falta el país de este celular.');

/// El texto del error, uno solo para todos los países.
String errorDeCelular(Pais pais) => tr('Ese número no parece de {nombre}. Revísalo.', {'nombre': pais.nombre});

/// Cómo se agrupan los dígitos nacionales de cada país (lo que sobra va en un último grupo).
const Map<String, List<int>> _grupos = <String, List<int>>{
  'ES': <int>[3, 2, 2, 2],
  'MX': <int>[2, 4, 4],
  'CO': <int>[3, 3, 4],
  'VE': <int>[3, 3, 4],
  'HT': <int>[4, 4],
  'PA': <int>[4, 4],
  'AR': <int>[2, 4, 4],
  'CL': <int>[1, 4, 4],
  'PE': <int>[3, 3, 3],
  'EC': <int>[2, 3, 4],
  'IT': <int>[3, 3, 4],
  'FR': <int>[1, 2, 2, 2, 2],
  'GB': <int>[4, 6],
  'DE': <int>[4, 7],
};

/// Los grupos de dígitos del número nacional [d] de [pais].
List<String> gruposDe(Pais pais, String d) {
  final List<int> tam = pais.codigo == '1' ? const <int>[3, 3, 4] : (_grupos[pais.iso] ?? const <int>[3, 3, 3, 3, 3]);
  final List<String> r = <String>[];
  int i = 0;
  for (final int n in tam) {
    if (i >= d.length) break;
    final int fin = i + n < d.length ? i + n : d.length;
    r.add(d.substring(i, fin));
    i = fin;
  }
  if (i < d.length) r.add(d.substring(i));
  return r;
}

/// El número nacional mientras se escribe: 809-555-0142 en Norteamérica, el del país en los demás.
String nacionalBonito(Pais pais, String d) {
  final List<String> g = gruposDe(pais, d);
  return g.join(pais.codigo == '1' ? '-' : ' ');
}

/// «+1 (809) 555-0142», «+34 612 34 56 78». Si no se entiende, lo mismo que llegó.
String celularBonito(String celular) {
  final String? e = leerCelular(celular);
  if (e == null) {
    if (celular.trim().startsWith('+')) {
      final Pais? p = paisDeE164(celular);
      if (p == null) return celular;
      final String n = _soloDigitos(celular).substring(p.codigo.length);
      return '${p.mas} ${gruposDe(p, n).join(' ')}';
    }
    return celular;
  }
  final Pais p = paisDeE164(e)!;
  final String n = e.substring(1 + p.codigo.length);
  if (p.codigo == '1') {
    return '+1 (${n.substring(0, 3)}) ${n.substring(3, 6)}-${n.substring(6)}';
  }
  return '${p.mas} ${gruposDe(p, n).join(' ')}';
}

/// Lo mismo, con el número nacional tapado y el país a la vista: «+34 ••• •• 56 78»,
/// «+1 (809) •••-0142».
String celularEnmascarado(String celular) {
  final String? e = leerCelular(celular);
  if (e == null) return celular;
  final Pais p = paisDeE164(e)!;
  final String n = e.substring(1 + p.codigo.length);
  String tapa(String g) => '•' * g.length;
  if (p.codigo == '1') {
    return '+1 (${n.substring(0, 3)}) ${tapa(n.substring(3, 6))}-${n.substring(6)}';
  }
  final List<String> g = gruposDe(p, n);
  final int visibles = g.length > 2 ? 2 : 1;
  final List<String> partes = <String>[
    for (int i = 0; i < g.length; i++) i < g.length - visibles ? tapa(g[i]) : g[i],
  ];
  return '${p.mas} ${partes.join(' ')}';
}

/// El enlace de WhatsApp: el número internacional completo, sin «+».
String urlWhatsApp(String celular, {String? texto}) {
  final String? e = leerCelular(celular);
  final String num = e == null ? _soloDigitos(celular) : e.substring(1);
  final String base = num.isEmpty ? 'https://wa.me/' : 'https://wa.me/$num';
  return texto == null ? base : '$base?text=${Uri.encodeComponent(texto)}';
}
