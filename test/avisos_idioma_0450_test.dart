import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/idioma.dart';
import 'package:misan/main.dart';
import 'package:misan/real/pagos_reales.dart' show textoComprobanteRepetido;
import 'package:misan/tema.dart';
import 'package:misan/version/aviso_apk.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.45.0: los avisos que escribe la base y las novedades de la APK salen en el idioma en uso. Datos inventados.
Map<String, String> _catalogo(Idioma i) =>
    (jsonDecode(File('assets/idiomas/${i.codigo}.json').readAsStringSync()) as Map<String, dynamic>).cast<String, String>();

void _poner(Idioma i) => fijarIdiomaParaPruebas(i, catalogo: _catalogo(i));

const String _union = 'Carla Mora se unió a Prueba';
const String _recordatorio = 'Ana Pérez te recuerda tu cuota de RD\$1,000 · cuota del 5 dic en Prueba';
const String _cambio = 'Se aprobó el cambio en Prueba: ahora cobras el 15 de diciembre (antes el lunes 5 dic).';
const String _envio = 'Ana Pérez te envió RD\$500 · devolución del 6 dic en Prueba · sin comprobante';
const String _edicion = 'Ana Pérez cambió Prueba: ahora es en dólares; el primer pago es el 15 de diciembre. '
    'Si no estás de acuerdo, puedes salir del san.';
const String _suelto = 'Carla dejó una nota del 5 dic';

void main() {
  setUp(() => fijarIdiomaParaPruebas(Idioma.es));
  tearDown(() => fijarIdiomaParaPruebas(Idioma.es));

  test('las plantillas probadas son avisos del servidor', () {
    final List<dynamic> claves = jsonDecode(File('tools/idiomas/claves.json').readAsStringSync()) as List<dynamic>;
    final Set<Object?> delServidor = <Object?>{
      for (final dynamic c in claves)
        if ((c as Map<String, dynamic>)['origen'] == 'servidor') c['clave'],
    };
    expect(
      delServidor,
      containsAll(<String>[
        '{0} se unió a {1}',
        '{0} te recuerda tu cuota de {1} · {2}',
        'Se aprobó el cambio en {0}: ahora cobras el {1} (antes el {2}).',
        '{0} te envió {1} · {2}{3}',
      ]),
    );
  });

  test('en español sale tal cual', () {
    for (final String t in <String>[_union, _recordatorio, _cambio, _envio, _edicion, _suelto]) {
      expect(trServidor(t), t);
    }
  });

  test('inglés: plantillas, fechas y frases de dentro', () {
    _poner(Idioma.en);
    expect(trServidor(_union), 'Carla Mora joined Prueba');
    expect(trServidor(_recordatorio), 'Ana Pérez reminds you of your contribution of RD\$1,000 · contribution of 5 Dec in Prueba');
    expect(trServidor(_cambio), 'The swap in Prueba was approved: you now get paid on December 15 (before, Monday 5 Dec).');
    expect(trServidor(_envio), 'Ana Pérez sent you RD\$500 · refund of 6 Dec in Prueba · no proof');
    expect(trServidor(_edicion),
        "Ana Pérez changed Prueba: it’s now in dollars; the first payment is on December 15. If you don’t agree, you can leave the san.");
    expect(trServidor(_suelto), _suelto);
  });

  test('francés: plantillas, fechas y frases de dentro', () {
    _poner(Idioma.fr);
    expect(trServidor(_union), 'Carla Mora a rejoint Prueba');
    expect(trServidor(_recordatorio),
        'Ana Pérez vous rappelle votre cotisation de RD\$1,000 · cotisation du 5 déc. dans Prueba');
    expect(trServidor(_cambio),
        'Changement approuvé dans Prueba\u00a0: vous recevez le 15 décembre (avant le lundi 5 déc.).');
    expect(trServidor(_envio), contains('du 6 déc. dans Prueba · sans justificatif'));
    expect(trServidor(_suelto), _suelto);
  });

  /// Cada trozo que la base mete dentro de un aviso: (español, inglés, francés).
  const List<(String, String, String)> trozos = <(String, String, String)>[
    (
      'Berta Luna confirmó tu pago de RD\$500 · comisión del 5 dic en Viaje',
      'commission of 5 Dec in Viaje',
      'commission du 5 déc. dans Viaje',
    ),
    (
      'Berta Luna confirmó tu pago de RD\$500 · ganancia del 5 dic en Viaje',
      'commission of 5 Dec in Viaje',
      'commission du 5 déc. dans Viaje',
    ),
    ('Alguien se unió a Viaje', 'Someone joined Viaje', 'Quelqu’un a rejoint Viaje'),
    (
      'Berta L. cambió Viaje: ahora se paga a_medida. Si no estás de acuerdo, puedes salir del san.',
      "it’s now paid on custom dates",
      'on paie désormais à des dates sur mesure',
    ),
    (
      'Ya se hizo la rifa de Viaje: te toca el 5 de enero. · Toca para ver tu fecha',
      'The raffle for Viaje is done: you got January 5. · Tap to see your date',
      'vous avez le 5 janvier. · ',
    ),
    (
      'Ya se hizo la rifa de Viaje: te toca el 5 de enero, el 6 de febrero y el 7 de marzo. · '
          'Puedes cambiar con Dora S. (15 de enero), que lleva los mismos números que tú',
      'you got January 5, February 6 and March 7. · You can swap with Dora S. (January 15), who has the same numbers as you',
      'le 5 janvier, le 6 février et le 7 mars. · Vous pouvez échanger avec Dora S. (15 janvier)',
    ),
    (
      'Ya se hizo la rifa de Viaje: te toca el 5 de enero. · '
          'Puedes cambiar con Dora S. (15 de enero) o con Ana P. (2 de abril), que llevan los mismos números que tú',
      'You can swap with Dora S. (January 15) or Ana P. (April 2), who have the same numbers as you',
      'avec Dora S. (15 janvier) ou Ana P. (2 avril)',
    ),
  ];

  test('cada trozo de dentro de un aviso: español idéntico, inglés y francés traducidos', () {
    for (final (String es, _, _) in trozos) {
      // 0.45.1: el código `a_medida` de los avisos viejos se lee con su nombre.
      expect(trServidor(es), es.replaceFirst('a_medida', 'en fechas a la medida'));
    }
    _poner(Idioma.en);
    for (final (String es, String en, _) in trozos) {
      expect(trServidor(es), contains(en));
    }
    _poner(Idioma.fr);
    for (final (String es, _, String fr) in trozos) {
      expect(trServidor(es), contains(fr));
    }
  });

  test('dónde se usó un comprobante repetido: cada forma que arma la base', () {
    const List<(String, String, String)> formas = <(String, String, String)>[
      ('comisión del 5 dic', '(commission of 5 Dec)', '(commission du 5 déc.)'),
      ('devolución del 5 dic en Viaje', '(refund of 5 Dec in Viaje)', '(remboursement du 5 déc. dans Viaje)'),
      ('cuota del 5 dic (lo envió otra persona)', '(contribution of 5 Dec; sent by someone else)', '(cotisation du 5 déc.; '),
      ('otro san', '(another san)', '(un autre san)'),
    ];
    expect(textoComprobanteRepetido('comisión del 5 dic'), contains('(comisión del 5 dic)'));
    _poner(Idioma.en);
    for (final (String donde, String en, _) in formas) {
      expect(textoComprobanteRepetido(donde), contains(en));
    }
    _poner(Idioma.fr);
    for (final (String donde, _, String fr) in formas) {
      expect(textoComprobanteRepetido(donde), contains(fr));
    }
  });

  testWidgets('la campana muestra el aviso en inglés y el dato guardado no se toca', (WidgetTester tester) async {
    _poner(Idioma.en);
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mis_avisos'] = <Object?>[
      <String, Object?>{
        'id': 'a-1',
        'tipo': 'se_unio',
        'texto': _union,
        'datos': <String, Object?>{'san_id': 's-1'},
        'leida': false,
        'creada': '2026-12-06T14:00:00Z',
      },
    ];
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/avisos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Carla Mora joined Prueba'), findsOneWidget);
    expect(find.textContaining('se unió'), findsNothing);
    expect((f.respuestasRpc['mis_avisos']! as List<Object?>).toString(), contains(_union));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('las novedades de la tarjeta de la APK salen traducidas', (WidgetTester tester) async {
    _poner(Idioma.en);
    // Una línea de las novedades de la versión en curso: las de versiones pasadas salen de los catálogos.
    const String linea = 'En la web, la página ahora avisa al navegador en qué idioma estás usando MiSan.';
    final AvisoApk a = AvisoApk()
      ..usarParaPruebas(
        direccion: 'https://ejemplo.test/android/ultima.json',
        compilacion: 157,
        leer: (Uri u) async => '{"version":"0.45.0","compilacion":158,"url":"https://ejemplo.test/android/MiSan.apk",'
            '"novedades":{"nuevo":["$linea"],"arreglado":[]}}',
        ahora: () => DateTime(2026, 12, 23, 8),
      );
    await a.revisar();
    await tester.pumpWidget(MaterialApp(
      theme: construirTema(paletaMarca, Brightness.light),
      home: Scaffold(body: ListView(children: <Widget>[AvisoApkEnInicio(aviso: a)])),
    ));
    await tester.pumpAndSettle();
    expect(find.text(_catalogo(Idioma.en)[linea]!), findsOneWidget);
    expect(find.text(linea), findsNothing);
  });
}
