import 'dart:convert';
import 'dart:io';


import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen.dart';
import 'package:misan/idioma.dart';
import 'package:misan/servidor/servidor.dart';

import 'catalogo_roto.dart';

/// 0.45.0: la app en tres idiomas. Datos inventados.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AlmacenEnMemoria almacen;

  setUp(() {
    almacen = AlmacenEnMemoria();
    usarAlmacenDeIdioma(almacen);
    fijarIdiomaParaPruebas(Idioma.es);
  });

  tearDown(() {
    usarAlmacenDeIdioma(null);
    fijarIdiomaParaPruebas(Idioma.es);
  });

  test('deCodigo: los tres, y lo desconocido o nulo es español', () {
    expect(Idioma.deCodigo('es'), Idioma.es);
    expect(Idioma.deCodigo('en'), Idioma.en);
    expect(Idioma.deCodigo('fr'), Idioma.fr);
    expect(Idioma.deCodigo('ht'), Idioma.es);
    expect(Idioma.deCodigo(null), Idioma.es);
    expect(Idioma.values.map((Idioma i) => i.nombre), <String>['Español', 'English', 'Français']);
  });

  test('tr en español devuelve lo mismo, con y sin valores', () {
    expect(tr('¿Cómo funciona un san?'), '¿Cómo funciona un san?');
    expect(tr('Deja {esto} como está'), 'Deja {esto} como está');
    expect(tr('Cobras {total} una vez', <String, Object?>{'total': r'RD$1,000'}), r'Cobras RD$1,000 una vez');
    expect(tr('{a} y {b}', <String, Object?>{'a': '{b}', 'b': 2}), '{b} y 2');
    expect(tr('Hola {quien}', <String, Object?>{'otra': 1}), 'Hola {quien}');
  });

  test('tr con catálogo: traduce, y lo que falta cae al español', () {
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{'Cobras {total} una vez': 'You collect {total} once'});
    expect(tr('Cobras {total} una vez', <String, Object?>{'total': r'US$100'}), r'You collect US$100 once');
    expect(tr('Falta {n}', <String, Object?>{'n': 3}), 'Falta 3');
  });

  test('tn: uno solo con 1, y pone {n}', () {
    expect(tn(1, '{n} número', '{n} números'), '1 número');
    expect(tn(0, '{n} número', '{n} números'), '0 números');
    expect(tn(3, '{n} número', '{n} números'), '3 números');
    expect(tn(0.5, '{n} número', '{n} números', <String, Object?>{'n': '½'}), '½ números');
    fijarIdiomaParaPruebas(Idioma.en,
        catalogo: <String, String>{'{n} número de {san}': '{n} number in {san}', '{n} números de {san}': '{n} numbers in {san}'});
    expect(tn(2, '{n} número de {san}', '{n} números de {san}', <String, Object?>{'san': 'Ejemplo'}), '2 numbers in Ejemplo');
  });

  test('trServidor: en español, tal cual', () {
    expect(trServidor('Solo quedan 3 números'), 'Solo quedan 3 números');
  });

  test('trServidor: exacto, por plantilla, la de más texto fijo y valores que son clave', () {
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{
      'Revisa los datos del san': 'Check the san details',
      'Solo quedan {0} números': 'Only {0} numbers left',
      '{0} números': '{0} numbers',
      '{0} pasa el tope de {1} por persona': 'The limit of {1} per person is exceeded by {0}',
      'Esa persona': 'That person',
      'No se puede (todavía).': 'Not possible (yet).',
    });
    expect(trServidor('Revisa los datos del san'), 'Check the san details');
    expect(trServidor('Solo quedan 3 números'), 'Only 3 numbers left');
    expect(trServidor('12 números'), '12 numbers');
    expect(trServidor('Esa persona pasa el tope de 2 por persona'), 'The limit of 2 per person is exceeded by That person');
    expect(trServidor('No se puede (todavía).'), 'Not possible (yet).');
    expect(trServidor('No se puede todavía.'), 'No se puede todavía.');
    expect(trServidor('Algo que nadie ha traducido'), 'Algo que nadie ha traducido');
    expect(trServidor('Ya solo quedan 3 números, avisa'), 'Ya solo quedan 3 números, avisa');
  });

  test('ErrorDeServidor: enseña el mensaje traducido al pedirlo y conserva el original', () {
    final ErrorDeServidor e = ErrorDeServidor('Solo quedan 3 números');
    expect(e.mensaje, 'Solo quedan 3 números');
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{'Solo quedan {0} números': 'Only {0} numbers left'});
    expect(e.mensaje, 'Only 3 numbers left');
    expect(e.original, 'Solo quedan 3 números');
  });

  test('la elección se guarda en el aparato y se lee al arrancar', () async {
    await cambiarIdioma(Idioma.fr);
    expect(idiomaElegidoAqui, isTrue);
    expect(tr('Idioma'), 'Langue');
    fijarIdiomaParaPruebas(Idioma.es);
    expect(idiomaElegidoAqui, isFalse);
    await iniciarIdioma();
    expect(idiomaEnUso.value, Idioma.fr);
    expect(idiomaElegidoAqui, isTrue);
  });

  test('el idioma de la cuenta se recuerda sin marcarlo como elegido aquí', () async {
    await adoptarIdioma(Idioma.en);
    fijarIdiomaParaPruebas(Idioma.es);
    await iniciarIdioma();
    expect(idiomaEnUso.value, Idioma.en);
    expect(idiomaElegidoAqui, isFalse);
  });

  test('catálogo que no carga: ni elegir ni adoptar cambian nada', () async {
    paqueteDeIdiomasParaPruebas = CatalogoRoto();
    await cambiarIdioma(Idioma.en);
    await adoptarIdioma(Idioma.fr);
    expect(idiomaEnUso.value, Idioma.es);
    expect(idiomaElegidoAqui, isFalse);
    expect(almacen.datos, isEmpty);
  });

  test('al arrancar sin catálogo sigue en español, conserva la elección y reintenta', () async {
    almacen.datos['misan.idioma'] = 'en';
    almacen.datos['misan.idioma.aqui'] = '1';
    paqueteDeIdiomasParaPruebas = CatalogoRoto();
    await iniciarIdioma();
    expect(idiomaEnUso.value, Idioma.es);
    expect(idiomaGuardado, Idioma.en);
    expect(idiomaElegidoAqui, isTrue);
    expect(almacen.datos['misan.idioma'], 'en');
    paqueteDeIdiomasParaPruebas = null;
    await iniciarIdioma();
    expect(idiomaEnUso.value, Idioma.en);
  });

  group('sin nada recordado, el idioma del aparato', () {
    Future<void> arrancar(List<Locale> aparato) async {
      usarIdiomasDelAparato(() => aparato);
      await iniciarIdioma();
    }

    tearDown(() => usarIdiomasDelAparato(() => const <Locale>[Locale('es')]));

    test('francés, inglés en segundo lugar y uno que no hablamos', () async {
      await arrancar(const <Locale>[Locale('fr', 'FR')]);
      expect(idiomaEnUso.value, Idioma.fr);
      await arrancar(const <Locale>[Locale('de', 'DE'), Locale('en', 'US')]);
      expect(idiomaEnUso.value, Idioma.en);
      await arrancar(const <Locale>[Locale('pt', 'BR')]);
      expect(idiomaEnUso.value, Idioma.es);
      await arrancar(const <Locale>[]);
      expect(idiomaEnUso.value, Idioma.es);
      // No cuenta como elegido ni se guarda.
      expect(idiomaElegidoAqui, isFalse);
      expect(almacen.datos, isEmpty);
    });

    test('lo recordado manda sobre el aparato', () async {
      almacen.datos['misan.idioma'] = 'es';
      await arrancar(const <Locale>[Locale('en', 'US')]);
      expect(idiomaEnUso.value, Idioma.es);
    });
  });

  test('una traducción vacía cae al español', () {
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{
      'Guardar': '',
      'Solo quedan {0} números': '',
      'Falta {0}': '{0} is missing',
      'el nombre': '',
    });
    expect(tr('Guardar'), 'Guardar');
    expect(trServidor('Guardar'), 'Guardar');
    expect(trServidor('Solo quedan 3 números'), 'Solo quedan 3 números');
    expect(trServidor('Falta el nombre'), 'el nombre is missing');
  });

  test('trServidor con un mensaje de varias líneas', () {
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{'No se pudo:\n{0}': 'It failed:\n{0}'});
    expect(trServidor('No se pudo:\nuno\ndos'), 'It failed:\nuno\ndos');
  });

  test('los dos catálogos tienen las mismas claves y los mismos huecos', () {
    Map<String, String> leer(String codigo) => Map<String, String>.from(
        jsonDecode(File('assets/idiomas/$codigo.json').readAsStringSync()) as Map<String, Object?>);
    final Map<String, String> en = leer('en');
    final Map<String, String> fr = leer('fr');
    expect(fr.keys.toSet(), en.keys.toSet());
    final RegExp hueco = RegExp(r'\{[^{}]+\}');
    Set<String> huecos(String s) => hueco.allMatches(s).map((Match m) => m[0]!).toSet();
    for (final String clave in en.keys) {
      expect(huecos(en[clave]!), huecos(clave), reason: clave);
      expect(huecos(fr[clave]!), huecos(clave), reason: clave);
    }
  });
}
