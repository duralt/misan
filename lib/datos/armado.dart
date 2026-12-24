part of '../datos.dart';

/* tr() llega por las importaciones de ../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../idioma.dart';
*/

class _Pasos {
  _Pasos(this.tope);

  final int tope;
  int usados = 0;

  bool get agotado => usados > tope;
}

DateTime _soloDia(DateTime d) => DateTime(d.year, d.month, d.day);

/// «24 dic» de una fecha.
String diaMes(DateTime d) => fechaSinDia(d);

/// El san «por números» que la organizadora arma a mano. Inmutable: cada cambio es un [Armado] nuevo,
/// así «Deshacer» es volver al anterior.
class Armado {
  const Armado({
    required this.fechas,
    required this.personas,
    required this.puestos,
    required this.cupo,
    required this.porFecha,
    required this.tope,
    required this.cuota,
    this.escala = 1,
    this.abiertas = const <int>{},
    this.eligenHasta,
    this.porAceptar = const <PedidoEleccion>[],
    this.marcas = const <String, String>{},
    this.gananciaPct = 0,
    this.organizaId,
  });

  /// Porcentaje de cada entrega que gana quien organiza, y quién es (a esa persona no se le descuenta).
  final int gananciaPct;
  final String? organizaId;

  /// Marcas sobre personas (por id): [marcaCambiado] si quien organiza le movió el turno y falta
  /// avisarle; [marcaPartida] la ponía la 0.32 a quien traía en dos fechas (ya no se usa: se ignora).
  final Map<String, String> marcas;

  static const String marcaCambiado = 'cambiado'; // idiomas: no
  static const String marcaPartida = 'partida'; // idiomas: no

  /// Las fechas (posiciones) que la gente puede elegir por el enlace.
  final Set<int> abiertas;

  /// El último día para elegir; nulo si la elección no está abierta.
  final DateTime? eligenHasta;

  /// Los pedidos que llegaron por el enlace y quien organiza todavía no aceptó. Apartan su lugar.
  final List<PedidoEleccion> porAceptar;

  bool get eleccionAbierta => eligenHasta != null;

  /// Lo apartado por pedidos en la fecha [f] (en unidades).
  int apartadoEn(int f) => porAceptar
      .where((PedidoEleccion p) => p.fecha == f)
      .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);

  /// Lo apartado por pedidos que no eligieron fecha.
  int get apartadoSinFecha => porAceptar
      .where((PedidoEleccion p) => p.fecha == null)
      .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);

  int get apartadoTotal => apartadoDe(porAceptar);

  /// Cuántas fechas abiertas hay con espacio para [cantidad]: las que se pueden elegir.
  List<int> fechasElegibles(int cantidad) => !eleccionAbierta
      ? <int>[]
      : <int>[
          for (final int f in (abiertas.toList()..sort()))
            if (f >= 0 && f < fechas.length && faltanEn(f) >= cantidad) f,
        ];

  /// Si la fecha [fecha] está abierta y le caben [cantidad].
  bool cabeParaElegir(int fecha, int cantidad) =>
      eleccionAbierta && abiertas.contains(fecha) && cabeEn(fecha, cantidad);

  /// Abre la elección (o cambia las fechas abiertas y el último día).
  Armado abrirEleccion(Set<int> fechasAbiertas, DateTime hasta) =>
      _con(abiertas: <int>{...fechasAbiertas}, eligenHasta: hasta);

  /// Agrega un pedido que aparta su lugar; igual si no cabe (cantidad de más o fecha cerrada o llena).
  Armado conPedido(PedidoEleccion pedido) {
    if (!eleccionAbierta || pedido.cantidad <= 0 || pedido.cantidad > sinDueno) return this;
    final int? f = pedido.fecha;
    if (f != null && !cabeParaElegir(f, pedido.cantidad)) return this;
    return _con(porAceptar: <PedidoEleccion>[...porAceptar, pedido]);
  }

  String _idPedido() {
    int mayor = 0;
    for (final PedidoEleccion p in porAceptar) {
      final int? n = int.tryParse(p.id.substring(1));
      if (n != null && n > mayor) mayor = n;
    }
    return 'e${mayor + 1}';
  }

  /// El id que le toca al próximo pedido.
  String get idPedidoNuevo => _idPedido();

  /// Acepta el pedido [id]: pasa a ser una persona más. Con fecha elegida queda en esa fecha con
  /// «Eligió este turno»; sin fecha entra en «Sin turno todavía».
  /// Si el pedido sigue siendo posible: sin fecha siempre; con fecha, mientras esa fecha siga
  /// abierta y tenga sitio. Si no, hay que aceptarlo sin fecha o decirle que no.
  bool pedidoVigente(PedidoEleccion p) {
    final int? f = p.fecha;
    if (f == null) return true;
    return abiertas.contains(f) && f >= 0 && f < fechas.length && porFecha - ocupadosEn(f) - apartadoEn(f) >= 0;
  }

  /// Con [sinFecha] se acepta sin la fecha que pidió (entra en «Sin turno todavía»).
  Armado aceptarPedido(String id, {bool sinFecha = false}) {
    final int i = porAceptar.indexWhere((PedidoEleccion p) => p.id == id);
    if (i < 0) return this;
    final PedidoEleccion pedido = porAceptar[i];
    // Vuelve a comprobar: si su fecha ya no se puede, no acepta (salvo sin fecha).
    if (!sinFecha && !pedidoVigente(pedido)) return this;
    final PedidoEleccion p = sinFecha ? PedidoEleccion(pedido.id, pedido.miembro, pedido.cantidad) : pedido;
    final String nuevo = _idNuevo();
    return _con(
      personas: <PersonaArmada>[...personas, PersonaArmada(nuevo, p.miembro)],
      puestos: <Puesto>[
        ...puestos,
        Puesto(nuevo, p.cantidad, p.fecha, false, p.fecha != null),
      ],
      porAceptar: <PedidoEleccion>[
        for (final PedidoEleccion q in porAceptar)
          if (q.id != id) q,
      ],
    );
  }

  /// Rechaza el pedido [id]: se libera lo apartado.
  Armado rechazarPedido(String id) => _con(porAceptar: <PedidoEleccion>[
        for (final PedidoEleccion q in porAceptar)
          if (q.id != id) q,
      ]);

  /// Cierra la elección: con pedidos por aceptar no cierra. Si cierra, la elección queda sin abrir
  /// y corre [acomodar] para quienes no tienen turno.
  CierreEleccion cerrarEleccion({String semilla = 'AAAA-AAAA'}) {
    if (porAceptar.isNotEmpty) return CierreEleccion(this, false, porAceptar.length, 0, null);
    final Armado base = _con(sinEleccion: true);
    final int antes = base.personasSinFecha;
    final ResultadoAcomodo r = base.acomodar(semilla: semilla);
    return CierreEleccion(r.armado, true, 0, antes - r.armado.personasSinFecha, r);
  }

  /// Cuántas unidades tiene un número: 1 normalmente; 2 si el san admite medio número (todas las
  /// cantidades de aquí, `cupo`, `porFecha`, `tope` y `numeros` de cada puesto, van en esas
  /// unidades, así las sumas son siempre exactas).
  final int escala;

  final List<DateTime> fechas;
  final List<PersonaArmada> personas;
  final List<Puesto> puestos;
  final int cupo;
  final int porFecha;
  final int tope;

  /// El valor del número por fecha.
  final int cuota;

  PersonaArmada persona(String id) => personas.firstWhere((PersonaArmada p) => p.id == id);

  int numerosDe(String personaId) => puestos
      .where((Puesto p) => p.personaId == personaId)
      .fold(0, (int a, Puesto p) => a + p.numeros);

  int ocupadosEn(int fecha) => puestos
      .where((Puesto p) => p.fecha == fecha)
      .fold(0, (int a, Puesto p) => a + p.numeros);

  /// Lo que falta en la fecha; nunca negativo (una fecha pasada de números da 0).
  int faltanEn(int fecha) {
    final int f = porFecha - ocupadosEn(fecha) - apartadoEn(fecha);
    return f < 0 ? 0 : f;
  }

  /// La primera fecha con más números de los que le tocan, o nulo.
  int? get fechaPasada {
    for (int i = 0; i < fechas.length; i++) {
      if (ocupadosEn(i) > porFecha) return i;
    }
    return null;
  }

  /// Los números que todavía no tienen dueño.
  int get sinDueno => cupo - puestos.fold<int>(0, (int a, Puesto p) => a + p.numeros) - apartadoTotal;

  int get fechasCompletas => <int>[
        for (int i = 0; i < fechas.length; i++)
          if (faltanEn(i) == 0) i,
      ].length;

  bool cabeEn(int fecha, int numeros) => numeros >= 0 && numeros <= faltanEn(fecha);

  List<Puesto> get sinFecha => <Puesto>[
        for (final Puesto p in puestos)
          if (p.fecha == null) p,
      ];

  /// Quienes llevan una cantidad que no es medio ni entera (por ejemplo 1½): hay que corregirlos.
  List<PersonaArmada> get personasConCantidadMala => <PersonaArmada>[
        for (final PersonaArmada p in personas)
          if (!cantidadValida(numerosDe(p.id), escala)) p,
      ];

  /// Quienes llevan más números que el máximo por persona del san ([tope]), sin «Con excepción».
  /// (0.33.0: ya no se compara con lo que cobra una fecha: quien lleva más cobra en varias fechas.)
  List<PersonaArmada> get personasPasadasDelTope => <PersonaArmada>[
        for (final PersonaArmada p in personas)
          if (numerosDe(p.id) > tope && !p.excepcion) p,
      ];

  /// Los números de [personaId] que todavía no tienen fecha (su puesto pendiente).
  int pendientesDe(String personaId) => puestos
      .where((Puesto p) => p.personaId == personaId && p.fecha == null)
      .fold(0, (int a, Puesto p) => a + p.numeros);

  /// Las fechas (índices, en orden) en las que cobra [personaId].
  List<int> fechasDe(String personaId) => <int>{
        for (final Puesto p in puestos)
          if (p.personaId == personaId && p.fecha != null) p.fecha!,
      }.toList()
        ..sort();

  /// Los turnos en que se parten [n] números: de [porFecha] en [porFecha], el último con el resto.
  List<int> trozosDe(int n) {
    if (porFecha <= 0 || n <= porFecha) return <int>[if (n > 0) n];
    return <int>[
      for (int r = n; r > 0; r -= porFecha) r > porFecha ? porFecha : r,
    ];
  }

  /// Si [personaId] tiene números sin fecha y no hay dónde ponerlos: cada turno pendiente (de
  /// [porFecha] en [porFecha]) necesita una fecha distinta con sitio para él. Con un solo turno es
  /// lo de siempre: «no cabe completo en ninguna fecha».
  bool noCabeCompleto(String personaId) {
    final int n = pendientesDe(personaId);
    if (n <= 0) return false;
    final List<int> trozos = trozosDe(n)..sort((int a, int b) => b.compareTo(a));
    final List<int> libres = <int>[for (int f = 0; f < fechas.length; f++) faltanEn(f)]
      ..sort((int a, int b) => b.compareTo(a));
    for (int i = 0; i < trozos.length; i++) {
      if (i >= libres.length || libres[i] < trozos[i]) return true;
    }
    return false;
  }

  /// «Quedan 2 puestos el dom 28 feb, 1 el lun 12 abr y 2 el mié 28 abr.»; nulo si no queda ninguno.
  String? get lineaPuestosLibres {
    final List<int> con = <int>[
      for (int f = 0; f < fechas.length; f++)
        if (faltanEn(f) > 0) f,
    ];
    if (con.isEmpty) return null;
    String uno(int f, bool primero) =>
        tr('{cantidadSola} {v1}el {fechaCorta}', {'cantidadSola': cantidadSola(faltanEn(f), escala), 'v1': primero ? '${faltanEn(f) <= escala ? tr('puesto') : tr('puestos')} ' : '', 'fechaCorta': fechaCorta(fechas[f])});
    final List<String> partes = <String>[
      for (int k = 0; k < con.length; k++) uno(con[k], k == 0),
    ];
    final String lista = partes.length == 1
        ? partes.first
        : tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
    final bool singular = con.length == 1 && faltanEn(con.first) <= escala;
    return '${singular ? tr('Queda') : tr('Quedan')} $lista.';
  }

  /// Las cantidades (de mayor a menor, menos de lo que lleva hoy) con las que [personaId] cabe
  /// completa en alguna fecha: «2» y «1» si la fecha con más sitio tiene 2.
  List<int> cantidadesQueCaben(String personaId) {
    final int n = numerosDe(personaId);
    int libre = 0;
    for (int f = 0; f < fechas.length; f++) {
      if (faltanEn(f) > libre) libre = faltanEn(f);
    }
    final List<int> r = <int>[];
    for (int c = (libre < n - 1 ? libre : n - 1); c >= 1; c--) {
      if (cantidadValida(c, escala)) r.add(c);
    }
    return r;
  }

  /// El cambio más pequeño (una sola persona) con el que [personaId] cabe completa: alguien que
  /// pidió su turno pasa a otra fecha y deja sitio. Se prueba a cada persona con «Turno pedido»
  /// en cada otra fecha, de la que lleva menos números a la que lleva más. Nulo si no hay.
  CambioPropuesto? cambioMasPequeno(String personaId) {
    final int n = numerosDe(personaId);
    final List<Puesto> candidatos = <Puesto>[
      for (final Puesto p in puestos)
        if (p.personaId != personaId && p.fecha != null && p.pedido && !p.eligio) p,
    ]..sort((Puesto a, Puesto b) {
        final int c = a.numeros.compareTo(b.numeros);
        return c != 0 ? c : a.fecha!.compareTo(b.fecha!);
      });
    for (final Puesto q in candidatos) {
      for (int destino = 0; destino < fechas.length; destino++) {
        if (destino == q.fecha || !cabeEn(destino, q.numeros)) continue;
        // Sitio que queda en la fecha que deja, sin lo que ocupa quien se mueve.
        final int libreAhi = faltanEn(q.fecha!) + q.numeros;
        if (libreAhi >= n) {
          return CambioPropuesto(q.personaId, q.fecha!, destino, personaId, q.fecha!);
        }
      }
    }
    return null;
  }

  /// Mueve a [personaId] (con todo lo que lleva) a la fecha [aFecha]: queda con «Turno
  /// cambiado · avísale» hasta que quien organiza toque «Ya le avisé».
  Armado moverPersona(String personaId, int aFecha) {
    final int i = puestos.indexWhere((Puesto p) => p.personaId == personaId && p.fecha != null);
    if (i < 0) return this;
    return _con(
      puestos: <Puesto>[
        for (int k = 0; k < puestos.length; k++)
          k == i ? puestos[k].copiar(fecha: aFecha, pedido: true) : puestos[k],
      ],
      marcas: <String, String>{...marcas, personaId: marcaCambiado},
    );
  }

  /// La fecha (índice) en la que cobra [personaId], o nulo si no tiene.
  int? fechaDe(String personaId) {
    for (final Puesto p in puestos) {
      if (p.personaId == personaId && p.fecha != null) return p.fecha;
    }
    return null;
  }

  /// El mismo armado sin la elección abierta (como queda al cerrarla, antes del sorteo).
  Armado get sinEleccionAbierta => _con(sinEleccion: true);

  /// Las personas que entran al sorteo de este armado: las que llevan números y no tienen fecha.
  int get personasPorSortear => personasSinFecha;

  /// Las personas que pidieron o eligieron su turno (no entran al sorteo).
  int get personasConTurnoPedido => puestos
      .where((Puesto p) => p.fecha != null && (p.pedido || p.eligio))
      .map((Puesto p) => p.personaId)
      .toSet()
      .length;

  /// Pone a [personaId] (sin fecha) completa en [fecha], sin «Turno pedido». Con [numeros] pasa solo
  /// esa cantidad de sus pendientes a [fecha] («Otra fecha» de quien lleva varios turnos); si ya cobraba
  /// ahí, se juntan. Con [pedido] el turno queda como «Turno pedido».
  Armado colocar(String personaId, int fecha, {int? numeros, bool pedido = false}) {
    final int i = puestos.indexWhere((Puesto p) => p.personaId == personaId && p.fecha == null);
    if (i < 0) return this;
    final Puesto pend = puestos[i];
    final bool yaCobraAhi = puestos.any((Puesto p) => p.personaId == personaId && p.fecha == fecha);
    if (numeros == null && !pedido && !yaCobraAhi) {
      return _con(puestos: <Puesto>[
        for (int k = 0; k < puestos.length; k++) k == i ? puestos[k].copiar(fecha: fecha) : puestos[k],
      ]);
    }
    final int pasa = numeros == null || numeros > pend.numeros ? pend.numeros : numeros;
    if (pasa <= 0) return this;
    final int queda = pend.numeros - pasa;
    final List<Puesto> nuevos = <Puesto>[];
    for (int k = 0; k < puestos.length; k++) {
      final Puesto p = puestos[k];
      if (k == i) {
        if (!yaCobraAhi) nuevos.add(Puesto(personaId, pasa, fecha, pedido));
        if (queda > 0) nuevos.add(Puesto(personaId, queda));
      } else if (p.personaId == personaId && p.fecha == fecha) {
        nuevos.add(p.copiar(numeros: p.numeros + pasa, pedido: p.pedido || pedido));
      } else {
        nuevos.add(p);
      }
    }
    return _con(puestos: nuevos);
  }

  /// Cambia el TOTAL de números de [personaId] («Números» de su hoja). Lo que sube va a sus números sin
  /// fecha; lo que baja sale primero de los sin fecha y después de su turno más lejano.
  Armado cambiarTotal(String personaId, int total) {
    final int ahora = numerosDe(personaId);
    if (total == ahora || total < 0) return this;
    if (total > ahora) {
      final int i = puestos.indexWhere((Puesto p) => p.personaId == personaId && p.fecha == null);
      if (i >= 0) {
        return _con(puestos: <Puesto>[
          for (int k = 0; k < puestos.length; k++)
            k == i ? puestos[k].copiar(numeros: puestos[k].numeros + total - ahora) : puestos[k],
        ]);
      }
      return _con(puestos: <Puesto>[...puestos, Puesto(personaId, total - ahora)]);
    }
    int quitar = ahora - total;
    final List<Puesto> l = List<Puesto>.of(puestos);
    final List<int> orden = <int>[
      for (int k = 0; k < l.length; k++)
        if (l[k].personaId == personaId) k,
    ]..sort((int a, int b) => (l[b].fecha ?? 1 << 20).compareTo(l[a].fecha ?? 1 << 20));
    final Set<int> fuera = <int>{};
    for (final int k in orden) {
      if (quitar == 0) break;
      final int q = l[k].numeros <= quitar ? l[k].numeros : quitar;
      quitar -= q;
      if (q == l[k].numeros) {
        fuera.add(k);
      } else {
        l[k] = l[k].copiar(numeros: l[k].numeros - q);
      }
    }
    return _con(puestos: <Puesto>[
      for (int k = 0; k < l.length; k++)
        if (!fuera.contains(k)) l[k],
    ]);
  }

  /// Hace el cambio de una sola persona: [CambioPropuesto.quien] se mueve y quien no cabía entra.
  Armado aplicarCambio(CambioPropuesto c) =>
      moverPersona(c.quien, c.hasta).colocar(c.paraQuien, c.fechaParaQuien);

  /// Quita la marca de [personaId] (ya le avisó, o ya quedó en una fecha).
  Armado sinMarca(String personaId) =>
      marcas.containsKey(personaId)
          ? _con(marcas: <String, String>{
              for (final MapEntry<String, String> e in marcas.entries)
                if (e.key != personaId) e.key: e.value,
            })
          : this;

  /// Lo que dice la fila de quien no tiene fecha: «No cabe completo» si no hay dónde ponerle lo suyo.
  /// (0.33.0: quien lleva varios turnos ya no se junta en uno: cobra en varias fechas.)
  String? notaSinFecha(String personaId) {
    if (noCabeCompleto(personaId)) return tr('No cabe completo');
    return null;
  }

  /// Cuántas personas están sin fecha (una persona cuenta una vez).
  int get personasSinFecha => sinFecha.map((Puesto p) => p.personaId).toSet().length;

  /// El valor de cobrar un número: cuota × fechas.
  int get cobroPorNumero => cuota * fechas.length;

  /// Nada sin dueño, nadie sin fecha y todas las fechas completas.
  bool get cuadra =>
      sinDueno == 0 &&
      personasConCantidadMala.isEmpty &&
      personasPasadasDelTope.isEmpty &&
      porAceptar.isEmpty &&
      sinFecha.isEmpty &&
      fechasCompletas == fechas.length &&
      fechaPasada == null;

  /// Lo que falta para poder seguir, en el orden: números, personas sin fecha, la primera fecha incompleta.
  String? get razonPendiente {
    final List<String> r = razones;
    return r.isEmpty ? null : '${r.first}.';
  }

  /// Todo lo que falta, en orden de importancia y sin punto final: una fecha pasada, números
  /// por repartir, personas sin fecha, la primera fecha incompleta y teléfonos.
  List<String> get razones => <String>[for (final (TipoRazon _, String t) in razonesConTipo) t];

  /// Lo mismo que [razones], cada una con su tipo: quien necesita una sola clase la busca por el tipo, no por el texto.
  List<(TipoRazon, String)> get razonesConTipo {
    final List<(TipoRazon, String)> r = <(TipoRazon, String)>[];
    for (final PersonaArmada m in personasConCantidadMala) {
      r.add((TipoRazon.cantidad, tr('{corto} lleva {cantidadTexto}. {textoMediosOEnteros}', {'corto': m.miembro.corto, 'cantidadTexto': cantidadTexto(numerosDe(m.id), escala), 'textoMediosOEnteros': textoMediosOEnteros})));
    }
    for (final PersonaArmada m in personasPasadasDelTope) {
      r.add((TipoRazon.tope, tr('{corto} lleva {cantidadTexto} y el máximo por persona es '
          '{cantidadTexto2}', {'corto': m.miembro.corto, 'cantidadTexto': cantidadTexto(numerosDe(m.id), escala), 'cantidadTexto2': cantidadTexto(tope, escala)})));
    }
    final int? pasada = fechaPasada;
    if (pasada != null) {
      final int sobra = ocupadosEn(pasada) - porFecha;
      r.add((TipoRazon.fechaPasada, tr('La fecha {v1} tiene {cantidadSola} de '
          '{cantidadSola2}: quítale {cantidadSola3}', {'v1': pasada + 1, 'cantidadSola': cantidadSola(ocupadosEn(pasada), escala), 'cantidadSola2': cantidadSola(porFecha, escala), 'cantidadSola3': cantidadSola(sobra, escala)})));
    }
    final int sd = sinDueno;
    if (sd > 0) {
      final bool uno = sd == escala || (escala == 2 && sd == 1);
      r.add((TipoRazon.porRepartir, uno
          ? tr('Falta {cantidadTexto} por repartir', {'cantidadTexto': cantidadTexto(sd, escala)})
          : tr('Faltan {cantidadTexto} por repartir', {'cantidadTexto': cantidadTexto(sd, escala)})));
    }
    final int sin = personasSinFecha;
    if (sin > 0) r.add((TipoRazon.sinFecha, sin == 1 ? tr('Hay 1 persona sin fecha') : tr('Hay {sin} personas sin fecha', {'sin': sin})));
    if (sd == 0 && sin == 0) {
      for (int i = 0; i < fechas.length; i++) {
        if (faltanEn(i) > 0) {
          r.add((TipoRazon.fechaIncompleta, tr('La fecha {v1} tiene {cantidadSola} de '
              '{cantidadSola2}', {'v1': i + 1, 'cantidadSola': cantidadSola(ocupadosEn(i), escala), 'cantidadSola2': cantidadSola(porFecha, escala)})));
          break;
        }
      }
    }
    if (porAceptar.isNotEmpty) {
      final int n = porAceptar.length;
      r.add((TipoRazon.porAceptar, n == 1 ? tr('Hay 1 persona por aceptar') : tr('Hay {n} personas por aceptar', {'n': n})));
    }
    final int tel = sinTelefono;
    if (tel > 0) r.add((TipoRazon.telefonos, tel == 1 ? tr('Falta 1 teléfono') : tr('Faltan {tel} teléfonos', {'tel': tel})));
    return r;
  }

  /// Cuántas personas no tienen teléfono: se puede armar sin él, pero no terminar.
  int get sinTelefono => modoReal
      ? 0 // conectado: el teléfono ya no se exige (la persona entra con su enlace)
      : personas
      .where((PersonaArmada p) => p.telefono.trim().isEmpty && !p.sinApp && p.id != organizaId)
      .length;

  /// Lo que se cobra en una fecha (todos los números de la fecha × lo que cobra cada uno).
  int get repartePorFecha => cuota * cupo ~/ escala;

  /// Lo que cobran [unidades] en total (exacto: con medios, la cuota es par).
  int montoDe(int unidades) => unidades * cobroPorNumero ~/ escala;

  /// Lo que paga por fecha quien lleva [unidades] (exacto: con medios, la cuota es par).
  int cuotaDeUnidades(int unidades) => unidades * cuota ~/ escala;

  /// «Le llegan RD$45,000 (menos su cuota de esa fecha).»: lo que de verdad le llega a la
  /// persona en cada fecha donde cobra; nulo si todavía no tiene fecha.
  String? lineaLleganDe(String personaId, {required Moneda moneda}) {
    final int cuotaPropia = cuotaDeUnidades(numerosDe(personaId));
    int neto(int numeros) {
      final int bruto = montoDe(numeros);
      final int ganancia = personaId == organizaId ? 0 : bruto * gananciaPct ~/ 100;
      return bruto - cuotaPropia - ganancia;
    }

    final List<Puesto> suyos = <Puesto>[
      for (final Puesto p in puestos)
        if (p.personaId == personaId && p.fecha != null) p,
    ]..sort((Puesto x, Puesto y) => x.fecha!.compareTo(y.fecha!));
    if (suyos.isEmpty) return null;
    if (suyos.length == 1) {
      return tr('Le llegan {dinero} (menos su cuota{v1} de esa fecha).', {'dinero': moneda.escribe(neto(suyos.first.numeros)), 'v1': gananciaPct > 0 && personaId != organizaId ? tr(' y la comisión') : ''});
    }
    final List<String> partes = <String>[
      for (final Puesto p in suyos)
        tr('el {diaMes} {dinero}', {'diaMes': diaMes(fechas[p.fecha!]), 'dinero': moneda.escribe(neto(p.numeros))}),
    ];
    return tr('Le llegan {partes} (menos su cuota de cada fecha).', {'partes': partes.join(', ')});
  }

  /// Quién cobra en una fecha, cada persona una sola vez.
  List<Puesto> puestosEn(int fecha) => <Puesto>[
        for (final Puesto p in puestos)
          if (p.fecha == fecha) p,
      ];

  Armado _con({
    List<DateTime>? fechas,
    List<PersonaArmada>? personas,
    List<Puesto>? puestos,
    Set<int>? abiertas,
    DateTime? eligenHasta,
    bool sinEleccion = false,
    List<PedidoEleccion>? porAceptar,
    Map<String, String>? marcas,
  }) =>
      Armado(
        marcas: marcas ?? this.marcas,
        gananciaPct: gananciaPct,
        organizaId: organizaId,
        fechas: fechas ?? this.fechas,
        personas: personas ?? this.personas,
        puestos: puestos ?? this.puestos,
        cupo: cupo,
        porFecha: porFecha,
        tope: tope,
        cuota: cuota,
        escala: escala,
        abiertas: sinEleccion ? const <int>{} : (abiertas ?? this.abiertas),
        eligenHasta: sinEleccion ? null : (eligenHasta ?? this.eligenHasta),
        porAceptar: porAceptar ?? this.porAceptar,
      );

  /// 0.34.0: las mismas personas con estas [nuevas] fechas (las de un san a la medida); misma cantidad.
  Armado conFechas(List<DateTime> nuevas) =>
      nuevas.length == fechas.length ? _con(fechas: <DateTime>[for (final DateTime d in nuevas) _soloDia(d)]) : this;

  /// Con una fecha más ([fecha]) y [porFecha] lugares más en el cupo (para que quepa más gente).
  Armado conOtraFecha(DateTime fecha) => Armado(
        marcas: marcas,
        gananciaPct: gananciaPct,
        organizaId: organizaId,
        fechas: <DateTime>[...fechas, fecha],
        personas: personas,
        puestos: puestos,
        cupo: cupo + porFecha,
        porFecha: porFecha,
        tope: tope,
        cuota: cuota,
        escala: escala,
        abiertas: abiertas,
        eligenHasta: eligenHasta,
        porAceptar: porAceptar,
      );

  String _idNuevo() {
    int mayor = 0;
    for (final PersonaArmada p in personas) {
      final int? n = int.tryParse(p.id.substring(1));
      if (n != null && n > mayor) mayor = n;
    }
    return 'p${mayor + 1}';
  }

  /// Agrega a [miembro] con [numeros] en la fecha [fecha] (o sin fecha) y devuelve el armado nuevo.
  /// [id] queda en la persona nueva.
  (Armado, String) agregar(Miembro miembro, int numeros,
      {int? fecha, bool sinApp = false, String? filaId}) {
    final String id = _idNuevo();
    return (
      _con(
        personas: <PersonaArmada>[...personas, PersonaArmada(id, miembro, sinApp: sinApp, filaId: filaId)],
        puestos: <Puesto>[...puestos, Puesto(id, numeros, fecha, fecha != null)],
      ),
      id,
    );
  }

  /// Cambia lo que llevó la persona [id] (miembro editado).
  Armado conPersona(PersonaArmada nueva) => _con(
        personas: <PersonaArmada>[
          for (final PersonaArmada p in personas) p.id == nueva.id ? nueva : p,
        ],
      );

  /// Cambia el puesto [i]: sus números y su fecha. Si la persona ya cobraba en esa fecha, se juntan.
  /// Un turno con fecha lleva como mucho lo que cobra una fecha; sin fecha puede llevar más (0.33.0:
  /// son sus números pendientes, que se parten en turnos al acomodar).
  Armado cambiarPuesto(int i, {required int numeros, required int? fecha}) {
    if (fecha != null && numeros > porFecha) {
      throw ArgumentError(textoTopePorFecha(porFecha, escala));
    }
    final Puesto viejo = puestos[i];
    final List<Puesto> otros = <Puesto>[
      for (int k = 0; k < puestos.length; k++)
        if (k != i) puestos[k],
    ];
    final int pos =
        otros.indexWhere((Puesto p) => p.personaId == viejo.personaId && p.fecha == fecha);
    if (pos >= 0) {
      otros[pos] = otros[pos].copiar(numeros: otros[pos].numeros + numeros, pedido: true);
      return _con(puestos: otros);
    }
    return _con(puestos: <Puesto>[
      for (int k = 0; k < puestos.length; k++)
        k == i
            ? (viejo.eligio && fecha == viejo.fecha
                ? Puesto(viejo.personaId, numeros, fecha, false, true)
                : Puesto(viejo.personaId, numeros, fecha, fecha != null))
            : puestos[k],
    ]);
  }

  /// Quita a la persona [id] del san (todos sus puestos).
  Armado quitar(String id) => _con(
        personas: <PersonaArmada>[
          for (final PersonaArmada p in personas)
            if (p.id != id) p,
        ],
        puestos: <Puesto>[
          for (final Puesto p in puestos)
            if (p.personaId != id) p,
        ],
      );

  /// Cambia de fecha el turno [i] de una persona que lleva varios (0.33.0): a otra fecha (si ya cobraba
  /// ahí, se juntan) o, con [fecha] nula, de vuelta a sus números sin fecha.
  Armado moverTurno(int i, int? fecha) {
    final Puesto p = puestos[i];
    if (fecha != null) return cambiarPuesto(i, numeros: p.numeros, fecha: fecha);
    if (p.fecha == null) return this;
    final List<Puesto> otros = <Puesto>[
      for (int k = 0; k < puestos.length; k++)
        if (k != i) puestos[k],
    ];
    final int pend = otros.indexWhere((Puesto q) => q.personaId == p.personaId && q.fecha == null);
    if (pend >= 0) {
      otros[pend] = Puesto(p.personaId, otros[pend].numeros + p.numeros);
    } else {
      otros.insert(i, Puesto(p.personaId, p.numeros));
    }
    return _con(puestos: otros);
  }

  /// Deja a la persona [id] sin números (sigue en la lista): para ponerle otros con [cambiarTotal].
  Armado quitarPuestos(String id) => _con(puestos: <Puesto>[
        for (final Puesto p in puestos)
          if (p.personaId != id) p,
      ]);

  /// La fecha [i] pasa a ser [nueva] (ya validada con [problemaDeFecha]).
  Armado cambiarFecha(int i, DateTime nueva) => _con(fechas: <DateTime>[
        for (int k = 0; k < fechas.length; k++) k == i ? _soloDia(nueva) : fechas[k],
      ]);

  /// Una fecha tiene que quedar después de la anterior y antes de la siguiente. Nulo si está bien;
  /// si no, el aviso.
  String? problemaDeFecha(int i, DateTime nueva) {
    final DateTime n = _soloDia(nueva);
    final DateTime? antes = i > 0 ? _soloDia(fechas[i - 1]) : null;
    final DateTime? despues = i < fechas.length - 1 ? _soloDia(fechas[i + 1]) : null;
    final bool mal = (antes != null && !n.isAfter(antes)) || (despues != null && !n.isBefore(despues));
    if (!mal) return null;
    if (antes != null && despues != null) {
      return tr('Esa fecha tiene que quedar entre el {diaMes} y el {diaMes2}.', {'diaMes': diaMes(antes), 'diaMes2': diaMes(despues)});
    }
    if (antes != null) return tr('Esa fecha tiene que quedar después del {diaMes}.', {'diaMes': diaMes(antes)});
    return tr('Esa fecha tiene que quedar antes del {diaMes}.', {'diaMes': diaMes(despues!)});
  }

  /// Acomoda a quienes no tienen fecha buscando con vuelta atrás la combinación en que todos caben.
  /// Quienes no pidieron turno se sortean con [semilla] (misma semilla, mismo resultado). Primero no mueve
  /// a nadie; si alguien no cabe, prueba otra vez pudiendo mover a quien ya estaba colocado pero no tiene
  /// «Turno pedido» ni «Eligió este turno», para abrir sitio. Quien lleva hasta lo que cobra una fecha va
  /// entero en una sola (igual que siempre); quien lleva más (0.33.0) va en turnos de [porFecha] (el
  /// último con el resto), cada uno en una fecha distinta salvo que no haya otra opción (entonces se
  /// juntan en un cobro). Lo que no cabe queda sin fecha.
  ResultadoAcomodo acomodar({String semilla = 'AAAA-AAAA', int topePasos = 200000}) {
    final ResultadoAcomodo sin = _acomodar(semilla, topePasos, false);
    if (sin.sinLugar.isEmpty || sin.agotado) return sin;
    final bool hayMovibles =
        puestos.any((Puesto p) => p.fecha != null && !p.pedido && !p.eligio);
    if (!hayMovibles) return sin;
    final ResultadoAcomodo con = _acomodar(semilla, topePasos, true);
    return con.sinLugar.length < sin.sinLugar.length ? con : sin;
  }

  /// [lista] con cada puesto sin fecha de más de [porFecha] partido en turnos (en su mismo lugar).
  List<Puesto> _enTrozos(List<Puesto> lista) => <Puesto>[
        for (final Puesto p in lista)
          if (p.fecha == null && porFecha > 0 && p.numeros > porFecha)
            for (final int t in trozosDe(p.numeros)) Puesto(p.personaId, t)
          else
            p,
      ];

  /// Junta los puestos de la misma persona en la misma fecha (y sus pendientes en uno solo), en el
  /// orden en que aparece el primero de cada grupo.
  static List<Puesto> _fundir(List<Puesto> lista) {
    final Map<String, int> pos = <String, int>{};
    final List<Puesto> r = <Puesto>[];
    for (final Puesto p in lista) {
      final String k = '${p.personaId}|${p.fecha}';
      final int? i = pos[k];
      if (i == null) {
        pos[k] = r.length;
        r.add(p);
        continue;
      }
      final Puesto q = r[i];
      final bool pedido = q.pedido || p.pedido;
      r[i] = Puesto(q.personaId, q.numeros + p.numeros, q.fecha, pedido, !pedido && (q.eligio || p.eligio));
    }
    return r;
  }

  ResultadoAcomodo _acomodar(String semilla, int topePasos, bool mover) {
    final int n = fechas.length;
    final List<Puesto> actual = _enTrozos(puestos);
    final bool huboTrozos = actual.length != puestos.length;
    final int reales = actual.length;
    final List<int> sueltos = <int>[
      for (int k = 0; k < actual.length; k++)
        if (actual[k].fecha == null) k,
    ];
    final List<int> sinFechaOriginal = List<int>.of(sueltos);
    // Con [mover], quienes ya tienen fecha sin «Turno pedido» ni «Eligió este turno» también entran
    // a la búsqueda (prefieren quedarse donde están).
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
      return ResultadoAcomodo(this, 0, const <PersonaArmada>[], semilla: semilla);
    }
    // Los pedidos «que se lo rifen» por aceptar entran a la búsqueda como fantasmas: hay que
    // encontrarles sitio junto con los demás, pero no se colocan. Un puesto apartado nunca se le
    // da a otra persona.
    for (final PedidoEleccion p in porAceptar) {
      if (p.fecha != null) continue;
      sueltos.add(actual.length);
      actual.add(Puesto('~${p.id}', p.cantidad));
    }
    // 0.33.0: quien tiene más de una pieza en la búsqueda, o una pieza y además un turno fijo, no debe
    // repetir fecha. Sin nadie así (todo san de antes), la búsqueda es exactamente la de siempre.
    final Map<String, int> piezas = <String, int>{};
    for (final int k in sueltos) {
      piezas[actual[k].personaId] = (piezas[actual[k].personaId] ?? 0) + 1;
    }
    final Map<String, Set<int>> fijas = <String, Set<int>>{};
    for (int k = 0; k < reales; k++) {
      final Puesto q = actual[k];
      if (q.fecha != null && !movibles.containsKey(k) && piezas.containsKey(q.personaId)) {
        (fijas[q.personaId] ??= <int>{}).add(q.fecha!);
      }
    }
    final Set<int> atadas = <int>{
      for (final int k in sueltos)
        if (!actual[k].personaId.startsWith('~') &&
            ((piezas[actual[k].personaId] ?? 0) > 1 || fijas.containsKey(actual[k].personaId)))
          k,
    };
    final bool hayAtadas = atadas.isNotEmpty;
    sueltos.sort((int a, int b) {
      final int c = actual[a].personaId.compareTo(actual[b].personaId);
      return c != 0 ? c : a.compareTo(b);
    });
    final _Xorshift32 r = _Xorshift32(semillaDeClave(semilla));
    void barajar(List<int> l) {
      for (int i = l.length - 1; i > 0; i--) {
        final int j = r.siguiente() % (i + 1);
        final int x = l[i];
        l[i] = l[j];
        l[j] = x;
      }
    }

    // El orden de la semilla y, para cada uno, un orden de fechas propio.
    final List<int> barajado = List<int>.of(sueltos);
    barajar(barajado);
    final Map<int, int> rango = <int, int>{
      for (int i = 0; i < barajado.length; i++) barajado[i]: i,
    };
    // Cada quien lleva su propio orden de fechas, sacado de la semilla.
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
    // Todos van en el orden del sorteo.
    final List<int> orden = List<int>.of(barajado);
    final List<int> libresIni = <int>[for (int i = 0; i < n; i++) faltanEn(i)];
    for (final MapEntry<int, int> e in movibles.entries) {
      libresIni[e.value] += actual[e.key].numeros;
    }
    final _Pasos pasos = _Pasos(topePasos);

    /// La primera combinación (en orden de preferencia) donde todos [items] caben, o nulo. Con [estricto],
    /// dos piezas de la misma persona no van en la misma fecha (ni donde ya tiene un turno fijo).
    Map<int, int>? buscar(List<int> lista, {bool estricto = true}) {
      // Los más grandes primero y, a igual tamaño, por el orden del sorteo. Quienes llevan lo mismo
      // son intercambiables: se exige que sus fechas no bajen, para no probar lo mismo en otro orden
      // (salvo las piezas atadas a una persona: esas no son intercambiables).
      final List<int> items = List<int>.of(lista)
        ..sort((int a, int b) {
          final int c = actual[b].numeros.compareTo(actual[a].numeros);
          return c != 0 ? c : rango[a]!.compareTo(rango[b]!);
        });
      final List<int> libres = List<int>.of(libresIni);
      final List<int> restante = List<int>.filled(items.length + 1, 0);
      final List<int> minimo = List<int>.filled(items.length + 1, 1 << 30);
      for (int i = items.length - 1; i >= 0; i--) {
        restante[i] = restante[i + 1] + actual[items[i]].numeros;
        minimo[i] = actual[items[i]].numeros < minimo[i + 1] ? actual[items[i]].numeros : minimo[i + 1];
      }
      int espacio = libres.fold(0, (int a, int x) => a + x);
      final List<int> elegida = List<int>.filled(items.length, -1);
      final Map<String, List<int>> usadas = <String, List<int>>{};
      bool ir(int i) {
        if (i == items.length) return true;
        if (++pasos.usados > pasos.tope) return false;
        // Lo que queda en un hueco más chico que el menor de los que faltan no sirve para nada.
        int perdido = 0;
        for (final int x in libres) {
          if (x < minimo[i]) perdido += x;
        }
        if (restante[i] > espacio - perdido) return false;
        final int k = items[i];
        final int num = actual[k].numeros;
        final bool atada = hayAtadas && atadas.contains(k);
        final bool igual = i > 0 &&
            actual[items[i - 1]].numeros == num &&
            !(hayAtadas && (atada || atadas.contains(items[i - 1])));
        final String quien = actual[k].personaId;
        for (final int f in preferencia[k]!) {
          if (libres[f] < num) continue;
          if (igual && f < elegida[i - 1]) continue;
          if (atada && estricto && ((fijas[quien]?.contains(f) ?? false) || (usadas[quien]?.contains(f) ?? false))) {
            continue;
          }
          libres[f] -= num;
          espacio -= num;
          elegida[i] = f;
          if (atada) (usadas[quien] ??= <int>[]).add(f);
          if (ir(i + 1)) return true;
          if (atada) usadas[quien]!.removeLast();
          libres[f] += num;
          espacio += num;
          if (pasos.agotado) return false;
        }
        return false;
      }

      if (!ir(0)) return null;
      return <int, int>{for (int i = 0; i < items.length; i++) items[i]: elegida[i]};
    }

    /// Primero sin repetir fecha; si no hay forma y hay piezas atadas, permitiéndolo (se juntan).
    Map<int, int>? buscarAmbas(List<int> lista) {
      final Map<int, int>? a = buscar(lista);
      if (a != null || !hayAtadas || pasos.agotado) return a;
      return buscar(lista, estricto: false);
    }

    Map<int, int>? solucion = buscarAmbas(orden);
    if (solucion == null && !pasos.agotado) {
      // Se deja fuera a los menos posibles: primero a quienes llevan más números.
      // Los fantasmas (pedidos apartados) nunca se dejan fuera.
      final List<int> exclusion = <int>[
        for (final int k in orden)
          if (k < reales && actual[k].fecha == null) k,
      ]..sort((int a, int b) {
          final int c = actual[b].numeros.compareTo(actual[a].numeros);
          return c != 0 ? c : rango[a]!.compareTo(rango[b]!);
        });
      for (int m = 1; m <= exclusion.length && !pasos.agotado; m++) {
        final Set<int> fuera = exclusion.take(m).toSet();
        solucion = buscarAmbas(<int>[
          for (final int k in orden)
            if (!fuera.contains(k)) k,
        ]);
        if (solucion != null) break;
      }
    }
    if (solucion != null) {
      // Quienes llevan lo mismo se reparten las fechas encontradas al azar de la semilla (las piezas
      // atadas a una persona se quedan donde las puso la búsqueda).
      final Map<int, List<int>> porTamano = <int, List<int>>{};
      for (final int k in orden) {
        if (solucion.containsKey(k) && !(hayAtadas && atadas.contains(k))) {
          porTamano.putIfAbsent(actual[k].numeros, () => <int>[]).add(k);
        }
      }
      final List<int> tamanos = porTamano.keys.toList()..sort();
      final Map<int, int> mezclada = <int, int>{
        if (hayAtadas)
          for (final MapEntry<int, int> e in solucion.entries)
            if (atadas.contains(e.key)) e.key: e.value,
      };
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
    // Quien quedó fuera entra si todavía le cabe entero (o, sin búsqueda, por primer ajuste).
    // Primero se reserva sitio a los fantasmas, para que nadie ocupe el hueco de un pedido.
    final List<int> ordenFinal = <int>[
      for (final int k in orden)
        if (k >= reales) k,
      for (final int k in orden)
        if (k < reales) k,
    ];
    bool repite(int k, int f) {
      final String quien = actual[k].personaId;
      if (fijas[quien]?.contains(f) ?? false) return true;
      for (final MapEntry<int, int> e in puesta.entries) {
        if (e.key != k && e.value == f && actual[e.key].personaId == quien) return true;
      }
      return false;
    }

    for (final int k in ordenFinal) {
      if (puesta.containsKey(k)) continue;
      final bool atada = hayAtadas && atadas.contains(k);
      for (final bool estricto in atada ? const <bool>[true, false] : const <bool>[false]) {
        for (final int f in preferencia[k]!) {
          if (quedan[f] >= actual[k].numeros && !(estricto && repite(k, f))) {
            quedan[f] -= actual[k].numeros;
            puesta[k] = f;
            break;
          }
        }
        if (puesta.containsKey(k)) break;
      }
    }
    final int colocados =
        puesta.keys.where((int k) => k < reales && actual[k].fecha == null).length;
    final List<PersonaArmada> movidos = <PersonaArmada>[];
    for (final MapEntry<int, int> e in puesta.entries) {
      if (e.key >= reales) continue;
      final int? antes = movibles[e.key];
      if (antes != null && antes != e.value) {
        final PersonaArmada p = persona(actual[e.key].personaId);
        if (!movidos.contains(p)) movidos.add(p);
      }
      actual[e.key] = actual[e.key].copiar(fecha: e.value);
    }
    final List<PersonaArmada> sinLugar = <PersonaArmada>[];
    for (final int k in ordenFinal) {
      if (puesta.containsKey(k) || k >= reales || movibles.containsKey(k)) continue;
      final PersonaArmada p = persona(actual[k].personaId);
      if (!sinLugar.contains(p)) sinLugar.add(p);
    }
    final List<Puesto> finales = actual.take(reales).toList();
    return ResultadoAcomodo(_con(puestos: huboTrozos || hayAtadas ? _fundir(finales) : finales), colocados, sinLugar,
        semilla: semilla, agotado: pasos.agotado, movidos: movidos);
  }
}
