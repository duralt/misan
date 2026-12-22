// «¿Quisiste decir gmail.com?» (0.42.0): si el dominio del correo se parece mucho a uno de los más usados sin
// ser igual, se sugiere el correcto. Solo sugiere: nunca cambia nada sin que la persona lo toque.

/// Dominios que se dan por buenos tal cual. Los primeros son además los que se sugieren.
const List<String> _conocidos = <String>[
  'gmail.com', 'hotmail.com', 'outlook.com', 'yahoo.com', 'icloud.com', 'live.com', 'msn.com', 'hotmail.es',
  'outlook.es', 'yahoo.es', 'me.com', 'mail.com', 'email.com', 'aol.com', 'ymail.com', 'gmx.com', 'proton.me',
  'protonmail.com',
];

/// Cuántos de [_conocidos] se usan para sugerir (los demás solo evitan sugerencias equivocadas).
const int _sugeribles = 7;

/// Distancia de edición entre [a] y [b], contando como un solo paso dos letras vecinas cambiadas de sitio.
int _distancia(String a, String b) {
  final List<List<int>> d = List<List<int>>.generate(a.length + 1, (int _) => List<int>.filled(b.length + 1, 0));
  for (int i = 0; i <= a.length; i++) {
    d[i][0] = i;
  }
  for (int j = 0; j <= b.length; j++) {
    d[0][j] = j;
  }
  for (int i = 1; i <= a.length; i++) {
    for (int j = 1; j <= b.length; j++) {
      final int costo = a[i - 1] == b[j - 1] ? 0 : 1;
      int v = d[i - 1][j] + 1;
      if (d[i][j - 1] + 1 < v) v = d[i][j - 1] + 1;
      if (d[i - 1][j - 1] + costo < v) v = d[i - 1][j - 1] + costo;
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] && d[i - 2][j - 2] + 1 < v) {
        v = d[i - 2][j - 2] + 1;
      }
      d[i][j] = v;
    }
  }
  return d[a.length][b.length];
}

/// El correo corregido si el dominio de [correo] parece mal escrito («ana@gmial.com» → «ana@gmail.com»);
/// nulo si está bien, si no se parece a ninguno o si todavía no está completo.
String? sugerirCorreo(String correo) {
  final String c = correo.trim();
  final int arroba = c.lastIndexOf('@');
  if (arroba < 1 || c.contains(' ')) return null;
  final String dominio = c.substring(arroba + 1).toLowerCase();
  if (dominio.length < 5 || !dominio.contains('.') || dominio.endsWith('.')) return null;
  if (_conocidos.contains(dominio)) return null;
  String? mejor;
  int menor = 99;
  for (int i = 0; i < _sugeribles; i++) {
    final String k = _conocidos[i];
    final int dist = _distancia(dominio, k);
    // Dominios cortos (live.com, msn.com): solo una letra de diferencia.
    final int tope = k.length >= 9 ? 2 : 1;
    if (dist <= tope && dist < menor) {
      menor = dist;
      mejor = k;
    }
  }
  return mejor == null ? null : '${c.substring(0, arroba)}@$mejor';
}
