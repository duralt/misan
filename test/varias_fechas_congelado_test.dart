import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show miembroImportado;
import 'package:misan/real/acciones_reales.dart' show datosDeArmar;
import 'package:misan/sin_terminar.dart' show armadoAJson, armadoDeJson;

// 0.33.0 (varias fechas): ANTES de tocar `acomodar` se congela lo que hace hoy con sanes donde nadie está
// partido (cada persona en un solo puesto que cabe en una fecha). La referencia de abajo es una copia fiel del
// `_acomodar` de la 0.32.8: misma semilla y mismo armado → mismo resultado. Estas pruebas no se aflojan.

/// Generador xorshift32 (copia del de `datos.dart`).
class _X {
  _X(int semilla) : _x = semilla == 0 ? 0x9E3779B9 : semilla & 0xFFFFFFFF;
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

class _Ref {
  _Ref(this.puestos, this.colocados, this.sinLugar, this.movidos, this.agotado);
  final List<Puesto> puestos;
  final int colocados;
  final List<String> sinLugar;
  final List<String> movidos;
  final bool agotado;
}

/// Copia de `Armado._acomodar` de la 0.32.8 (sin cambios de lógica).
_Ref _acomodarViejo(Armado a, String semilla, int topePasos, bool mover) {
  final int n = a.fechas.length;
  final List<Puesto> actual = List<Puesto>.of(a.puestos);
  final int reales = actual.length;
  final List<int> sueltos = <int>[
    for (int k = 0; k < actual.length; k++)
      if (actual[k].fecha == null) k,
  ];
  final List<int> sinFechaOriginal = List<int>.of(sueltos);
  final Map<int, int> movibles = <int, int>{};
  if (mover) {
    for (int k = 0; k < actual.length; k++) {
      final Puesto q = actual[k];
      if (q.fecha != null && !q.pedido && !q.eligio) {
        movibles[k] = q.fecha!;
        sueltos.add(k);
      }
    }
  }
  if (sinFechaOriginal.isEmpty || n == 0) {
    return _Ref(a.puestos, 0, const <String>[], const <String>[], false);
  }
  for (final PedidoEleccion p in a.porAceptar) {
    if (p.fecha != null) continue;
    sueltos.add(actual.length);
    actual.add(Puesto('~${p.id}', p.cantidad));
  }
  sueltos.sort((int x, int y) {
    final int c = actual[x].personaId.compareTo(actual[y].personaId);
    return c != 0 ? c : x.compareTo(y);
  });
  final _X r = _X(semillaDeClave(semilla));
  void barajar(List<int> l) {
    for (int i = l.length - 1; i > 0; i--) {
      final int j = r.siguiente() % (i + 1);
      final int x = l[i];
      l[i] = l[j];
      l[j] = x;
    }
  }

  final List<int> barajado = List<int>.of(sueltos);
  barajar(barajado);
  final Map<int, int> rango = <int, int>{for (int i = 0; i < barajado.length; i++) barajado[i]: i};
  final Map<int, List<int>> preferencia = <int, List<int>>{};
  for (final int k in sueltos) {
    final List<int> azar = <int>[for (int i = 0; i < n; i++) i];
    barajar(azar);
    final int? actualF = movibles[k];
    if (actualF != null) {
      azar
        ..remove(actualF)
        ..insert(0, actualF);
    }
    preferencia[k] = azar;
  }
  final List<int> orden = List<int>.of(barajado);
  final List<int> libresIni = <int>[for (int i = 0; i < n; i++) a.faltanEn(i)];
  for (final MapEntry<int, int> e in movibles.entries) {
    libresIni[e.value] += actual[e.key].numeros;
  }
  int usados = 0;
  bool agotado() => usados > topePasos;

  Map<int, int>? buscar(List<int> lista) {
    final List<int> items = List<int>.of(lista)
      ..sort((int x, int y) {
        final int c = actual[y].numeros.compareTo(actual[x].numeros);
        return c != 0 ? c : rango[x]!.compareTo(rango[y]!);
      });
    final List<int> libres = List<int>.of(libresIni);
    final List<int> restante = List<int>.filled(items.length + 1, 0);
    final List<int> minimo = List<int>.filled(items.length + 1, 1 << 30);
    for (int i = items.length - 1; i >= 0; i--) {
      restante[i] = restante[i + 1] + actual[items[i]].numeros;
      minimo[i] = actual[items[i]].numeros < minimo[i + 1] ? actual[items[i]].numeros : minimo[i + 1];
    }
    int espacio = libres.fold(0, (int s, int x) => s + x);
    final List<int> elegida = List<int>.filled(items.length, -1);
    bool ir(int i) {
      if (i == items.length) return true;
      if (++usados > topePasos) return false;
      int perdido = 0;
      for (final int x in libres) {
        if (x < minimo[i]) perdido += x;
      }
      if (restante[i] > espacio - perdido) return false;
      final int num = actual[items[i]].numeros;
      final bool igual = i > 0 && actual[items[i - 1]].numeros == num;
      for (final int f in preferencia[items[i]]!) {
        if (libres[f] < num) continue;
        if (igual && f < elegida[i - 1]) continue;
        libres[f] -= num;
        espacio -= num;
        elegida[i] = f;
        if (ir(i + 1)) return true;
        libres[f] += num;
        espacio += num;
        if (agotado()) return false;
      }
      return false;
    }

    if (!ir(0)) return null;
    return <int, int>{for (int i = 0; i < items.length; i++) items[i]: elegida[i]};
  }

  Map<int, int>? solucion = buscar(orden);
  if (solucion == null && !agotado()) {
    final List<int> exclusion = <int>[
      for (final int k in orden)
        if (k < reales && actual[k].fecha == null) k,
    ]..sort((int x, int y) {
        final int c = actual[y].numeros.compareTo(actual[x].numeros);
        return c != 0 ? c : rango[x]!.compareTo(rango[y]!);
      });
    for (int m = 1; m <= exclusion.length && !agotado(); m++) {
      final Set<int> fuera = exclusion.take(m).toSet();
      solucion = buscar(<int>[
        for (final int k in orden)
          if (!fuera.contains(k)) k,
      ]);
      if (solucion != null) break;
    }
  }
  if (solucion != null) {
    final Map<int, List<int>> porTamano = <int, List<int>>{};
    for (final int k in orden) {
      if (solucion.containsKey(k)) porTamano.putIfAbsent(actual[k].numeros, () => <int>[]).add(k);
    }
    final List<int> tamanos = porTamano.keys.toList()..sort();
    final Map<int, int> mezclada = <int, int>{};
    for (final int tam in tamanos) {
      final List<int> quienes = porTamano[tam]!;
      final List<int> fechasDelGrupo = <int>[for (final int k in quienes) solucion[k]!]..sort();
      barajar(fechasDelGrupo);
      for (int i = 0; i < quienes.length; i++) {
        mezclada[quienes[i]] = fechasDelGrupo[i];
      }
    }
    solucion = mezclada;
  }
  final List<int> quedan = List<int>.of(libresIni);
  final Map<int, int> puesta = <int, int>{};
  if (solucion != null) {
    puesta.addAll(solucion);
    for (final MapEntry<int, int> e in solucion.entries) {
      quedan[e.value] -= actual[e.key].numeros;
    }
  }
  final List<int> ordenFinal = <int>[
    for (final int k in orden)
      if (k >= reales) k,
    for (final int k in orden)
      if (k < reales) k,
  ];
  for (final int k in ordenFinal) {
    if (puesta.containsKey(k)) continue;
    for (final int f in preferencia[k]!) {
      if (quedan[f] >= actual[k].numeros) {
        quedan[f] -= actual[k].numeros;
        puesta[k] = f;
        break;
      }
    }
  }
  final int colocados = puesta.keys.where((int k) => k < reales && actual[k].fecha == null).length;
  final List<String> movidos = <String>[];
  for (final MapEntry<int, int> e in puesta.entries) {
    if (e.key >= reales) continue;
    final int? antes = movibles[e.key];
    if (antes != null && antes != e.value) movidos.add(actual[e.key].personaId);
    actual[e.key] = actual[e.key].copiar(fecha: e.value);
  }
  final List<String> sinLugar = <String>[];
  for (final int k in ordenFinal) {
    if (puesta.containsKey(k) || k >= reales || movibles.containsKey(k)) continue;
    final String p = actual[k].personaId;
    if (!sinLugar.contains(p)) sinLugar.add(p);
  }
  return _Ref(actual.take(reales).toList(), colocados, sinLugar, movidos, usados > topePasos);
}

/// Copia del `acomodar` público de la 0.32.8.
_Ref acomodarViejo(Armado a, {String semilla = 'AAAA-AAAA', int topePasos = 200000}) {
  final _Ref sin = _acomodarViejo(a, semilla, topePasos, false);
  if (sin.sinLugar.isEmpty || sin.agotado) return sin;
  final bool hayMovibles = a.puestos.any((Puesto p) => p.fecha != null && !p.pedido && !p.eligio);
  if (!hayMovibles) return sin;
  final _Ref con = _acomodarViejo(a, semilla, topePasos, true);
  return con.sinLugar.length < sin.sinLugar.length ? con : sin;
}

String huella(List<Puesto> ps) =>
    ps.map((Puesto p) => '${p.personaId}:${p.numeros}@${p.fecha}${p.pedido ? 'P' : ''}${p.eligio ? 'E' : ''}').join(' ');

/// Un armado al azar donde NADIE está partido: cada persona tiene un solo puesto con 1..porFecha números.
Armado armadoAlAzar(int caso) {
  final _X r = _X(caso * 7919 + 13);
  int azar(int hasta) => r.siguiente() % hasta;
  final int n = 2 + azar(7);
  final int porFecha = 1 + azar(4);
  final List<int> libres = List<int>.filled(n, porFecha);
  final List<PersonaArmada> personas = <PersonaArmada>[];
  final List<Puesto> puestos = <Puesto>[];
  int sinDueno = n * porFecha;
  final int gente = 1 + azar(n * porFecha);
  for (int i = 0; i < gente && sinDueno > 0; i++) {
    int num = 1 + azar(porFecha);
    if (num > sinDueno) num = sinDueno;
    final String id = 'p${i + 1}';
    personas.add(PersonaArmada(id, miembroImportado('Persona ${i + 1}', '809-555-0${100 + i}')));
    final int tipo = azar(6);
    int? fecha;
    if (tipo >= 3) {
      final int f = azar(n);
      if (libres[f] >= num) fecha = f;
    }
    if (fecha != null) libres[fecha] -= num;
    sinDueno -= num;
    puestos.add(Puesto(id, num, fecha, fecha != null && tipo == 3, fecha != null && tipo == 4));
  }
  final List<PedidoEleccion> porAceptar = <PedidoEleccion>[
    if (sinDueno > 0 && azar(4) == 0) PedidoEleccion('e1', miembroImportado('Pide Rifa', '809-555-0999'), 1),
  ];
  return Armado(
    fechas: <DateTime>[for (int i = 0; i < n; i++) DateTime(2027, 1 + i, 17)],
    personas: personas,
    puestos: puestos,
    cupo: n * porFecha,
    porFecha: porFecha,
    tope: porFecha,
    cuota: 1000,
    porAceptar: porAceptar,
    eligenHasta: porAceptar.isEmpty ? null : DateTime(2026, 12, 20),
  );
}

void main() {
  group('acomodar congelado (sanes sin personas partidas: misma semilla, mismo resultado)', () {
    test('400 armados al azar con 5 semillas cada uno dan lo mismo que la 0.32.8', () {
      int comparados = 0;
      for (int caso = 0; caso < 400; caso++) {
        final Armado a = armadoAlAzar(caso);
        for (final String semilla in <String>['AAAA-AAAA', 'K7M2-QX9P', 'ALEX-2026', 'ZZZZ-0001', 'R9T4-ALMC']) {
          final _Ref ref = acomodarViejo(a, semilla: semilla);
          final ResultadoAcomodo hoy = a.acomodar(semilla: semilla);
          final String donde = 'caso $caso · $semilla · ${huella(a.puestos)}';
          expect(huella(hoy.armado.puestos), huella(ref.puestos), reason: donde);
          expect(hoy.colocados, ref.colocados, reason: donde);
          expect(hoy.sinLugar.map((PersonaArmada p) => p.id).toList(), ref.sinLugar, reason: donde);
          expect(hoy.movidos.map((PersonaArmada p) => p.id).toList(), ref.movidos, reason: donde);
          expect(hoy.agotado, ref.agotado, reason: donde);
          comparados++;
        }
      }
      expect(comparados, 2000);
    });

    test('con tope de pasos chico (búsqueda agotada) también da lo mismo', () {
      for (int caso = 0; caso < 60; caso++) {
        final Armado a = armadoAlAzar(caso + 1000);
        final _Ref ref = acomodarViejo(a, semilla: 'K7M2-QX9P', topePasos: 3);
        final ResultadoAcomodo hoy = a.acomodar(semilla: 'K7M2-QX9P', topePasos: 3);
        expect(huella(hoy.armado.puestos), huella(ref.puestos), reason: 'caso $caso');
        expect(hoy.agotado, ref.agotado, reason: 'caso $caso');
      }
    });

    test('un caso fijo (porFecha 1, 7 fechas, 7 personas de 1): el resultado de hoy queda escrito', () {
      final Armado a = Armado(
        fechas: <DateTime>[for (int i = 0; i < 7; i++) DateTime(2026, 12 + i, 17)],
        personas: <PersonaArmada>[
          for (int i = 0; i < 7; i++) PersonaArmada('p${i + 1}', miembroImportado('Persona ${i + 1}', null)),
        ],
        puestos: <Puesto>[
          const Puesto('p1', 1, 0, true),
          for (int i = 1; i < 7; i++) Puesto('p${i + 1}', 1),
        ],
        cupo: 7,
        porFecha: 1,
        tope: 1,
        cuota: 1000,
      );
      final ResultadoAcomodo hoy = a.acomodar(semilla: 'K7M2-QX9P');
      expect(huella(hoy.armado.puestos), huella(acomodarViejo(a, semilla: 'K7M2-QX9P').puestos));
      expect(hoy.armado.cuadra, isTrue);
      expect(hoy.armado.fechaDe('p1'), 0);
    });
  });

  group('un san con un cobro por persona sigue igual', () {
    Armado cincoDeUno() => Armado(
          fechas: <DateTime>[for (int i = 0; i < 5; i++) DateTime(2027, 1 + i, 17)],
          personas: <PersonaArmada>[
            PersonaArmada('p1', miembroImportado('Ana Prueba', null)),
            PersonaArmada('p2', miembroImportado('Beto Prueba', '809-555-0102')),
            PersonaArmada('p3', miembroImportado('Ciro Prueba', '809-555-0103')),
            PersonaArmada('p4', miembroImportado('Dora Prueba', '809-555-0104')),
            PersonaArmada('p5', miembroImportado('Eva Prueba', '809-555-0105'), sinApp: true),
          ],
          puestos: const <Puesto>[
            Puesto('p1', 2, 0, true),
            Puesto('p2', 2, 1, true),
            Puesto('p3', 2, 2),
            Puesto('p4', 2, 3),
            Puesto('p5', 2, 4, false, true),
          ],
          cupo: 10,
          porFecha: 2,
          tope: 2,
          cuota: 1000,
          organizaId: 'p1',
        );

    test('cuadra, sin razones, y cada persona cobra en su fecha', () {
      final Armado a = cincoDeUno();
      expect(a.cuadra, isTrue);
      expect(a.razones, isEmpty);
      expect(a.lineaLleganDe('p3', moneda: Moneda.dop), 'Le llegan RD\$8,000 (menos su cuota de esa fecha).');
      for (int i = 0; i < 5; i++) {
        expect(a.puestosEn(i).length, 1);
      }
    });

    test('lo que va a armar_san: un cobro por persona, con su fecha y si fue pedido', () {
      final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) d =
          datosDeArmar(cincoDeUno(), soloPedidos: false);
      expect(d.fechas.length, 5);
      expect(d.fechas.first, <String, Object?>{'n': 1, 'fecha': '2027-01-17'});
      expect(d.gente.length, 5);
      expect(d.gente[0]['yo'], isTrue);
      for (int i = 0; i < 5; i++) {
        final List<Object?> cobros = d.gente[i]['cobros']! as List<Object?>;
        expect(cobros.length, 1, reason: 'persona ${i + 1}');
        expect((cobros.single! as Map<String, Object?>)['n'], i + 1);
        expect((cobros.single! as Map<String, Object?>)['numeros'], 2);
      }
      expect(((d.gente[0]['cobros']! as List<Object?>).single! as Map<String, Object?>)['pedido'], isTrue);
      expect(((d.gente[2]['cobros']! as List<Object?>).single! as Map<String, Object?>)['pedido'], isFalse);
      expect(d.gente[4]['sin_app'], isTrue);
      final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) s =
          datosDeArmar(cincoDeUno(), soloPedidos: true);
      expect((s.gente[2]['cobros']! as List<Object?>), isEmpty);
      expect((s.gente[0]['cobros']! as List<Object?>).length, 1);
    });

    test('el borrador guardado se vuelve a abrir igual (json ida y vuelta)', () {
      final Armado a = cincoDeUno();
      final Armado b = armadoDeJson(armadoAJson(a));
      expect(huella(b.puestos), huella(a.puestos));
      expect(b.cuadra, isTrue);
      expect(b.marcas, isEmpty);
    });

    test('el san guardado vuelve a abrir en Armar con los mismos puestos', () {
      final Armado a = cincoDeUno();
      final San guardado = sanArmado(contabilidad, a);
      final Armado abierto = armadoInicial(guardado);
      final List<String> antes = <String>[
        for (final Puesto p in a.puestos) '${a.persona(p.personaId).nombre}:${p.numeros}@${p.fecha}',
      ];
      final List<String> despues = <String>[
        for (final Puesto p in abierto.puestos) '${abierto.persona(p.personaId).nombre}:${p.numeros}@${p.fecha}',
      ];
      expect(despues, antes);
      expect(abierto.puestos.every((Puesto p) => p.pedido), isTrue);
    });
  });
}
