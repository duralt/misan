/// Los tres idiomas de la app (0.45.0). El español es la clave: el texto queda escrito en español en el código,
/// envuelto en [tr]; en inglés y francés se busca en `assets/idiomas/en.json` o `fr.json` y, si falta, sale el español.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;

import 'almacen/almacen.dart';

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

final RegExp _hueco = RegExp(r'\{([^{}]+)\}');

/// El texto [es] en el idioma en uso, con cada `{clave}` de [valores] puesta en su sitio.
String tr(String es, [Map<String, Object?>? valores]) {
  final String texto = _catalogo[es] ?? es;
  if (valores == null) return texto;
  // De una sola pasada: un valor que traiga llaves no se vuelve a reemplazar.
  return texto.replaceAllMapped(
      _hueco, (Match m) => valores.containsKey(m[1]) ? '${valores[m[1]]}' : m[0]!);
}

/// Plural: [uno] si [n] es 1 y [otros] si no; `{n}` se reemplaza por el número (o por lo que traiga [valores]).
String tn(num n, String uno, String otros, [Map<String, Object?>? valores]) =>
    tr(n == 1 ? uno : otros, <String, Object?>{'n': n, ...?valores});

/// Una clave del catálogo con `{0}`, `{1}`…, lista para reconocer un mensaje del servidor.
class _Plantilla {
  _Plantilla(this.clave, this.patron, this.indices, this.fijo);

  final String clave;
  final RegExp patron;

  /// El número de cada hueco, en el orden en que salen en la clave.
  final List<String> indices;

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
    for (final RegExpMatch h in huecos) {
      patron
        ..write(RegExp.escape(clave.substring(desde, h.start)))
        ..write('(.+?)');
      fijo += h.start - desde;
      desde = h.end;
    }
    patron
      ..write(RegExp.escape(clave.substring(desde)))
      ..write(r'$');
    fijo += clave.length - desde;
    // Sin nada fijo encajaría con cualquier mensaje.
    if (fijo == 0) continue;
    todas.add(_Plantilla(clave, RegExp(patron.toString(), dotAll: true),
        <String>[for (final RegExpMatch h in huecos) h[1]!], fijo));
  }
  todas.sort((_Plantilla a, _Plantilla b) => b.fijo.compareTo(a.fijo));
  _plantillasDe = _catalogo;
  return _plantillas = todas;
}

/// Traduce un mensaje que llega del servidor ya armado en español: por texto exacto o por plantilla
/// (`Solo quedan {0} números`). Si no se reconoce, o en español, sale tal cual.
String trServidor(String mensaje) {
  if (_enUso.value == Idioma.es) return mensaje;
  final String? exacto = _catalogo[mensaje];
  if (exacto != null) return exacto;
  for (final _Plantilla p in _plantillasDelCatalogo()) {
    final RegExpMatch? m = p.patron.firstMatch(mensaje);
    if (m == null) continue;
    final Map<String, String> valores = <String, String>{};
    for (int i = 0; i < p.indices.length; i++) {
      final String capturado = m.group(i + 1)!;
      valores[p.indices[i]] = _catalogo[capturado] ?? capturado;
    }
    return _catalogo[p.clave]!
        .replaceAllMapped(_huecoNumerado, (Match h) => valores[h[1]] ?? h[0]!);
  }
  return mensaje;
}

/// El catálogo de [idioma]; si no se puede leer, vacío (la app sigue en español) y la próxima vez se reintenta.
Future<Map<String, String>> _cargar(Idioma idioma) async {
  if (idioma == Idioma.es) return const <String, String>{};
  final Map<String, String>? ya = _cargados[idioma];
  if (ya != null) return ya;
  try {
    // Con `load` y no con `loadString`: un catálogo grande se decodificaría en otro hilo.
    final ByteData datos = await rootBundle.load('assets/idiomas/${idioma.codigo}.json');
    final Object? json = jsonDecode(utf8.decode(datos.buffer.asUint8List(datos.offsetInBytes, datos.lengthInBytes)));
    return _cargados[idioma] = Map<String, String>.from(json! as Map<Object?, Object?>);
  } catch (_) {
    return const <String, String>{};
  }
}

void _poner(Idioma idioma, Map<String, String> catalogo) {
  _catalogo = catalogo;
  _enUso.value = idioma;
}

/// Cuenta los cambios pedidos: si mientras se lee un catálogo se pide otro idioma, gana el último.
int _pedido = 0;

Future<void> _pasarA(Idioma idioma) async {
  final int mio = ++_pedido;
  final Map<String, String> catalogo = await _cargar(idioma);
  if (mio == _pedido) _poner(idioma, catalogo);
}

/// Al arrancar: lee lo guardado en el aparato y carga su catálogo.
Future<void> iniciarIdioma() async {
  _elegidoAqui = _guardado.leer(_claveElegido) == '1';
  await _pasarA(Idioma.deCodigo(_guardado.leer(_claveIdioma)));
}

/// La persona elige [idioma]: se guarda en el aparato como elegido aquí y la app se vuelve a dibujar.
Future<void> cambiarIdioma(Idioma idioma) async {
  _elegidoAqui = true;
  _guardado.guardar(_claveIdioma, idioma.codigo);
  _guardado.guardar(_claveElegido, '1');
  await _pasarA(idioma);
}

/// El idioma que dice la cuenta: se usa y se recuerda, sin marcarlo como elegido aquí.
Future<void> adoptarIdioma(Idioma idioma) async {
  _guardado.guardar(_claveIdioma, idioma.codigo);
  await _pasarA(idioma);
}

/// Pone [idioma] al instante, con [catalogo] en vez del de `assets`, y olvida lo elegido.
@visibleForTesting
void fijarIdiomaParaPruebas(Idioma idioma, {Map<String, String>? catalogo}) {
  _pedido++;
  _cargados.clear();
  _elegidoAqui = false;
  if (catalogo != null) _cargados[idioma] = catalogo;
  _poner(idioma, catalogo ?? const <String, String>{});
}
