import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/enlaces.dart';
import 'package:misan/idioma.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/version/aviso_apk.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.45.1: el código de entrada y las páginas de misan.do en el idioma en uso. Datos inventados.
Map<String, String> _catalogo(Idioma i) =>
    (jsonDecode(File('assets/idiomas/${i.codigo}.json').readAsStringSync()) as Map<String, dynamic>).cast<String, String>();

void _poner(Idioma i) =>
    fijarIdiomaParaPruebas(i, catalogo: i == Idioma.es ? null : _catalogo(i));

void main() {
  setUp(() => fijarIdiomaParaPruebas(Idioma.es));
  tearDown(() => fijarIdiomaParaPruebas(Idioma.es));

  for (final Idioma i in Idioma.values) {
    test('el código se pide con el idioma en uso: ${i.codigo}', () async {
      final ServidorFalso f = ServidorFalso();
      prepararReal(f);
      _poner(i);
      expect(await sesionReal.pedir('ana@ejemplo.com'), isTrue);
      expect(f.idiomasDeCodigo, <String?>[i.codigo]);
    });
  }

  test('las páginas de la portada llevan el idioma; lo demás no cambia', () {
    const Map<String, (String, String)> paginas = <String, (String, String)>{
      'https://misan.do': ('https://misan.do/en/', 'https://misan.do/fr/'),
      'https://misan.do/': ('https://misan.do/en/', 'https://misan.do/fr/'),
      'https://misan.do/terminos/': ('https://misan.do/en/terminos/', 'https://misan.do/fr/terminos/'),
      'https://misan.do/privacidad/': ('https://misan.do/en/privacidad/', 'https://misan.do/fr/privacidad/'),
      'https://misan.do/encuesta/': ('https://misan.do/en/encuesta/', 'https://misan.do/fr/encuesta/'),
      'https://misan.do/android/': ('https://misan.do/android/en/', 'https://misan.do/android/fr/'),
    };
    const List<String> iguales = <String>[
      'https://misan.do/android/MiSan-0.45.1-159.apk',
      'https://misan.do/android/ultima.json',
      'https://misan.do/android/en/',
      'https://app.misan.do/',
      'https://app.misan.do/#/u/K7M2QX9P',
    ];
    for (final Idioma i in Idioma.values) {
      _poner(i);
      paginas.forEach((String es, (String, String) otros) {
        final String espera = switch (i) { Idioma.es => es, Idioma.en => otros.$1, Idioma.fr => otros.$2 };
        expect(enlaceMisan(Uri.parse(es)).toString(), espera);
      });
      for (final String u in iguales) {
        expect(enlaceMisan(Uri.parse(u)).toString(), u);
      }
    }
  });

  test('el aviso de la APK abre la página en el idioma en uso y el .apk tal cual', () async {
    const String apk = 'https://ejemplo.test/android/MiSan-0.45.1-159.apk';
    final List<Uri> paginas = <Uri>[];
    final List<Uri> descargas = <Uri>[];
    final AvisoApk a = AvisoApk()
      ..usarParaPruebas(
        direccion: 'https://ejemplo.test/android/ultima.json',
        compilacion: 1,
        leer: (Uri u) async => '{"version":"0.45.1","compilacion":159,"url":"https://ejemplo.test/android/",'
            '"apk":"$apk","notas":"https://ejemplo.test/android/"}',
        ahora: () => DateTime(2026, 12, 24, 8),
        abrir: (Uri u) async {
          descargas.add(u);
          return true;
        },
        abrirNotas: (Uri u) async {
          paginas.add(u);
          return true;
        },
      );
    await a.revisar();
    await a.verNotas();
    // Cambiar de idioma vale al momento, sin volver a leer el aviso.
    _poner(Idioma.fr);
    await a.verNotas();
    await a.descargar();
    expect(paginas.map((Uri u) => '$u'),
        <String>['https://ejemplo.test/android/', 'https://ejemplo.test/android/fr/']);
    expect(descargas, <Uri>[Uri.parse(apk)]);
  });

  test('el aviso viejo con «a_medida» se ve con el nombre normal, y el nuevo también se traduce', () {
    String aviso(String f) => 'Berta L. cambió Viaje: ahora se paga $f. Si no estás de acuerdo, puedes salir del san.';
    const String nombre = 'en fechas a la medida';
    expect(trServidor(aviso('a_medida')), aviso(nombre));
    expect(trServidor(aviso(nombre)), aviso(nombre));
    for (final (Idioma i, String espera) in <(Idioma, String)>[
      (Idioma.en, 'on custom dates'),
      (Idioma.fr, 'à des dates sur mesure'),
    ]) {
      _poner(i);
      for (final String f in <String>['a_medida', nombre]) {
        expect(trServidor(aviso(f)), contains(espera));
        expect(trServidor(aviso(f)), isNot(contains('a_medida')));
      }
    }
  });

  test('las novedades 0.45.1 están traducidas', () {
    final Map<String, dynamic> n =
        jsonDecode(File('novedades/0.45.1.json').readAsStringSync()) as Map<String, dynamic>;
    final List<String> lineas = (n['nuevo'] as List<dynamic>).cast<String>();
    expect(lineas, hasLength(2));
    for (final Idioma i in <Idioma>[Idioma.en, Idioma.fr]) {
      final Map<String, String> c = _catalogo(i);
      for (final String l in lineas) {
        expect(c[l], isNotEmpty);
        expect(c[l]!.length, lessThanOrEqualTo(maxLetrasNovedad));
      }
    }
  });
}
