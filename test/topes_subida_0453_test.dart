import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/idioma.dart';
import 'package:misan/real/fallos.dart';
import 'package:misan/real/registro_errores.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/servidor/servidor_supabase.dart';
import 'package:misan/version/aviso_apk.dart' show maxLetrasNovedad;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'servidor_falso.dart';

/// 0.45.3: al chocar con un tope de subidas se ve el mensaje del servidor y no cuenta como fallo. Datos inventados.
const List<String> _mensajes = <String>[
  'Llegaste al tope de hoy (60 fotos y comprobantes). Mañana puedes seguir.',
  'Llegaste al tope de hoy (15 MB en fotos y comprobantes). Mañana puedes seguir.',
  'Llenaste tu espacio para fotos y comprobantes.',
];

Map<String, dynamic> _leer(String ruta) => jsonDecode(File(ruta).readAsStringSync()) as Map<String, dynamic>;

void main() {
  test('se dice el mensaje del servidor, venga solo o dentro de otro y con el estado que venga', () {
    for (final String m in _mensajes) {
      for (final StorageException s in <StorageException>[
        StorageException(m, statusCode: '500'),
        StorageException('insert into "objects" ("metadata") values (1) - $m', statusCode: '400'),
        StorageException(m, statusCode: '403'),
      ]) {
        final ErrorDeServidor e = traducirError(s);
        expect(e.original, m);
        expect(e.mensaje, m);
        expect(esFalloDelServidor(e), isFalse);
      }
    }
  });

  test('otro fallo al subir sigue como antes', () {
    final ErrorDeServidor e = traducirError(StorageException('Internal Server Error', statusCode: '500'));
    expect(e.original, 'No se pudo subir el comprobante. Inténtalo otra vez.');
    expect(esFalloDelServidor(e), isTrue);
  });

  test('no ofrece reportar, ni repetido, ni se anota como error', () {
    final ServidorFalso f = ServidorFalso();
    fallos
      ..limpiar()
      ..activo = true;
    registroErrores
      ..reiniciar()
      ..activo = true
      ..deServidor = (() => f);
    addTearDown(() {
      fallos
        ..limpiar()
        ..activo = false;
      registroErrores.reiniciar();
    });
    for (final String m in _mensajes) {
      final ErrorDeServidor e = traducirError(StorageException(m, statusCode: '500'));
      fallos.alErrorDelServidor(e);
      fallos.alErrorDelServidor(e);
      registroErrores.anotar(e);
    }
    expect(fallos.pendiente, isNull);
    expect(fallos.ultimo, isNull);
    expect(f.llamadas, isEmpty);
  });

  test('sale traducido, también lo que se cuenta en el tope', () {
    addTearDown(() => fijarIdiomaParaPruebas(Idioma.es));
    for (final Idioma i in <Idioma>[Idioma.en, Idioma.fr]) {
      final Map<String, dynamic> c = _leer('assets/idiomas/${i.codigo}.json');
      fijarIdiomaParaPruebas(i, catalogo: c.cast<String, String>());
      for (final String tope in topesDeSubidaDelDia) {
        final String dicho = trServidor('Llegaste al tope de hoy ($tope). Mañana puedes seguir.');
        expect(dicho, contains(c[tope] as String));
        expect(dicho, isNot(contains('Mañana')));
      }
      expect(trServidor(_mensajes.last), c[_mensajes.last]);
    }
  });

  test('las novedades 0.45.3 son cortas y están traducidas', () {
    final List<String> lineas = (_leer('novedades/0.45.3.json')['arreglado'] as List<dynamic>).cast<String>();
    expect(lineas, isNotEmpty);
    for (final String idioma in <String>['en', 'fr']) {
      final Map<String, dynamic> c = _leer('assets/idiomas/$idioma.json');
      for (final String l in lineas) {
        expect(l.length, lessThan(maxLetrasNovedad));
        expect(c[l], isNotEmpty);
        expect((c[l] as String).length, lessThan(maxLetrasNovedad));
      }
    }
  });
}
