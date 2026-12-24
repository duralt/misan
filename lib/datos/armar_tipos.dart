import '../datos.dart';
import '../idioma.dart';

// ---------- Cuadrar el cupo (sugerencias) ----------

/// Formas de completar lo que queda del cupo: cada una es una lista de grupos
/// (personas, números cada una), de mayor a menor. Hasta 3, sin repetir.
List<List<(int, int)>> sugerenciasCupo(int quedan, int tope, [int escala = 1]) {
  if (quedan <= 0 || tope <= 0) return <List<(int, int)>>[];
  final List<List<(int, int)>> candidatas = <List<(int, int)>>[];
  final int tamano = quedan < tope ? quedan : tope;
  // 1. Uniformes.
  for (int s = tamano; s >= 2; s--) {
    if (quedan % s == 0) candidatas.add(<(int, int)>[(quedan ~/ s, s)]);
  }
  // 2. Voraz: todos con el tope y uno con lo que sobra.
  final int q = quedan ~/ tope;
  final int r = quedan % tope;
  if (q > 0 && r > 0) candidatas.add(<(int, int)>[(q, tope), (1, r)]);
  // 3. Parejo en k personas y 4. en k + 1.
  final int k = (quedan + tope - 1) ~/ tope;
  for (final int personas in <int>[k, k + 1]) {
    if (personas > quedan) continue;
    final int base = quedan ~/ personas;
    final int extra = quedan % personas;
    candidatas.add(<(int, int)>[
      if (extra > 0) (extra, base + 1),
      if (personas - extra > 0) (personas - extra, base),
    ]);
  }
  final List<List<(int, int)>> unicas = <List<(int, int)>>[];
  final Set<String> vistas = <String>{};
  for (final List<(int, int)> c in candidatas) {
    // Con medios, nadie lleva 1½ ni 2½: cada grupo es de medio número o de enteros.
    if (c.any(((int, int) g) => !cantidadValida(g.$2, escala))) continue;
    if (vistas.add(textoSugerencia(c))) unicas.add(c);
    if (unicas.length == 3) break;
  }
  return unicas;
}

/// «4 personas de 5» («1 persona de 5») con un grupo; «2 de 5 y 1 de 3» con dos. Con [escala] 2 las
/// cantidades van en medios: «1 persona de 1½», «1 de 1 y 1 de medio».
String textoSugerencia(List<(int, int)> grupos, [int escala = 1]) {
  String cant(int u) => escala == 2 && u == 1 ? tr('medio') : cantidadSola(u, escala);
  if (grupos.length == 1) {
    final (int personas, int numeros) = grupos.first;
    return tr('{personas} {v1} de {cant}', {'personas': personas, 'v1': personas == 1 ? tr('persona') : tr('personas'), 'cant': cant(numeros)});
  }
  return grupos.map(((int, int) g) => tr('{v1} de {cant}', {'v1': g.$1, 'cant': cant(g.$2)})).join(tr(' y '));
}

/// Cómo van las fechas con [asignados] números: «8 llenas · a la 9.ª le faltan 3 · 1 vacía».
String resumenFilas(int asignados, int porFecha, int fechas) {
  if (porFecha <= 0 || fechas <= 0) return '';
  if (asignados <= 0) return tr('Las {fechas} vacías', {'fechas': fechas});
  if (asignados >= porFecha * fechas) return tr('Las {fechas} llenas', {'fechas': fechas});
  final int llenas = asignados ~/ porFecha;
  final int resto = asignados % porFecha;
  final int vacias = fechas - llenas - (resto > 0 ? 1 : 0);
  return <String>[
    if (llenas > 0) '$llenas ${llenas == 1 ? tr('llena') : tr('llenas')}',
    if (resto > 0) tr('a la {v1}.ª le faltan {v2}', {'v1': llenas + 1, 'v2': porFecha - resto}),
    if (vacias > 0) '$vacias ${vacias == 1 ? tr('vacía') : tr('vacías')}',
  ].join(' · ');
}

// ---------- Cómo se escriben las cantidades (0.12) ----------

/// La parte entera y si lleva medio de [unidades] (con [escala] 2, cada unidad es medio número).
(int, bool) _partesDe(int unidades, int escala) =>
    escala == 2 ? (unidades ~/ 2, unidades.isOdd) : (unidades, false);

/// «1», «1½», «2» (y «½»): el número solo, sin la palabra.
String cantidadSola(int unidades, [int escala = 1]) {
  final (int e, bool medio) = _partesDe(unidades, escala);
  if (!medio) return '$e';
  return e == 0 ? '½' : '$e½';
}

/// Lo mismo que [cantidadSola]: la forma corta para líneas compactas, contadores y casillas.
String cantidadCorta(int unidades, [int escala = 1]) => cantidadSola(unidades, escala);

/// «medio número», «1 número», «1½ números», «2 números».
/// «1 fecha», «2 fechas»: [n] con la palabra en singular o plural.
String contar(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

String cantidadTexto(int unidades, [int escala = 1]) {
  final (int e, bool medio) = _partesDe(unidades, escala);
  if (medio && e == 0) return tr('medio número');
  if (!medio && e == 1) return tr('1 número');
  return tr('{cantidadSola} números', {'cantidadSola': cantidadSola(unidades, escala)});
}

/// Lo que dice el aviso cuando una cantidad no es medio ni entera.
String get textoMediosOEnteros => tr(mediosOEnterosEnEspanol);

/// Lo mismo sin traducir, para [ErrorDeServidor] (que traduce al mostrar).
const String mediosOEnterosEnEspanol = 'Los números van de medio o enteros: ½, 1, 2, 3…'; // idiomas: clave

/// Una persona lleva medio número o números enteros (½, 1, 2, 3…), nunca 1½ ni 2½. Con
/// [escala] 2 (todo en mitades) eso es 1 unidad, o un número par de unidades.
bool cantidadValida(int unidades, [int escala = 1]) =>
    unidades >= 0 && (escala != 2 || unidades <= 1 || unidades.isEven);

/// Si [unidades] no es válida (1½, 2½…), la cantidad válida de abajo; si lo es, la misma.
int ajustarCantidad(int unidades, [int escala = 1]) =>
    cantidadValida(unidades, escala) ? unidades : unidades - 1;

/// El siguiente paso de un control de cantidad: ½ → 1 → 2 → 3… (con escala 2, de 1 a 2 y
/// luego de 2 en 2 mitades). Con escala 1, de 1 en 1.
int siguienteCantidad(int unidades, [int escala = 1]) {
  if (escala != 2) return unidades + 1;
  if (unidades <= 0) return 1;
  if (unidades == 1) return 2;
  return ajustarCantidad(unidades, 2) + 2;
}

/// El paso de abajo: 3 → 2 → 1 → ½ (con escala 2, de 2 en 2 mitades, de 2 a 1).
int anteriorCantidad(int unidades, [int escala = 1]) {
  if (escala != 2) return unidades - 1;
  if (unidades <= 1) return 0;
  if (unidades == 2) return 1;
  // 3 (1½, que no vale) baja a 2; de 4 en adelante, de 2 en 2.
  return unidades.isOdd ? unidades - 1 : unidades - 2;
}

/// Para lector de pantalla: «medio», «uno y medio», «dos», «2 y medio».
String cantidadParaLector(int unidades, [int escala = 1]) {
  final (int e, bool medio) = _partesDe(unidades, escala);
  if (!medio) return '$e';
  if (e == 0) return tr('medio');
  return e == 1 ? tr('uno y medio') : tr('{e} y medio', {'e': e});
}

// ---------- Armar el san (0.10): números y fechas a mano ----------

/// Cada cosa que puede faltar para terminar de armar un san (ver [Armado.razonesConTipo]).
enum TipoRazon { cantidad, tope, fechaPasada, porRepartir, sinFecha, fechaIncompleta, porAceptar, telefonos }

/// Una persona del san que se arma: su contacto. Puede tener más de un puesto.
class PersonaArmada {
  const PersonaArmada(this.id, this.miembro, {this.excepcion = false, this.sinApp = false, this.filaId});

  /// Conectado: la fila de esa persona en el servidor (con enlace o ya aceptada); nulo si todavía no existe allá.
  final String? filaId;

  final String id;
  final Miembro miembro;

  /// Verdadero si quien organiza le dejó llevar más del máximo por persona («Con excepción»).
  final bool excepcion;

  /// «La llevo yo»: no usa la app; quien organiza anota por ella.
  final bool sinApp;

  String get nombre => miembro.nombre;

  /// Puede ir vacío.
  String get telefono => miembro.telefono;

  PersonaArmada copiar({Miembro? miembro, bool? excepcion, bool? sinApp, String? filaId}) => PersonaArmada(
      id, miembro ?? this.miembro,
      excepcion: excepcion ?? this.excepcion, sinApp: sinApp ?? this.sinApp, filaId: filaId ?? this.filaId);
}

/// Un puesto: una persona cobrando [numeros] en la fecha número [fecha] (posición en
/// [Armado.fechas], desde 0), o sin fecha todavía si [fecha] es nulo.
class Puesto {
  const Puesto(this.personaId, this.numeros, [this.fecha, this.pedido = false, this.eligio = false]);

  final String personaId;
  final int numeros;
  final int? fecha;

  /// Verdadero si quien organiza le puso ese turno a mano («Turno pedido»); quien llega por
  /// «Acomodar» no lo lleva.
  final bool pedido;

  /// Verdadero si la persona eligió esta fecha por el enlace y quien organiza la aceptó
  /// («Eligió este turno»). No es lo mismo que [pedido].
  final bool eligio;

  /// «Eligió este turno» y «Turno pedido» nunca van juntas: si quien organiza mueve a mano a
  /// alguien que había elegido, queda «Turno pedido».
  Puesto copiar({int? numeros, int? fecha, bool sinFecha = false, bool? pedido}) {
    final bool nuevoPedido = sinFecha ? false : (pedido ?? this.pedido);
    return Puesto(personaId, numeros ?? this.numeros, sinFecha ? null : (fecha ?? this.fecha),
        nuevoPedido, sinFecha || nuevoPedido ? false : eligio);
  }
}

/// Lo que alguien pidió por el enlace y quien organiza todavía no aceptó. Mientras tanto aparta
/// [cantidad] (en las unidades del [Armado]) en [fecha], o en el total si [fecha] es nulo
/// («que se lo rifen»).
class PedidoEleccion {
  const PedidoEleccion(this.id, this.miembro, this.cantidad, [this.fecha]);

  final String id;
  final Miembro miembro;
  final int cantidad;
  final int? fecha;

  String get nombre => miembro.nombre;
  String get telefono => miembro.telefono;
}

/// Lo que se puede elegir por el enlace de un san ajeno: hasta cuándo y, de las fechas abiertas
/// (posición en [SanNuevo.fechas]), cuántas unidades caben todavía en cada una.
class EleccionAbierta {
  const EleccionAbierta({
    required this.hasta,
    required this.caben,
    this.porAceptar = const <PedidoEleccion>[],
  });

  /// La elección tal como la ve quien recibe el enlace, calculada del armado de quien organiza:
  /// las fechas abiertas con lo que cabe en cada una y los pedidos que todavía no aceptó.
  /// Nula si la elección no está abierta.
  static EleccionAbierta? deArmado(Armado a) {
    final DateTime? hasta = a.eligenHasta;
    if (hasta == null) return null;
    return EleccionAbierta(
      hasta: hasta,
      caben: <int, int>{
        for (final int f in a.abiertas)
          if (f >= 0 && f < a.fechas.length && a.faltanEn(f) > 0) f: a.faltanEn(f),
      },
      porAceptar: a.porAceptar,
    );
  }

  /// Los pedidos que quien organiza todavía no aceptó: apartan su lugar.
  final List<PedidoEleccion> porAceptar;

  /// Lo apartado por esos pedidos (en las unidades del san): no cuenta como lo que queda. No es
  /// [SanNuevo.apartados], que son los números que quien organiza le apartó a una persona.
  int get apartadosPorPedidos => apartadoDe(porAceptar);

  final DateTime hasta;
  final Map<int, int> caben;
}

/// Cuántas unidades apartan los [pedidos] que quien organiza todavía no aceptó.
int apartadoDe(Iterable<PedidoEleccion> pedidos) =>
    pedidos.fold(0, (int a, PedidoEleccion p) => a + p.cantidad);

/// Lo que pidió quien recibió el enlace: cuántas unidades y qué fecha (nula: «que me lo rifen»).
class PedidoPropio {
  const PedidoPropio(this.unidades, this.fecha, {this.aceptado = false, this.puesto});

  final int unidades;
  final int? fecha;

  /// Verdadero cuando quien organiza lo aceptó.
  final bool aceptado;

  /// El puesto real que quedó al aceptarlo (nulo mientras no lo aceptan).
  final PuestoPropio? puesto;
}

/// La fecha en que quedó quien pidió, y si fue por sorteo o por lo que pidió.
class PuestoPropio {
  const PuestoPropio(this.fecha, {required this.porSorteo});

  /// Posición en las fechas del san.
  final int fecha;
  final bool porSorteo;
}

/// Lo que dejó «Cerrar la elección»: si cerró, a cuántas personas sorteó y el acomodo.
class CierreEleccion {
  const CierreEleccion(this.armado, this.cerro, this.pendientes, this.sorteadas, this.acomodo);

  final Armado armado;
  final bool cerro;

  /// Pedidos por aceptar que impidieron cerrar.
  final int pendientes;

  /// Personas que no tenían turno y salieron en el sorteo.
  final int sorteadas;
  final ResultadoAcomodo? acomodo;
}

/// Lo que dejó el acomodo: el armado nuevo, a cuántos turnos colocó y a quiénes no les cupo.
/// Quien lleva más números de los que cobra una fecha va en turnos de [Armado.porFecha] (0.33.0).
class ResultadoAcomodo {
  const ResultadoAcomodo(this.armado, this.colocados, this.sinLugar,
      {this.semilla = '', this.agotado = false, this.movidos = const <PersonaArmada>[]});

  final Armado armado;

  /// Cuántos puestos sin fecha quedaron con fecha.
  final int colocados;

  /// Quienes se quedaron sin fecha porque sus números no caben juntos en ninguna.
  final List<PersonaArmada> sinLugar;

  /// Quienes ya tenían fecha (sin «Turno pedido» ni «Eligió este turno») y se movieron para abrir sitio.
  final List<PersonaArmada> movidos;

  /// La clave con la que se sorteó a quienes no pidieron fecha.
  final String semilla;

  /// Verdadero si se acabó el tope de pasos antes de terminar la búsqueda.
  final bool agotado;
}

/// Lo que dice el aviso cuando la misma persona sale en dos filas de la lista (0.33.0).
String get textoUnaFila => tr('Pon una sola fila con todos sus números.');

/// Lo que se dice antes de crear un san desde Excel donde alguien lleva más números de los que cobra una fecha:
/// «Ana Pérez y Pedro Rosario llevan 2 números: cada uno cobra en 2 fechas. Respetamos la fecha del Excel y MiSan
/// pone la otra; puedes moverla en Armar.» [numeros] y [turnos] son los de cada persona nombrada en [nombres].
String textoExcelVarios(List<String> nombres, List<int> numeros, List<int> turnos) {
  if (nombres.isEmpty) return '';
  final String quienes = nombres.length == 1
      ? nombres.first
      : nombres.length == 2
          ? tr('{nombres} y {nombres2}', {'nombres': nombres[0], 'nombres2': nombres[1]})
          : nombres.length == 3
              ? tr('{nombres}, {nombres2} y {nombres3}', {'nombres': nombres[0], 'nombres2': nombres[1], 'nombres3': nombres[2]})
              : tr('{nombres}, {nombres2} y {v1} más', {'nombres': nombres[0], 'nombres2': nombres[1], 'v1': nombres.length - 2});
  final bool iguales = numeros.every((int n) => n == numeros.first) && turnos.every((int t) => t == turnos.first);
  final String cuerpo = nombres.length == 1
      ? tr('lleva {numeros} números: cobra en {turnos} fechas.', {'numeros': numeros.first, 'turnos': turnos.first})
      : iguales
          ? tr('llevan {numeros} números: cada uno cobra en {turnos} fechas.', {'numeros': numeros.first, 'turnos': turnos.first})
          : tr('llevan varios números: cada uno cobra en varias fechas.');
  return tr('{quienes} {cuerpo} Respetamos la fecha del Excel y MiSan pone la otra; puedes moverla en Armar.', {'quienes': quienes, 'cuerpo': cuerpo});
}

/// «el 17 dic», «el 17 dic y el 17 mar», «el 17 dic, el 17 ene y el 17 mar».
String frasePuestos(List<DateTime> fechas) {
  final List<String> p = <String>[for (final DateTime f in fechas) tr('el {diaMes}', {'diaMes': diaMes(f)})];
  if (p.isEmpty) return '';
  if (p.length == 1) return p.first;
  return tr('{p} y {p2}', {'p': p.sublist(0, p.length - 1).join(', '), 'p2': p.last});
}

/// «Una persona no puede llevar más números de los que se cobran en una fecha (10).»
String textoTopePorFecha(int porFecha, int escala) => porFecha == 1 && escala == 1
    ? tr('En este san cada persona lleva 1 número.')
    : tr('Una persona no puede llevar más números de los que se cobran en una fecha ({cantidadSola}).', {'cantidadSola': cantidadSola(porFecha, escala)});

/// El cambio de una sola persona que abre sitio: [quien] pasa de la fecha [desde] a la fecha
/// [hasta] y [paraQuien] cabe completa en [fechaParaQuien].
class CambioPropuesto {
  const CambioPropuesto(this.quien, this.desde, this.hasta, this.paraQuien, this.fechaParaQuien);

  final String quien;
  final int desde;
  final int hasta;
  final String paraQuien;
  final int fechaParaQuien;
}

/// Cuenta de pasos de la búsqueda: si se pasa del tope se trata como «no hay forma».
