/// Los tres idiomas de la app (0.45.0). El español es la clave: el texto queda escrito en español en el código,
/// envuelto en [tr]; en inglés y francés se busca en `assets/idiomas/en.json` o `fr.json` y, si falta, sale el español.
library;

import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, ByteData, rootBundle;

import 'almacen/almacen.dart';
import 'version/pagina.dart';

/// Un idioma de la app. [nombre] va escrito en su propio idioma y no se traduce.
enum Idioma {
  es('es', 'Español'),
  en('en', 'English'),
  fr('fr', 'Français');

  const Idioma(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  /// Desconocido o nulo: español.
  static Idioma deCodigo(String? codigo) {
    for (final Idioma i in Idioma.values) {
      if (i.codigo == codigo) return i;
    }
    return Idioma.es;
  }
}

const String _claveIdioma = 'misan.idioma';
const String _claveElegido = 'misan.idioma.aqui';

final ValueNotifier<Idioma> _enUso = ValueNotifier<Idioma>(Idioma.es);

/// El idioma con que se está dibujando la app.
ValueListenable<Idioma> get idiomaEnUso => _enUso;

/// Los catálogos ya leídos.
final Map<Idioma, Map<String, String>> _cargados = <Idioma, Map<String, String>>{};

/// El catálogo del idioma en uso (vacío en español).
Map<String, String> _catalogo = const <String, String>{};

bool _elegidoAqui = false;

/// La persona eligió idioma en este aparato.
bool get idiomaElegidoAqui => _elegidoAqui;

AlmacenLocal? _almacen;

AlmacenLocal get _guardado => _almacen ?? almacenDelNavegador();

/// Dónde se guarda la elección; sin llamarlo, en el mismo almacén del aparato que usa «Apariencia».
void usarAlmacenDeIdioma(AlmacenLocal? almacen) => _almacen = almacen;

/// La elección que está guardada, aunque su catálogo no haya cargado todavía.
Idioma _recordado = Idioma.es;
Idioma get idiomaGuardado => _recordado;

/// De dónde se leen los catálogos en las pruebas (para simular uno que no carga); nulo, los de la app.
@visibleForTesting
AssetBundle? paqueteDeIdiomasParaPruebas;

/// La traducción de [es]; nulo si no está o está vacía.
String? _traducido(String es) {
  final String? t = _catalogo[es];
  return t == null || t.isEmpty ? null : t;
}

final RegExp _hueco = RegExp(r'\{([^{}]+)\}');

/// El texto [es] en el idioma en uso, con cada `{clave}` de [valores] puesta en su sitio.
String tr(String es, [Map<String, Object?>? valores]) {
  final String texto = _traducido(es) ?? es;
  if (valores == null) return texto;
  // De una sola pasada: un valor que traiga llaves no se vuelve a reemplazar.
  return texto.replaceAllMapped(
      _hueco, (Match m) => valores.containsKey(m[1]) ? '${valores[m[1]]}' : m[0]!);
}

/// [tr] para un texto que en español se escribe igual con dos sentidos («mar»: marzo o martes). En los catálogos va
/// como `contexto|texto`; si no está, vale la traducción sin contexto. En español devuelve [es].
String trx(String contexto, String es) => _traducido('$contexto|$es') ?? tr(es);

/// Plural: [uno] si [n] es 1 y [otros] si no; `{n}` se reemplaza por el número (o por lo que traiga [valores]).
String tn(num n, String uno, String otros, [Map<String, Object?>? valores]) =>
    tr(n == 1 ? uno : otros, <String, Object?>{'n': n, ...?valores});

/// Una clave del catálogo con `{0}`, `{1}`…, lista para reconocer un mensaje del servidor.
class _Plantilla {
  _Plantilla(this.clave, this.patron, this.indices, this.vacios, this.fijo);

  final String clave;
  final RegExp patron;

  /// El número de cada hueco con valor, en el orden en que salen en la clave.
  final List<String> indices;

  /// Los huecos pegados al anterior: van vacíos.
  final List<String> vacios;

  /// Cuántas letras de la clave son texto fijo.
  final int fijo;
}

final RegExp _huecoNumerado = RegExp(r'\{(\d+)\}');

List<_Plantilla>? _plantillas;
Map<String, String>? _plantillasDe;

List<_Plantilla> _plantillasDelCatalogo() {
  final List<_Plantilla>? ya = _plantillas;
  if (ya != null && identical(_plantillasDe, _catalogo)) return ya;
  final List<_Plantilla> todas = <_Plantilla>[];
  for (final String clave in _catalogo.keys) {
    final List<RegExpMatch> huecos = _huecoNumerado.allMatches(clave).toList();
    if (huecos.isEmpty) continue;
    final StringBuffer patron = StringBuffer('^');
    int desde = 0;
    int fijo = 0;
    final List<String> indices = <String>[];
    final List<String> vacios = <String>[];
    for (final RegExpMatch h in huecos) {
      // Dos huecos pegados (`{2}{3}`) no tienen dónde partirse: el primero se lleva todo y el otro queda vacío.
      if (h.start == desde && desde > 0) {
        vacios.add(h[1]!);
      } else {
        patron
          ..write(RegExp.escape(clave.substring(desde, h.start)))
          ..write('(.+?)');
        indices.add(h[1]!);
      }
      fijo += h.start - desde;
      desde = h.end;
    }
    patron
      ..write(RegExp.escape(clave.substring(desde)))
      ..write(r'$');
    fijo += clave.length - desde;
    // Sin nada fijo encajaría con cualquier mensaje.
    if (fijo == 0) continue;
    todas.add(_Plantilla(clave, RegExp(patron.toString(), dotAll: true), indices, vacios, fijo));
  }
  todas.sort((_Plantilla a, _Plantilla b) => b.fijo.compareTo(a.fijo));
  _plantillasDe = _catalogo;
  return _plantillas = todas;
}

/// Los [p.indices] de [m], cada uno pasado por [traducir].
Map<String, String> _capturados(_Plantilla p, RegExpMatch m, String Function(String) traducir) => <String, String>{
      for (final String v in p.vacios) v: '',
      for (int i = 0; i < p.indices.length; i++) p.indices[i]: traducir(m.group(i + 1)!),
    };

String? _armar(_Plantilla p, Map<String, String> valores) =>
    _traducido(p.clave)?.replaceAllMapped(_huecoNumerado, (Match h) => valores[h[1]] ?? h[0]!);

/// Traduce un mensaje que llega del servidor ya armado en español: por texto exacto o por plantilla
/// (`Solo quedan {0} números`). Las fechas y las frases que la base mete dentro también salen en el idioma en uso.
/// Si no se reconoce, o en español, sale tal cual.
String trServidor(String crudo) {
  // 0.45.1: los avisos viejos guardados traen el código `a_medida`; se lee con su nombre, también en español.
  final String mensaje = crudo.replaceFirst('ahora se paga a_medida', 'ahora se paga en fechas a la medida'); // idiomas: no
  if (_enUso.value == Idioma.es) return mensaje;
  final String? exacto = _traducido(mensaje);
  if (exacto != null) return exacto;
  final RegExpMatch? rifa = _rifaYCola.firstMatch(mensaje);
  if (rifa != null) return '${trServidor(rifa.group(1)!)}${trServidor(rifa.group(2)!)}';
  for (final _Plantilla p in _plantillasDelCatalogo()) {
    final RegExpMatch? m = p.patron.firstMatch(mensaje);
    if (m == null) continue;
    return _armar(p, _capturados(p, m, _valorDeServidor)) ?? mensaje;
  }
  return mensaje;
}

/// El aviso de la rifa son dos plantillas seguidas: «Ya se hizo la rifa de … · » y lo que viene después.
final RegExp _rifaYCola = RegExp(r'^(Ya se hizo la rifa de .+?: te toca .+?\. · )(.+)$', dotAll: true); // idiomas: no

/// Un trozo suelto que arma la base y la app mete en una frase suya (dónde se usó un comprobante repetido).
String trTrozoDeServidor(String trozo) => _enUso.value == Idioma.es ? trozo : _valorDeServidor(trozo);

/// Lo que une varias frases dentro de un mismo valor.
final RegExp _union = RegExp(r' · |; ');

/// Un valor capturado: texto del catálogo, fecha, frase conocida o varias de esas unidas. Lo demás (nombres, dinero)
/// queda como está.
String _valorDeServidor(String valor) =>
    _traducido(valor) ?? valor.splitMapJoin(_union, onNonMatch: _parteDeServidor);

/// Las frases que la base arma aparte y mete dentro de otro mensaje. Solo estas: así un nombre no se toma por frase.
const Set<String> _frasesDentro = <String>{
  '{0} del {1} en {2}',
  'ahora es en {0}',
  'la cuota pasó de {0} a {1}',
  'ahora se paga {0}',
  'el primer pago es el {0}',
  'ahora son {0} {1}',
  'ahora dura {0} {1}',
  'la comisión pasó a {0} %',
};

/// Lo que puede ir delante de «del 6 dic en …».
const Set<String> _conceptos = <String>{'cuota', 'comisión', 'ganancia', 'devolución'}; // idiomas: no

/// «comisión del 6 dic», sin el san.
final RegExp _conceptoYFecha = RegExp('^(${_conceptos.join('|')}) del (.+)\$');

/// «Ana P. (15 de enero)».
final RegExp _nombreYFecha = RegExp(r'^(.+) \(([^()]+)\)$');

/// «el 5 de enero, el 6 de enero y el 7 de enero»; nulo si algo no es «el» y una fecha.
String? _variasFechas(String texto) {
  if (!texto.startsWith('el ')) return null;
  final List<String> fechas = <String>[];
  for (final String parte in texto.split(RegExp(', | y '))) {
    final String? fecha = parte.startsWith('el ') ? _fechaDeServidor(parte.substring(3)) : null;
    if (fecha == null) return null;
    // En inglés, «you got January 5», sin el «on» de las otras frases.
    fechas.add(trx('rifa', 'el {fecha}').replaceAll('{fecha}', fecha));
  }
  if (fechas.length == 1) return fechas.first;
  return tr('{textos} y {textos2}',
      <String, Object?>{'textos': fechas.sublist(0, fechas.length - 1).join(', '), 'textos2': fechas.last});
}

/// «cuota del 6 dic» o «Ana P. (15 de enero)»; nulo si no es ninguna.
String? _conFechaDentro(String parte) {
  final RegExpMatch? c = _conceptoYFecha.firstMatch(parte);
  if (c != null) {
    final String? fecha = _fechaDeServidor(c.group(2)!);
    if (fecha != null) return tr('{concepto} del {fecha}', <String, Object?>{'concepto': tr(c.group(1)!), 'fecha': fecha});
  }
  final RegExpMatch? n = _nombreYFecha.firstMatch(parte);
  if (n != null) {
    final String? fecha = _fechaDeServidor(n.group(2)!);
    if (fecha != null) return '${n.group(1)} ($fecha)';
  }
  return null;
}

/// Un dato dentro de una de esas frases.
String _datoDeFrase(String v) => _traducido(v) ?? _fechaDeServidor(v) ?? v;

String _parteDeServidor(String parte) {
  final String? directa =
      _traducido(parte) ?? _fechaDeServidor(parte) ?? _variasFechas(parte) ?? _conFechaDentro(parte);
  if (directa != null) return directa;
  for (final _Plantilla p in _plantillasDelCatalogo()) {
    if (!_frasesDentro.contains(p.clave)) continue;
    final RegExpMatch? m = p.patron.firstMatch(parte);
    if (m == null || (p.clave == '{0} del {1} en {2}' && !_conceptos.contains(m.group(1)))) continue;
    return _armar(p, _capturados(p, m, _datoDeFrase)) ?? parte;
  }
  return parte;
}

const List<String> _diasDeSemana = <String>[
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo', // idiomas: no
];
const List<String> _diasCortos = <String>['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom']; // idiomas: no
const List<String> _meses = <String>[
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre', // idiomas: no
];
const List<String> _mesesAbreviados = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic', // idiomas: no
];

/// «6 dic», «15 de diciembre», «lunes 5 dic», con o sin año: el texto entero tiene que ser una fecha.
final RegExp _fecha = RegExp('^(?:(${<String>[..._diasDeSemana, ..._diasCortos].join('|')}) )?'
    '(\\d{1,2}) (?:de (${_meses.join('|')})(?: de (\\d{4}))?|(${_mesesAbreviados.join('|')})(?: (\\d{4}))?)\$',
    caseSensitive: false);

/// La fecha escrita en español [texto], en el idioma en uso; nulo si no es una fecha.
String? _fechaDeServidor(String texto) {
  final RegExpMatch? m = _fecha.firstMatch(texto);
  if (m == null) return null;
  final String? largo = m.group(3)?.toLowerCase();
  String fecha;
  if (largo != null) {
    fecha = tr('{dia} de {mes}', <String, Object?>{'dia': m.group(2), 'mes': tr(largo)});
    final String? anio = m.group(4);
    if (anio != null) {
      fecha = tr('{diaDelMesLargo} de {year}', <String, Object?>{'diaDelMesLargo': fecha, 'year': anio});
    }
  } else {
    final String? anio = m.group(6);
    fecha = '${m.group(2)} ${tr(m.group(5)!.toLowerCase())}${anio == null ? '' : ' $anio'}';
  }
  final String? dia = m.group(1);
  if (dia == null) return fecha;
  final String bajo = dia.toLowerCase();
  String nombre = _diasCortos.contains(bajo) ? trx('día', bajo) : tr(bajo);
  if (dia != bajo && nombre.isNotEmpty) nombre = '${nombre[0].toUpperCase()}${nombre.substring(1)}';
  return '$nombre $fecha';
}

/// El catálogo de [idioma] (vacío en español); nulo si no se puede leer, y la próxima vez se reintenta.
Future<Map<String, String>?> _cargar(Idioma idioma) async {
  if (idioma == Idioma.es) return const <String, String>{};
  final Map<String, String>? ya = _cargados[idioma];
  if (ya != null) return ya;
  try {
    // Con `load` y no con `loadString`: un catálogo grande se decodificaría en otro hilo.
    final ByteData datos = await (paqueteDeIdiomasParaPruebas ?? rootBundle).load('assets/idiomas/${idioma.codigo}.json');
    final Object? json = jsonDecode(utf8.decode(datos.buffer.asUint8List(datos.offsetInBytes, datos.lengthInBytes)));
    return _cargados[idioma] = Map<String, String>.from(json! as Map<Object?, Object?>);
  } catch (_) {
    return null;
  }
}

/// Cómo se le dice el idioma a la página web (`<html lang>` y el título); en Android no hace nada.
@visibleForTesting
void Function(String idioma, String titulo) escribirEnLaPagina = ponerIdiomaDeLaPagina;

void _poner(Idioma idioma, Map<String, String> catalogo) {
  _catalogo = catalogo;
  _enUso.value = idioma;
  escribirEnLaPagina(idioma.codigo, 'MiSan'); // idiomas: no
}

/// Cuenta los cambios pedidos: si mientras se lee un catálogo se pide otro idioma, gana el último.
int _pedido = 0;

/// Carga [idioma] y, solo si cargó (y no se pidió otro mientras), hace [antes] y lo pone.
Future<void> _pasarA(Idioma idioma, [void Function()? antes]) async {
  final int mio = ++_pedido;
  final Map<String, String>? catalogo = await _cargar(idioma);
  if (catalogo == null || mio != _pedido) return;
  antes?.call();
  _poner(idioma, catalogo);
}

void _recordar(Idioma idioma) {
  _recordado = idioma;
  _guardado.guardar(_claveIdioma, idioma.codigo);
}

List<Locale> Function()? _idiomasDelAparato;

/// Los idiomas del aparato, en su orden de preferencia; las pruebas ponen los suyos (nulo: los de verdad).
@visibleForTesting
void usarIdiomasDelAparato(List<Locale> Function()? idiomas) => _idiomasDelAparato = idiomas;

/// El primero del aparato que la app habla; si ninguno, español.
Idioma _idiomaDelAparato() {
  for (final Locale l in _idiomasDelAparato?.call() ?? PlatformDispatcher.instance.locales) {
    for (final Idioma i in Idioma.values) {
      if (i.codigo == l.languageCode) return i;
    }
  }
  return Idioma.es;
}

/// Al arrancar: lee lo guardado en el aparato y carga su catálogo. Si no carga, esta vez sigue en español y lo
/// guardado se conserva.
Future<void> iniciarIdioma() async {
  _elegidoAqui = _guardado.leer(_claveElegido) == '1';
  // Sin nada recordado, el del aparato; no se guarda, así se vuelve a mirar mientras nadie elija.
  final String? guardado = _guardado.leer(_claveIdioma);
  _recordado = guardado == null ? _idiomaDelAparato() : Idioma.deCodigo(guardado);
  await _pasarA(_recordado);
}

/// La persona elige [idioma]: se guarda en el aparato como elegido aquí y la app se vuelve a dibujar. Si su catálogo
/// no carga, no cambia nada (quien llama lo ve en [idiomaEnUso]).
Future<void> cambiarIdioma(Idioma idioma) => _pasarA(idioma, () {
      _elegidoAqui = true;
      _recordar(idioma);
      _guardado.guardar(_claveElegido, '1');
    });

/// El idioma que dice la cuenta: se usa y se recuerda, sin marcarlo como elegido aquí. Si no carga, no cambia nada.
Future<void> adoptarIdioma(Idioma idioma) => _pasarA(idioma, () => _recordar(idioma));

/// Pone [idioma] al instante, con [catalogo] en vez del de `assets`, y olvida lo elegido.
@visibleForTesting
void fijarIdiomaParaPruebas(Idioma idioma, {Map<String, String>? catalogo}) {
  _pedido++;
  _cargados.clear();
  _elegidoAqui = false;
  _recordado = idioma;
  paqueteDeIdiomasParaPruebas = null;
  if (catalogo != null) _cargados[idioma] = catalogo;
  _poner(idioma, catalogo ?? const <String, String>{});
}
