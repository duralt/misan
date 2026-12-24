part of '../datos.dart';

/* tr() llega por las importaciones de ../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../idioma.dart';
*/

/// Las cuentas de un san «por números» a partir de lo que paga cada número, lo que se reparte en
/// cada fecha y cuántas fechas hay.
class CuentasPorNumeros {
  const CuentasPorNumeros._(this.numeros, this.porFecha, this.cadaNumeroCobra, this.error,
      {this.medios = false, this.cuota = 0, required this.moneda});

  final Moneda moneda;

  /// Si el san admite medio número (entonces [cuota] y lo que cobra cada número son pares).
  final bool medios;

  /// Lo que paga cada número por fecha.
  final int cuota;

  /// Lo que paga medio número por fecha y lo que cobra.
  int get pagaMedio => cuota ~/ 2;
  int get cobraMedio => cadaNumeroCobra ~/ 2;

  /// El cupo: lo que se reparte ÷ lo que paga cada número.
  final int numeros;

  /// Números que cobran en cada fecha.
  final int porFecha;

  /// Lo que cobra cada número: cuota × fechas.
  final int cadaNumeroCobra;

  /// Por qué no cuadra, o nulo (también nulo si faltan datos: [completa] dice cuál es el caso).
  final String? error;

  bool get completa => numeros > 0;

  bool get cuadra => error == null && completa;
}

/// Función pura de la pantalla Nuevo san: [cuota] = lo que paga cada número por fecha;
/// [reparte] = lo que se reparte en cada fecha; [fechas] = cuántas fechas hay.
CuentasPorNumeros cuentasPorNumeros(int cuota, int reparte, int fechas,
    {bool medios = false, required Moneda moneda}) {
  if (cuota <= 0 || reparte <= 0 || fechas <= 0) {
    return CuentasPorNumeros._(0, 0, 0, null, moneda: moneda);
  }
  if (medios && cuota.isOdd) {
    return CuentasPorNumeros._(
        0, 0, 0, tr('Con medio número, lo que paga cada número tiene que ser par.'), moneda: moneda);
  }
  if (medios && (cuota * fechas).isOdd) {
    return CuentasPorNumeros._(
        0, 0, 0, tr('Con medio número, lo que cobra cada número tiene que ser par.'), moneda: moneda);
  }
  if (reparte % cuota != 0) {
    return CuentasPorNumeros._(
        0, 0, 0, tr('{dinero} no da números enteros de {dinero2}.', {'dinero': moneda.escribe(reparte), 'dinero2': moneda.escribe(cuota)}), moneda: moneda);
  }
  final int numeros = reparte ~/ cuota;
  if (numeros % fechas != 0) {
    int? abajo;
    int? arriba;
    for (int d = fechas - 1; d >= 2; d--) {
      if (numeros % d == 0) {
        abajo = d;
        break;
      }
    }
    for (int d = fechas + 1; d <= 60; d++) {
      if (numeros % d == 0) {
        arriba = d;
        break;
      }
    }
    final List<int> prueba = <int>[if (abajo != null) abajo, if (arriba != null) arriba];
    final String sugerencia = prueba.isEmpty
        ? ''
        : tr(' Prueba con {prueba}.', {'prueba': prueba.map((int d) => '$d').join(tr(' o con '))});
    return CuentasPorNumeros._(numeros, 0, 0,
        tr('{numeros} {v1} parejo en {fechas} fechas.{sugerencia}', {'numeros': numeros, 'v1': numeros == 1 ? tr('número no se reparte') : tr('números no se reparten'), 'fechas': fechas, 'sugerencia': sugerencia}), moneda: moneda);
  }
  return CuentasPorNumeros._(numeros, numeros ~/ fechas, cuota * fechas, null,
      medios: medios, cuota: cuota, moneda: moneda);
}

/// «Son 100 números. Cada número cobra RD$10,000. En cada fecha cobran 10 números.»
String fraseDeCuentas(CuentasPorNumeros c) {
  final String son = '${c.numeros} ${c.numeros == 1 ? tr('número') : tr('números')}';
  final String cobran = c.porFecha == 1 ? tr('cobra 1 número') : tr('cobran {porFecha} números', {'porFecha': c.porFecha});
  final String base = tr('Son {son}. Cada número cobra {dinero}. En cada fecha {cobran}.', {'son': son, 'dinero': c.moneda.escribe(c.cadaNumeroCobra), 'cobran': cobran});
  if (!c.medios) return base;
  return tr('{base} Medio número paga {dinero} por fecha y cobra {dinero2}.', {'base': base, 'dinero': c.moneda.escribe(c.pagaMedio), 'dinero2': c.moneda.escribe(c.cobraMedio)});
}

/// Una fila de la tabla del demo: quién, cuántos medios (2 = un número), en qué fecha (posición, o
/// nulo) y si se le puso el turno a mano.
typedef _FilaDemo = (Miembro, int, int?, bool);

const List<_FilaDemo> _demoCooperativa = <_FilaDemo>[
  (Gente.yokasta, 10, 0, false),
  (Gente.ana, 6, 0, false),
  (Gente.ramon, 4, 0, false),
  (Gente.massiel, 10, 1, false),
  (Gente.pedro, 10, 1, false),
  (Gente.wanda, 8, 2, false),
  (Gente.junior, 6, 2, false),
  (Gente.yudelka, 6, 2, false),
  (Gente.franklin, 10, 3, false),
  (Gente.dario, 6, 3, false),
  (Gente.altagracia, 4, 3, false),
  (Gente.rafael, 10, 4, false),
  (Gente.carolina, 10, 4, false),
  (Gente.luis, 4, null, false),
  (Gente.mildred, 8, 5, true),
  (Gente.nena, 8, 5, false),
  (Gente.kelvin, 1, 6, false),
  (GenteConta.lisbeth, 1, 6, true),
  (GenteConta.marisol, 8, 6, false),
  (GenteConta.eddy, 10, 6, false),
  (GenteConta.yaneris, 4, 7, false),
  (GenteConta.wilkin, 6, 7, false),
  (GenteConta.rosaura, 10, 7, false),
  (GenteConta.esmeralda, 4, 8, true),
  (GenteConta.anderson, 10, 8, true),
  (GenteConta.katherine, 6, null, false),
  (GenteConta.domingo, 10, null, false),
];

/// Las 10 fechas del «San de la cooperativa».
final List<DateTime> _fechasCooperativa = <DateTime>[
  DateTime(2026, 12, 17),
  DateTime(2026, 12, 24),
  DateTime(2027, 1, 12),
  DateTime(2027, 1, 28),
  DateTime(2027, 2, 12),
  DateTime(2027, 2, 28),
  DateTime(2027, 3, 12),
  DateTime(2027, 3, 28),
  DateTime(2027, 4, 12),
  DateTime(2027, 4, 28),
];

/// El demo de /armar: 8 de 10 fechas completas, la 9 con 7 de 10, la 10 vacía y dos personas sin
/// fecha. Quedan 5 de 100.
Armado armadoCooperativa() => Armado(
      fechas: _fechasCooperativa,
      personas: <PersonaArmada>[
        for (int i = 0; i < _demoCooperativa.length; i++)
          PersonaArmada(
            'p${i + 1}',
            // Una de las dos personas sin fecha no trae teléfono, para que se vea la marca.
            _demoCooperativa[i].$1 == GenteConta.domingo
                ? miembroConTelefono(_demoCooperativa[i].$1, '')
                : _demoCooperativa[i].$1,
          ),
      ],
      puestos: <Puesto>[
        for (int i = 0; i < _demoCooperativa.length; i++)
          Puesto('p${i + 1}', _demoCooperativa[i].$2, _demoCooperativa[i].$3, _demoCooperativa[i].$4),
      ],
      cupo: 200,
      porFecha: 20,
      tope: 10,
      cuota: 1000,
      escala: 2,
    );

/// Las personas del demo como participaciones, para el [San] `cooperativa`.
final List<Participacion> _gentCooperativa = <Participacion>[
  for (final _FilaDemo f in _demoCooperativa) Participacion(f.$1, f.$2),
];

/// El armado con el que abre /armar para [san]: el demo con la cooperativa; con un san traído de
/// Excel o armado antes, lo que ya tiene puesto; con uno nuevo, vacío.
///
/// Con [sinFechas] es la lista que entra al sorteo: todos con sus números y sin fecha.
Armado armadoInicial(San san, {bool sinFechas = false}) {
  if (san.id == 'cooperativa') return armadoCooperativa();
  final int cupo = san.numeros;
  final int porFecha = san.numerosPorFecha <= 0 ? 1 : san.numerosPorFecha;
  final int nFechas = cupo ~/ porFecha;
  List<DateTime> fechas = san.fechasFijas != null
      ? <DateTime>[...san.fechasFijas!]
      : fechasDePago(san.calendario!, san.primerPago!, nFechas);
  if (fechas.length < nFechas && san.calendario != null && fechas.isNotEmpty) {
    final List<DateTime> mas = fechasDePago(
        san.calendario!, fechas.last.add(const Duration(days: 1)), nFechas - fechas.length);
    fechas = <DateTime>[...fechas, ...mas];
  }
  final List<PersonaArmada> personas = <PersonaArmada>[];
  final List<Puesto> puestos = <Puesto>[];
  final List<List<Cobro>>? cobros = sinFechas ? null : san.cobrosFijos;
  int n = 0;
  final Map<String, int> pidenPorId = <String, int>{};
  for (int pi = 0; pi < san.participaciones.length; pi++) {
    final Participacion p = san.participaciones[pi];
    if (p.numeros <= 0) continue;
    final String id = 'p${++n}';
    final int? pide = sinFechas ? null : san.pedidos[pi];
    if (pide != null) pidenPorId[id] = pide;
    personas.add(PersonaArmada(id, p.miembro,
        excepcion: p.numeros > san.topeNumeros, sinApp: esSinApp(san, p.miembro)));
    int puestoEn = 0;
    if (cobros != null) {
      for (int f = 0; f < cobros.length && f < fechas.length; f++) {
        final int suyos = cobros[f]
            .where((Cobro c) => c.miembro == p.miembro)
            .fold(0, (int a, Cobro c) => a + c.numeros);
        if (suyos > 0) {
          puestos.add(Puesto(id, suyos, f, true));
          puestoEn += suyos;
        }
      }
    }
    if (p.numeros > puestoEn) puestos.add(Puesto(id, p.numeros - puestoEn));
  }
  // Quien pidió «el primero» o «el último» va a esa fecha si le caben sus números.
  if (!sinFechas && san.pedidos.isNotEmpty && fechas.isNotEmpty) {
    final List<int> libres = <int>[for (int f = 0; f < fechas.length; f++) porFecha];
    for (final Puesto s in puestos) {
      if (s.fecha != null && s.fecha! < libres.length) libres[s.fecha!] -= s.numeros;
    }
    for (int i = 0; i < puestos.length; i++) {
      final Puesto s = puestos[i];
      if (s.fecha != null) continue;
      final int? pide = pidenPorId[s.personaId];
      if (pide == null) continue;
      final int f = pide == 0 ? 0 : fechas.length - 1;
      if (libres[f] >= s.numeros) {
        libres[f] -= s.numeros;
        puestos[i] = Puesto(s.personaId, s.numeros, f, true);
      }
    }
  }
  return Armado(
    fechas: fechas,
    personas: personas,
    puestos: puestos,
    cupo: cupo,
    porFecha: porFecha,
    tope: san.topeNumeros,
    cuota: san.valorNumero,
    escala: san.escala,
    gananciaPct: san.gananciaPct,
    organizaId: <String>[
      for (final PersonaArmada p in personas)
        if (p.miembro == san.organizadora) p.id,
    ].firstOrNull,
  );
}

/// Quienes pidieron «el primero» o «el último» al traer la lista y no les cupo en esa fecha:
/// el aviso «A Fulano no le cabe en la fecha que pidió.» de cada uno.
List<String> avisosDePedidos(San san) {
  if (san.pedidos.isEmpty) return const <String>[];
  final Armado a = armadoInicial(san);
  final Map<String, int> piden = <String, int>{};
  int n = 0;
  for (int pi = 0; pi < san.participaciones.length; pi++) {
    if (san.participaciones[pi].numeros <= 0) continue;
    n++;
    if (san.pedidos.containsKey(pi)) piden['p$n'] = pi;
  }
  return <String>[
    for (final PersonaArmada p in a.personas)
      if (piden.containsKey(p.id) && a.puestos.any((Puesto s) => s.personaId == p.id && s.fecha == null))
        tr('A {nombre} no le cabe en la fecha que pidió.', {'nombre': p.nombre}),
  ];
}

/// El san ya armado: la gente con sus números y las fechas y los cobros que armó la organizadora
/// (sin azar). Quien no tiene números no entra.
San sanArmado(San base, Armado a, {String? fechaCuota, String? clave}) {
  final List<Participacion> gente = <Participacion>[
    for (final PersonaArmada p in a.personas)
      if (a.numerosDe(p.id) > 0)
        Participacion(p.miembro, a.numerosDe(p.id), recibeVia: _viaDe(base, p.miembro)),
  ];
  final List<List<Cobro>> cobros = <List<Cobro>>[
    for (int f = 0; f < a.fechas.length; f++)
      <Cobro>[
        for (final Puesto p in a.puestosEn(f)) Cobro(a.persona(p.personaId).miembro, p.numeros),
      ],
  ];
  return San(
    id: base.id,
    nombre: base.nombre,
    rol: base.rol,
    cuota: base.cuota,
    frecuencia: base.frecuencia,
    numeros: base.numeros,
    ganancia: base.ganancia,
    gananciaPct: base.gananciaPct,
    entrega: base.entrega,
    fechaCuota: fechaCuota ?? diaMes(a.fechas.first),
    proximo: base.proximo,
    tuNumero: base.tuNumero,
    administradora: base.administradora,
    turnos: base.turnos,
    cuotas: base.cuotas,
    gracia: base.gracia,
    orden: base.orden,
    ordenFecha: base.ordenFecha,
    ordenPor: base.ordenPor,
    clave: clave ?? base.clave,
    modalidad: base.modalidad,
    pagoVia: base.pagoVia,
    asignaNumeros: base.asignaNumeros,
    valorNumero: base.valorNumero,
    topeNumeros: base.topeNumeros,
    numerosPorFecha: base.numerosPorFecha,
    participaciones: gente,
    calendario: base.calendario,
    primerPago: a.fechas.first,
    cuandoRifa: base.cuandoRifa,
    diasAntesRifa: base.diasAntesRifa,
    fechasFijas: List<DateTime>.of(a.fechas),
    cobrosFijos: cobros,
    escala: base.escala,
    moneda: base.moneda,
  );
}

/// La persona del armado, distinta de [personaId], que ya tiene el teléfono [e164] (se comparan
/// en E.164: «809-555-0101» y «+1 809 555 0101» son el mismo). Nulo si nadie lo tiene.
PersonaArmada? personaConTelefono(Armado a, String personaId, String e164) {
  final String? buscado = leerCelular(e164);
  if (buscado == null) return null;
  for (final PersonaArmada p in a.personas) {
    if (p.id == personaId || p.telefono.trim().isEmpty) continue;
    if ((leerCelular(p.telefono) ?? p.telefono.trim()) == buscado) return p;
  }
  return null;
}

/// El nombre de quien ya tiene el teléfono [e164] en el armado (sin contar a [personaId]), o nulo.
String? telefonoRepetido(Armado a, String personaId, String e164) =>
    personaConTelefono(a, personaId, e164)?.nombre;

/// La misma persona con otro teléfono (o sin él).
Miembro miembroConTelefono(Miembro m, String telefono) => Miembro(
      m.nombre,
      m.corto,
      m.iniciales,
      aceptoWhatsApp: m.aceptoWhatsApp,
      avatar: m.avatar,
      telefono: telefono,
      cuenta: m.cuenta,
      // La misma persona: cambiar el celular no le cambia el identificador.
      id: m.clave,
    );

PagoVia? _viaDe(San base, Miembro m) {
  for (final Participacion p in base.participaciones) {
    if (p.miembro == m) return p.recibeVia;
  }
  return null;
}

// idiomas: fuera
/// San en formación de muestra: la organizadora (Yokasta) lo está armando. No sale en Inicio,
/// ni en Sanes, ni en Pagos: solo en /armar, donde [armadoCooperativa] trae sus fechas y su gente.
final San cooperativa = San(
  id: 'cooperativa',
  nombre: 'San de la cooperativa',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'mensual',
  numeros: 200,
  ganancia: 0,
  entrega: 100000,
  fechaCuota: '27 dic',
  proximo: 0,
  tuNumero: 0,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '',
  ordenPor: 'Yokasta R.',
  clave: 'COOP-2026',
  turnos: <Turno>[],
  cuotas: <CuotaMiembro>[],
  modalidad: ModalidadSan.porNumeros,
  pagoVia: PagoVia.directo,
  asignaNumeros: AsignaNumeros.organizadora,
  valorNumero: 1000,
  topeNumeros: 10,
  numerosPorFecha: 20,
  participaciones: _gentCooperativa,
  calendario: const Calendario(Frecuencia.mensual, <int>[27]),
  primerPago: DateTime(2026, 12, 27),
  escala: 2,
);

/// El san en formación que sale de /nuevo con «La organizadora»: solo Yokasta, con 0 números.
San sanEnFormacion(SanNuevo n) => San(
      id: 'nuevo-${n.codigo}',
      nombre: n.nombre,
      rol: n.organiza == yo ? Rol.administras : Rol.participas,
      cuota: n.cuota,
      frecuencia: n.calendario.frecuencia.name,
      numeros: n.cupo,
      ganancia: 0,
      gananciaPct: n.gananciaPct,
      entrega: n.cuota * n.participantes * n.numerosPorFecha,
      fechaCuota: fechaSinDia(n.primerPago),
      proximo: 0,
      tuNumero: 0,
      administradora: n.organiza.corto,
      gracia: n.gracia,
      orden: n.orden,
      ordenFecha: '',
      ordenPor: n.organiza.corto,
      clave: n.codigo,
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      modalidad: ModalidadSan.porNumeros,
      pagoVia: n.pagoVia,
      asignaNumeros: AsignaNumeros.organizadora,
      valorNumero: n.cuota,
      topeNumeros: n.topeNumeros,
      numerosPorFecha: n.numerosPorFecha,
      participaciones: <Participacion>[Participacion(n.organiza, 0)],
      calendario: n.calendario,
      primerPago: n.primerPago,
      escala: n.medios ? 2 : 1,
      moneda: n.moneda,
    );

/// La invitación de un san en formación (para «Invitar» desde /armar).
SanNuevo sanNuevoDeSan(San s, int ocupados, int dentro) => SanNuevo(
      nombre: s.nombre,
      cuota: s.valorNumero,
      participantes: s.numeros ~/ s.numerosPorFecha,
      calendario: s.calendario!,
      primerPago: s.primerPago!,
      organiza: s.organizadora,
      orden: s.orden,
      gracia: s.gracia,
      dentro: dentro,
      codigo: s.clave == null ? 'K7M2-QX9P' : s.clave!,
      modalidad: ModalidadSan.porNumeros,
      pagoVia: s.pagoVia,
      topeNumeros: s.topeNumeros,
      numerosPorFecha: s.numerosPorFecha,
      numerosOcupados: ocupados,
      asignaNumeros: AsignaNumeros.organizadora,
      medios: s.medios,
      gananciaPct: s.gananciaPct,
      moneda: s.moneda,
    );

// idiomas: fuera
/// «San del barrio»: igual para todos, RD\$1,000 cada sábado, se rifa en cada entrega al reunir
/// el dinero. Las tres entregas que ya hubo salen de [rifarEntrega] (ver `EstadoApp.rifasDe`).
final San _barrioBase = San(
  id: 'barrio',
  nombre: 'San del barrio',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'semanal',
  numeros: 8,
  ganancia: 0,
  entrega: 8000,
  fechaCuota: '5 dic',
  proximo: 4,
  tuNumero: 0,
  administradora: 'Yokasta R.',
  gracia: 1,
  orden: OrdenSan.rifaCadaEntrega,
  ordenFecha: '7 nov',
  ordenPor: 'Yokasta R.',
  clave: 'BARRIO',
  turnos: <Turno>[],
  cuotas: <CuotaMiembro>[],
  pagoVia: PagoVia.organizadora,
  cuandoRifa: CuandoRifa.alReunir,
  participaciones: <Participacion>[
    Participacion(Gente.yokasta, 1),
    Participacion(Gente.ana, 1),
    Participacion(Gente.ramon, 1),
    Participacion(Gente.massiel, 1),
    Participacion(Gente.pedro, 1),
    Participacion(Gente.wanda, 1),
    Participacion(Gente.junior, 1),
    Participacion(Gente.yudelka, 1),
  ],
  calendario: const Calendario(Frecuencia.semanal, <int>[6]),
  primerPago: DateTime(2026, 11, 14),
);

// idiomas: dentro
