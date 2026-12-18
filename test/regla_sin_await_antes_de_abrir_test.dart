import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regla de 0.32.2: Safari bloquea `window.open` y el portapapeles cuando ocurren DESPUÉS de un `await` (ya fuera
/// del toque). Ningún manejador abre un enlace ni copia al portapapeles después de esperar a otra cosa. Lo que
/// hace falta esperar (el servidor) se hace en un toque y lo de abrir/copiar va en un segundo toque, con el dato
/// ya preparado. Esperar a un diálogo o a una hoja cuenta como parte del toque.
void main() {
  test('ningún abrir enlace ni copiar va después de un await en el mismo manejador', () {
    // abrirPagina (0.39.0, el panel de administración) también es `window.open` en la web.
    final RegExp llamada = RegExp(r'abrirEnlaceUnaVez\(|abrirEnlace\(|abrirPagina\(|Clipboard\.setData\(');
    final RegExp esperaPermitida = RegExp(r'showDialog|showModalBottomSheet|showDatePicker|Clipboard\.setData|showMenu');
    final List<String> malos = <String>[];
    for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart') || e.path.contains('lib/archivos/')) continue;
      final String t = e.readAsStringSync();
      for (final RegExpMatch m in llamada.allMatches(t)) {
        // La definición de las funciones mismas no cuenta.
        final int ini = t.lastIndexOf('\n', m.start) + 1;
        final String linea = t.substring(ini, t.indexOf('\n', m.start));
        if (RegExp(r'^\s*(void|Future<void>)\s').hasMatch(linea)) continue;
        // El bloque `{` más cercano que sea `async`.
        int profundidad = 0;
        int? inicioAsync;
        for (int j = m.start - 1; j >= 0; j--) {
          final String c = t[j];
          if (c == '}') {
            profundidad++;
          } else if (c == '{') {
            if (profundidad == 0) {
              final String antes = t.substring(j - 12 < 0 ? 0 : j - 12, j).trimRight();
              if (antes.endsWith('async')) {
                inicioAsync = j;
                break;
              }
              // `if (...) {`, `else {`, `try {`…: sigue subiendo. Un cierre o método síncrono corta la búsqueda.
              final int lin = t.lastIndexOf('\n', j) + 1;
              final String cabeza = t.substring(lin, j).trim();
              final bool control = RegExp(r'^(\} )?(else if|if|for|while|switch|catch|on \w+ catch)\b').hasMatch(cabeza) ||
                  RegExp(r'(^|\} )(else|try|finally)$').hasMatch(cabeza);
              if (!control) break;
            } else {
              profundidad--;
            }
          }
        }
        if (inicioAsync == null) continue;
        final String cuerpo = t.substring(inicioAsync, ini);
        if (linea.contains('// tras-await-ok')) continue;
        for (final String l in cuerpo.split('\n')) {
          if (l.contains('await ') && !esperaPermitida.hasMatch(l) && !l.trimLeft().startsWith('//')) {
            final int numero = '\n'.allMatches(t.substring(0, m.start)).length + 1;
            malos.add('${e.path}:$numero  (después de «${l.trim()}»)');
            break;
          }
        }
      }
    }
    expect(malos, isEmpty, reason: 'Abrir enlace o copiar después de un await:\n${malos.join('\n')}');
  });
}
