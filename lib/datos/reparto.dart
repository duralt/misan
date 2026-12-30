/// La regla «un solo pago por persona»: quién le paga a quién en una fecha.
///
/// Espejo exacto de `un_pago` (docs/superpowers/specs/2026-12-30-0460-reparto-referencia.py) y de
/// `public.reparto_un_pago` en la base: si se cambia algo aquí, se cambia en los tres.
library;

/// Cuántos cobradores se prueban como mucho antes de quedarse con el reparto voraz.
const int limiteDeReparto = 5000;

/// Una parte de lo que paga una persona: a qué cobrador (su posición, desde 0) y cuánto.
typedef ParteDeReparto = ({int cobrador, int monto});

/// La regla anterior: los pagadores, en orden, llenan lo que le falta a cada cobrador (a veces parte un pago).
List<List<ParteDeReparto>> _voraz(List<int> deudas, List<int> netos) {
  final List<int> falta = List<int>.of(netos);
  int k = 0;
  final List<List<ParteDeReparto>> plan = <List<ParteDeReparto>>[];
  for (final int d in deudas) {
    int resto = d;
    final List<ParteDeReparto> trozos = <ParteDeReparto>[];
    while (resto > 0 && k < falta.length) {
      final int t = resto < falta[k] ? resto : falta[k];
      trozos.add((cobrador: k, monto: t));
      resto -= t;
      falta[k] -= t;
      if (falta[k] == 0) k++;
    }
    plan.add(trozos);
  }
  return plan;
}

/// Por cada pagador, a quién le paga. [deudas] es lo que debe cada pagador y [netos] lo que le falta a cada
/// cobrador, las dos ya ordenadas (de mayor a menor; los empates por nombre). Cada pagador le paga todo a un
/// solo cobrador siempre que exista un reparto exacto; si no existe, si las sumas no coinciden o la búsqueda
/// pasa de [limiteDeReparto] pasos, sale el voraz.
List<List<ParteDeReparto>> repartoUnPago(List<int> deudas, List<int> netos) {
  final int n = deudas.length;
  final int m = netos.length;
  int suma(List<int> l) => l.fold(0, (int a, int b) => a + b);
  if (n == 0 || m == 0 || suma(deudas) != suma(netos)) return _voraz(deudas, netos);
  final List<int> asignado = List<int>.filled(n, -1);
  final List<int> falta = List<int>.of(netos);
  final List<int> desde = List<int>.filled(n + 1, 0);
  int i = 0;
  int pasos = 0;
  while (i < n) {
    bool puesto = false;
    int j = desde[i];
    // Pagadores iguales: nunca a un cobrador anterior al del gemelo.
    if (i > 0 && deudas[i] == deudas[i - 1] && j < asignado[i - 1]) j = asignado[i - 1];
    while (j < m) {
      pasos++;
      if (pasos > limiteDeReparto) return _voraz(deudas, netos);
      // Un cobrador anterior con lo mismo pendiente ya se probó.
      bool repetido = false;
      for (int x = 0; x < j && !repetido; x++) {
        repetido = falta[x] == falta[j];
      }
      if (falta[j] >= deudas[i] && !repetido) {
        asignado[i] = j;
        falta[j] -= deudas[i];
        desde[i] = j + 1;
        i++;
        desde[i] = 0;
        puesto = true;
        break;
      }
      j++;
    }
    if (!puesto) {
      i--;
      if (i < 0) return _voraz(deudas, netos);
      falta[asignado[i]] += deudas[i];
      asignado[i] = -1;
    }
  }
  return <List<ParteDeReparto>>[
    for (int p = 0; p < n; p++) <ParteDeReparto>[(cobrador: asignado[p], monto: deudas[p])],
  ];
}
