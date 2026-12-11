import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/armar.dart' show textoNoPidieronTurno;

/// 0.33.1: textos de la crítica de diseño 3 que se prueban sin pantalla.
void main() {
  test('H15: «Sin turno todavía» no manda a un botón que no existe', () {
    expect(textoNoPidieronTurno(sorteoEnLaApp: true),
        'No pidieron turno. Sus fechas salen en el sorteo, cuando todos acepten.');
    expect(textoNoPidieronTurno(sorteoEnLaApp: false), 'No pidieron turno. Toca «Acomodar» y MiSan los reparte.');
  });
}
