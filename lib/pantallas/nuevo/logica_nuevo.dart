import '../../datos.dart';
import '../../excel.dart' show DatosExcel, FilaImportada;
import '../../idioma.dart';
import '../../servidor/servidor.dart' show ErrorDeServidor;

// La lógica de «Nuevo san» que no toca el estado de la pantalla: recibe datos y devuelve datos.

/// La lista de Excel [d] como se guarda en el borrador de «Nuevo san».
Map<String, Object?> listaExcelAJson(DatosExcel d) => <String, Object?>{
      'valor': d.valor,
      'conEnlace': d.conEnlace,
      'yoFila': d.yoFila,
      'misUnidades': d.misUnidades,
      'filas': <Map<String, Object?>>[
        for (final FilaImportada f in d.filas)
          <String, Object?>{
            'n': f.nombre,
            't': f.telefono,
            'u': f.numeros,
            'm': f.medio,
            'fr': f.fraccion,
            'to': f.total,
            'f': f.fechaTexto,
          },
      ],
    };

FilaImportada _filaDeJson(Map<String, Object?> x) => FilaImportada(
      nombre: x['n']! as String,
      telefono: x['t']! as String,
      numeros: x['u'] as int?,
      medio: x['m']! as bool,
      fraccion: x['fr']! as bool,
      total: x['to'] as int?,
      fechaTexto: x['f']! as String,
    );

/// Lo contrario de [listaExcelAJson]. Lanza si lo guardado no se entiende.
DatosExcel listaExcelDeJson(Map<String, Object?> e, {required bool migrar}) => DatosExcel(
      valor: e['valor']! as int,
      conEnlace: e['conEnlace']! as bool,
      yoFila: e['yoFila'] as int?,
      misUnidades: e['misUnidades'] as int?,
      migrar: migrar,
      filas: <FilaImportada>[
        for (final Object? x in e['filas']! as List<Object?>) _filaDeJson(x! as Map<String, Object?>),
      ],
    );

/// El valor de [valores] que se llama [nombre], o [otro] si ninguno.
T valorPorNombre<T extends Enum>(List<T> valores, Object? nombre, T otro) {
  for (final T v in valores) {
    if (v.name == nombre) return v;
  }
  return otro;
}

/// El servidor viejo rechaza `frecuencia: 'a_medida'` como dato malo (o la función no lo acepta).
bool servidorSinAMedida(ErrorDeServidor e) =>
    e.funcionNoExiste ||
    e.original.contains('Revisa los datos del san') ||
    e.original.contains('frecuencia_san') ||
    e.original.contains('a_medida');

/// Lo que falta para cerrar solo el armado de Excel (nulo si está completo y válido para el servidor).
String? faltaParaCerrarArmado(Armado a, bool sorteo) {
  if (a.sinDueno > 0) {
    final int n = a.sinDueno;
    return tr('Faltan {cantidadTexto} por repartir entre las personas.', {'cantidadTexto': cantidadTexto(n, a.escala)});
  }
  final List<String> r = <String>[
    for (final (TipoRazon tipo, String x) in a.razonesConTipo)
      if (!(sorteo && (tipo == TipoRazon.sinFecha || tipo == TipoRazon.fechaIncompleta))) x,
  ];
  if (r.isEmpty) return null;
  final int sin = a.personasSinFecha;
  if (!sorteo && sin > 0) {
    return tr('Faltan {sin} {v1} por colocar en una fecha.', {'sin': sin, 'v1': sin == 1 ? tr('persona') : tr('personas')});
  }
  return '${r.first}.';
}

/// «12 números no se reparten parejo en grupos de 5. Prueba con 2, 3, 4 o 6.»
String textoNoParejo(int numeros, int porFecha) {
  final List<int> prueba = <int>[
    for (int d = 1; d <= numeros ~/ 2; d++)
      if (numeros % d == 0) d,
  ];
  final String sug = prueba.isEmpty ? '' : tr(' Prueba con {prueba}.', {'prueba': prueba.take(5).map((int d) => '$d').join(', ')});
  return tr('{numeros} números no se reparten parejo de {kFecha} en {kFecha}.{sug}', {'numeros': numeros, 'kFecha': porFecha, 'sug': sug});
}

/// La primera de [filas] cuya fecha no es una de [fechas], dicha para quien organiza; nulo si todas caben.
String? textoFilaSinLugar(List<FilaImportada> filas, List<DateTime> fechas) {
  for (int i = 0; i < filas.length; i++) {
    final FilaImportada f = filas[i];
    final DateTime? d = f.fecha;
    if (d == null) continue;
    if (!fechas.any((DateTime x) => x.year == d.year && x.month == d.month && x.day == d.day)) {
      return tr('Fila {v1} · {nombre}: el {fechaCorta} {year} no es una fecha de este san. '
          'Vuelve a «Traer desde Excel» y corrígela o déjala vacía.', {'v1': i + 1, 'nombre': f.nombre, 'fechaCorta': fechaCorta(d), 'year': d.year});
    }
  }
  return null;
}
