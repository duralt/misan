import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';

void main() {
  test('buscar clave', () {
    final Armado lista = armadoInicial(contabilidad, sinFechas: true);
    int mostradas = 0;
    final Stopwatch sw = Stopwatch()..start();
    for (int i = -1; i < 20000 && sw.elapsedMilliseconds < 150000; i++) {
      final String clave = i < 0 ? 'CONTA-2026' : 'CONTA-2026-$i';
      final Armado re = lista.acomodar(semilla: clave).armado;
      if (re.personasSinFecha != 0) continue;
      int f(Miembro m) {
        for (final PersonaArmada p in re.personas) {
          if (p.miembro == m) return re.fechaDe(p.id) ?? -1;
        }
        return -1;
      }
      final int j = f(Gente.junior), a = f(Gente.ana), y = f(Gente.yokasta);
      if (i < 0 || (j == 1 && a == 1 && mostradas < 3)) {
        // ignore: avoid_print
        print('CLAVE $clave junior=$j ana=$a yokasta=$y');
        if (j == 1 && a == 1) mostradas++;
        if (j == 1 && a == 1 && y == 7) {
          // ignore: avoid_print
          print('CLAVE_BUENA $clave');
          final List<List<String>> g = <List<String>>[
            for (int d = 0; d < re.fechas.length; d++)
              <String>[
                for (final PersonaArmada p in re.personas)
                  if (re.fechaDe(p.id) == d) "'${p.miembro.nombre}:${re.numerosDe(p.id)}'",
              ],
          ];
          // ignore: avoid_print
          print('LAYOUT $g');
          break;
        }
      }
    }
    // ignore: avoid_print
    print('FIN ${sw.elapsedMilliseconds} ms');
  });
}
