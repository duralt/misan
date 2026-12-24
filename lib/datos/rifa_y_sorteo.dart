part of '../datos.dart';

/* tr() llega por las importaciones de ../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../idioma.dart';
*/

// ---------- Se rifa en cada entrega ----------

String _dos(int n) => n < 10 ? '0$n' : '$n';

/// Sufijo de 4 caracteres para la clave de una rifa, con `Random.secure()` (sin 0, O, 1 ni I).
String generarSufijo() {
  final Random r = Random.secure();
  return String.fromCharCodes(<int>[
    for (int i = 0; i < 4; i++) _letrasClave.codeUnitAt(r.nextInt(_letrasClave.length)),
  ]);
}

/// Un boleto de la bolsa: uno por cada número que lleva la persona (n de 1 a sus números).
class Boleto {
  const Boleto(this.miembro, this.n);
  final Miembro miembro;
  final int n;

  @override
  bool operator ==(Object otro) => otro is Boleto && otro.miembro == miembro && otro.n == n;

  @override
  int get hashCode => Object.hash(miembro.nombre, n);
}

/// Una rifa ya hecha. No se borra ni se repite: no hay deshacer.
class Rifa {
  const Rifa({
    required this.fecha,
    required this.salieron,
    required this.clave,
    this.conPapelito = false,
    this.anotadaPor,
  });

  final DateTime fecha;
  final List<Boleto> salieron;

  /// Clave de la rifa con la app; vacía si fue con papelito.
  final String clave;
  final bool conPapelito;
  final Miembro? anotadaPor;
}

/// Todos los boletos de un san: uno por cada número de cada participante.
List<Boleto> boletosDe(San san) => <Boleto>[
      for (final Participacion p in san.participaciones)
        for (int n = 1; n <= p.numeros; n++) Boleto(p.miembro, n),
    ];

/// Los boletos que todavía no han salido en las [hechas].
List<Boleto> bolsa(San san, List<Rifa> hechas) {
  final Set<Boleto> salidos = <Boleto>{for (final Rifa r in hechas) ...r.salieron};
  return <Boleto>[for (final Boleto b in boletosDe(san)) if (!salidos.contains(b)) b];
}

/// Saca [cuantos] boletos distintos de la [bolsa]. Misma clave y misma bolsa dan el mismo
/// resultado en cualquier plataforma, sin importar el orden en que venga la bolsa:
/// antes de rifar se ordena por nombre y luego por número.
List<Boleto> rifarEntrega({
  required List<Boleto> bolsa,
  required int cuantos,
  required String clave,
}) {
  final List<Boleto> lista = List<Boleto>.of(bolsa)
    ..sort((Boleto a, Boleto b) {
      final int c = a.miembro.nombre.compareTo(b.miembro.nombre);
      return c != 0 ? c : a.n.compareTo(b.n);
    });
  final int k = cuantos < lista.length ? cuantos : lista.length;
  final _Xorshift32 r = _Xorshift32(semillaDeClave(clave));
  for (int i = 0; i < k; i++) {
    final int j = i + r.siguiente() % (lista.length - i);
    final Boleto t = lista[i];
    lista[i] = lista[j];
    lista[j] = t;
  }
  return lista.sublist(0, k < 0 ? 0 : k);
}

/// Los que cobran en una fecha de rifa, como números por persona.
List<Cobro> cobranDe(List<Boleto> salieron) {
  final List<Cobro> r = <Cobro>[];
  for (final Boleto b in salieron) {
    final int i = r.indexWhere((Cobro c) => c.miembro == b.miembro);
    if (i < 0) {
      r.add(Cobro(b.miembro, 1));
    } else {
      r[i] = Cobro(b.miembro, r[i].numeros + 1);
    }
  }
  return r;
}

/// Rifa al reunir el dinero, antes de rifar: cada quien le transfiere su cuota completa a
/// la organizadora (ella no se transfiere a sí misma).
List<Transferencia> pagosAlReunir(San san) => <Transferencia>[
      for (final Participacion p in san.participaciones)
        if (p.miembro != san.organizadora)
          Transferencia(p.miembro, san.organizadora, san.cuotaDe(p.miembro)),
    ];

/// Rifa al reunir el dinero, después de rifar: la organizadora le entrega a cada ganador su
/// cobro completo (el ganador ya pagó su cuota). Si gana ella, no hay entrega.
List<Transferencia> entregasDeRifa(San san, List<Boleto> salieron) => <Transferencia>[
      for (final Cobro c in cobranDe(salieron))
        if (c.miembro != san.organizadora)
          Transferencia(san.organizadora, c.miembro, san.cobroDeUnidades(c.numeros)),
    ];

/// Rifa unos días antes: el plan de siempre, con los ganadores como los que cobran.
List<Transferencia> pagosDiasAntes(San san, List<Boleto> salieron) =>
    planDePagos(san: san, cobranEsaFecha: cobranDe(salieron), todosVia: PagoVia.directo);

const String _letrasClave = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Clave de sorteo de 8 caracteres con formato XXXX-XXXX (sin O, I, 0 ni 1).
String generarClave() {
  final Random r = Random();
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < 8; i++) {
    if (i == 4) b.write('-');
    b.write(_letrasClave[r.nextInt(_letrasClave.length)]);
  }
  return b.toString();
}

/// FNV-1a de 32 bits sobre los bytes UTF-8 de la clave. Sin `hashCode`.
/// Solo usa enteros de 32 bits y productos menores de 2^53: da lo mismo en Android y en la web.
int semillaDeClave(String clave) {
  int h = 0x811C9DC5;
  for (final int u in utf8.encode(clave)) {
    h = (h ^ u) & 0xFFFFFFFF;
    // h * 16777619 = (h << 24) + h * 403, porque 16777619 = 2^24 + 403.
    // Solo cuentan los 8 bits bajos de h en el corrimiento (módulo 2^32), así no hay números grandes.
    h = ((((h & 0xFF) << 24)) + h * 403) & 0xFFFFFFFF;
  }
  return h;
}

/// Generador xorshift32 propio: no depende de `Random`, que cambia entre plataformas.
class _Xorshift32 {
  _Xorshift32(int semilla) : _x = semilla == 0 ? 0x9E3779B9 : semilla & 0xFFFFFFFF;

  int _x;

  int siguiente() {
    int x = _x;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    x &= 0xFFFFFFFF;
    _x = x;
    return x;
  }
}

/// Lo que sale de volver a hacer un sorteo (0.15.8).
class RepeticionSorteo {
  const RepeticionSorteo(this.total, this.igual, this.movidos);

  /// Personas que entraron al sorteo.
  final int total;

  /// De ellas, las que salen en la misma fecha que hoy.
  final int igual;

  /// Nombres de quienes hoy están en otra fecha (o sin fecha).
  final List<String> movidos;

  /// Sin nadie que comparar nunca es «Sale igual».
  bool get saleIgual => total > 0 && movidos.isEmpty;

  String get texto => total == 0
      ? tr('No había a quién sortear: no hay nada que comparar.')
      : saleIgual
      ? tr('Sale igual: {igual} de {total} personas en la misma fecha.', {'igual': igual, 'total': total})
      : tr('Ya no sale igual: después del sorteo se movió a {movidos} '
          '{v1} a mano.', {'movidos': movidos.length, 'v1': movidos.length == 1 ? tr('persona') : tr('personas')});
}

/// Repite el sorteo sobre la lista guardada [antes] con la [clave] y lo compara con [actual]
/// (nombre de la persona → índice de su fecha hoy, o nulo si no tiene).
RepeticionSorteo repetirSorteo(Armado antes, String clave, Map<String, int?> actual) {
  final Armado re = antes.acomodar(semilla: clave).armado;
  int total = 0;
  int igual = 0;
  final List<String> movidos = <String>[];
  for (final PersonaArmada p in antes.personas) {
    if (antes.numerosDe(p.id) == 0 || antes.fechaDe(p.id) != null) continue;
    total++;
    final String nombre = p.miembro.nombre;
    if (re.fechaDe(p.id) == actual[nombre]) {
      igual++;
    } else {
      movidos.add(p.miembro.corto);
    }
  }
  return RepeticionSorteo(total, igual, movidos);
}

/// Lo que se guarda de un sorteo para poder repetirlo: la clave y la lista de antes.
class SorteoGuardado {
  const SorteoGuardado(this.clave, this.antes);

  final String clave;
  final Armado antes;
}

/// Mismo nombre + misma clave = mismo orden, en cualquier plataforma.
/// Los nombres se ordenan antes de barajar (Fisher–Yates con xorshift32).
List<String> ordenPorSorteo(List<String> nombres, String clave) {
  final List<String> lista = List<String>.of(nombres)..sort();
  final _Xorshift32 r = _Xorshift32(semillaDeClave(clave));
  for (int i = lista.length - 1; i > 0; i--) {
    final int j = r.siguiente() % (i + 1);
    final String t = lista[i];
    lista[i] = lista[j];
    lista[j] = t;
  }
  return lista;
}
