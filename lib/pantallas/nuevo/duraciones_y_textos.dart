import '../../idioma.dart';

/// 0.42.0: cuántas fechas puede durar un san de [numeros] números: las que reparten parejo, de 2 a 60.
List<int> duracionesDe(int numeros) => <int>[
      for (int d = 2; d <= 60 && d <= numeros; d++)
        if (numeros % d == 0) d,
    ];

/// La que propone la app: la más cercana a 10 (en un empate, la menor). [validas] va en orden y no vacía.
int duracionPropuesta(List<int> validas) =>
    validas.reduce((int a, int b) => (b - 10).abs() < (a - 10).abs() ? b : a);

/// La nota bajo el selector: hasta 5 duraciones, las más parecidas a la propuesta (en proporción), en orden.
String notaDeDuraciones(int numeros, List<int> validas) {
  if (validas.length == 1) return tr('Con {numeros} números solo puede durar {validas} fechas.', {'numeros': numeros, 'validas': validas.first});
  final int p = duracionPropuesta(validas);
  double lejos(int d) => d > p ? d / p : p / d;
  final List<int> cerca = <int>[...validas]..sort((int a, int b) {
      final int c = lejos(a).compareTo(lejos(b));
      return c != 0 ? c : a.compareTo(b);
    });
  final List<int> v = cerca.take(5).toList()..sort();
  final String lista = tr('{v} o {v2}', {'v': v.sublist(0, v.length - 1).join(', '), 'v2': v.last});
  return tr('Con {numeros} números puede durar {lista} fechas: son las que reparten parejo.', {'numeros': numeros, 'lista': lista});
}

/// H8: lo que dice «Que lo sortee la app» en la pregunta del orden de un san por números.
String textoSubtituloSorteo(int cobranPorFecha) => cobranPorFecha <= 1
    ? tr('MiSan sortea las fechas. Cada persona lleva 1 número.')
    : tr('MiSan sortea las fechas. Cada persona lleva hasta {cobranPorFecha} números y los cobra todos el mismo día.', {'cobranPorFecha': cobranPorFecha});

/// H8: lo que dice «Yo pongo las fechas».
String get textoSubtituloAMano => tr('Tú decides quién cobra cuándo. Quien lleva 2 números cobra en 2 fechas distintas.');

/// H9: «Sin tope» y «Pongo un máximo».
String get textoSubtituloSinTope => tr('Cada quien lleva los números que quiera. Cada número cobra en su propia fecha.');
String get textoSubtituloMaximo => tr('Tú decides hasta cuántos números puede llevar una persona.');
