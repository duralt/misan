/// La moneda de un san (0.44.0): una sola por san. MiSan no convierte ni suma una moneda con otra.
library;

import 'idioma.dart';

enum Moneda {
  dop('RD\$', 'DOP', 'pesos'), // idiomas: clave
  usd('US\$', 'USD', 'dólares'); // idiomas: clave

  const Moneda(this.simbolo, this.codigo, this._palabra);

  /// «RD$» o «US$».
  final String simbolo;

  /// Como la guarda el servidor: «DOP» o «USD».
  final String codigo;

  /// «pesos» o «dólares».
  final String _palabra;
  String get palabra => tr(_palabra);

  /// Lo que no sea «USD» (también nulo: lo guardado antes de las monedas) es pesos.
  static Moneda deCodigo(String? c) => c == 'USD' ? Moneda.usd : Moneda.dop;

  /// 2000 -> «RD$2,000».
  String escribe(int n) => '$simbolo${miles(n)}';
}

/// 20000 -> «20,000».
String miles(int valor) {
  final String s = valor.abs().toString();
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return valor < 0 ? '-${b.toString()}' : b.toString();
}

/// Un importe con su moneda: «RD$1,500» o «US$1,500».
String dinero(int n, Moneda m) => m.escribe(n);

/// Lo que SIEMPRE es en pesos (MiSan Plus, portada, calculadora).
String pesos(int n) => Moneda.dop.escribe(n);

/// Un importe cuya moneda puede no conocerse (un san que no está en la lista): sin moneda va el número solo
/// («1,500»), nunca «RD$» por las dudas.
String escribirDinero(int n, Moneda? m) => m == null ? miles(n) : m.escribe(n);

/// El título de una columna de importes: en dólares lo dice («Cobra en total (US$)»); en pesos queda como siempre.
String conMoneda(String titulo, Moneda? m) => m == Moneda.usd ? '$titulo (${Moneda.usd.simbolo})' : titulo;

/// Lo que suman varios sanes: una cifra por moneda, nunca una suma entre monedas. «RD$3,500», «US$100» o
/// «RD$3,500 y US$100» (pesos primero); sin nada, «RD$0».
String sumaDeMonedas(Map<Moneda?, int> t) {
  final List<String> partes = <String>[
    for (final Moneda m in Moneda.values)
      if ((t[m] ?? 0) != 0) m.escribe(t[m]!),
    if ((t[null] ?? 0) != 0) miles(t[null]!),
  ];
  return partes.isEmpty ? pesos(0) : partes.join(tr(' y '));
}
