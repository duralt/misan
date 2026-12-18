@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos.dart';
import 'package:misan/excel.dart';

/// En el navegador de verdad: antes de 0.32.1 toda descarga lanzaba «_Blob is not a constructor». Desde 0.39.0 la
/// descarga devuelve cómo terminó: en la web, siempre «bajada».
void main() {
  const String tipo = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  test('descargarBytes con la plantilla no falla', () async {
    final Uint8List bytes = plantillaXlsx();
    expect(bytes, isNotEmpty);
    expect(await descargarBytes('prueba.xlsx', bytes, tipo), Descarga.bajada);
  });

  test('descargarBytes con el modelo no falla', () async {
    expect(await descargarBytes('modelo.xlsx', modeloXlsx(), tipo), Descarga.bajada);
  });

  test('descargarTexto no falla', () async {
    expect(await descargarTexto('prueba.csv', 'a,b\n1,2'), Descarga.bajada);
  });
}
