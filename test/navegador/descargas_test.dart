@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos.dart';
import 'package:misan/excel.dart';

/// En el navegador de verdad: antes de 0.32.1 toda descarga lanzaba «_Blob is not a constructor».
void main() {
  const String tipo = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  test('descargarBytes con la plantilla no lanza', () {
    final Uint8List bytes = plantillaXlsx();
    expect(bytes, isNotEmpty);
    expect(() => descargarBytes('prueba.xlsx', bytes, tipo), returnsNormally);
  });

  test('descargarBytes con el modelo no lanza', () {
    expect(() => descargarBytes('modelo.xlsx', modeloXlsx(), tipo), returnsNormally);
  });

  test('descargarTexto no lanza', () {
    expect(() => descargarTexto('prueba.csv', 'a,b\n1,2'), returnsNormally);
  });
}
