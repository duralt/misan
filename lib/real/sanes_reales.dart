import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../servidor/servidor.dart';
import '../tema.dart' show avisar, claveAvisos;
import 'pagos_reales.dart';
import 'persona_real.dart';
import 'sesion_real.dart';

// Los sanes del modo real: se leen del servidor (la base solo deja ver los míos) y se arman con
// el MISMO modelo de la maqueta (`San`, `Miembro`, `Participacion`, `Cobro`), para que las
// pantallas de la maqueta los enseñen tal cual. Aquí no hay reglas de dinero: solo se copian los
// datos del servidor al modelo.

/// Columnas que se leen de cada tabla (las mismas del esquema de `supabase/`).
const String columnasSanes =
    'id,nombre,modalidad,frecuencia,dias,cuota,cupo,numeros_por_fecha,tope_por_persona,pago_via,'
    'gracia_dias,orden,primer_pago,estado,clave,organizadora_id,medios,ganancia_pct,creado,tope_personas,migracion,migrado_hasta,pide_fecha,moneda';
const String columnasMiembros = 'id,san_id,persona_id,nombre,numeros,rol,estado,sin_app';
const String columnasFechas = 'id,san_id,n,fecha,entregada';
const String columnasCobros = 'id,fecha_id,miembro_id,numeros,via,pedido,tomado_de';
const String columnasContactos = 'miembro_id,telefono';
const String columnasSorteos = 'san_id,fecha_id,semilla,hecho';

/// «Ana Pérez» -> «Ana P.»; una sola palabra se queda igual. Misma regla que las iniciales.
String cortoDe(String nombre) => nombreCortoDe(nombre);

/// Una persona del modelo con el nombre que trae el servidor.
Miembro miembroReal({required String id, required String nombre, String telefono = '', String? corto}) => Miembro(
      nombre.trim(),
      corto ?? cortoDe(nombre),
      inicialesDe(nombre.trim().isEmpty ? '?' : nombre.trim()),
      id: id,
      telefono: telefono,
      cuenta: cuentaVacia,
    );

/// Un número del servidor (puede llegar como 1, 1.0, 0.5 o «0.5») en unidades del modelo.
int unidadesDe(Object? valor, int escala) {
  final num n = valor is num ? valor : (num.tryParse('$valor') ?? 0);
  return (n * escala).round();
}

int _entero(Object? v, [int si = 0]) => v is num ? v.toInt() : (int.tryParse('$v') ?? si);

DateTime _dia(Object? v) {
  final DateTime d = DateTime.parse('$v');
  return DateTime(d.year, d.month, d.day);
}

OrdenSan ordenDe(String? orden) {
  switch (orden) {
    case 'a_mano':
      return OrdenSan.acuerdo;
    case 'rifa_cada_entrega':
      return OrdenSan.rifaCadaEntrega;
    default:
      return OrdenSan.sorteo;
  }
}

PagoVia viaDe(String? via) => via == 'organizadora' ? PagoVia.organizadora : PagoVia.directo;

Frecuencia frecuenciaDe(String? f) {
  switch (f) {
    case 'semanal':
      return Frecuencia.semanal;
    case 'quincenal':
      return Frecuencia.quincenal;
    default:
      return Frecuencia.mensual;
  }
}

/// Arma los sanes del modelo con las filas del servidor. [yoMismo] es la persona de la sesión:
/// su fila de miembro en cada san es esa misma persona (así «Tú» sale donde toca).
List<San> armarSanes({
  required List<Map<String, Object?>> sanes,
  required List<Map<String, Object?>> miembros,
  required List<Map<String, Object?>> fechas,
  required List<Map<String, Object?>> cobros,
  required String personaId,
  required Miembro yoMismo,
  List<Map<String, Object?>> contactos = const <Map<String, Object?>>[],
  List<Map<String, Object?>> sorteos = const <Map<String, Object?>>[],
  Map<String, Set<String>>? pedidos,
  bool paraArmar = false,
}) {
  final List<San> r = <San>[];
  final Map<String, String> telefonos = <String, String>{
    for (final Map<String, Object?> c in contactos)
      if (c['telefono'] != null) '${c['miembro_id']}': '${c['telefono']}',
  };
  for (final Map<String, Object?> s in sanes) {
    final String sanId = '${s['id']}';
    final int escala = s['medios'] == true ? 2 : 1;

    // La gente del san: quien organiza primero y luego por nombre.
    final List<Map<String, Object?>> filas = miembros.where((Map<String, Object?> m) => '${m['san_id']}' == sanId).toList()
      ..sort((Map<String, Object?> a, Map<String, Object?> b) {
        final int ra = a['rol'] == 'organizadora' ? 0 : 1;
        final int rb = b['rol'] == 'organizadora' ? 0 : 1;
        if (ra != rb) return ra.compareTo(rb);
        return '${a['nombre']}'.compareTo('${b['nombre']}');
      });
    final Map<String, Miembro> porId = <String, Miembro>{};
    for (final Map<String, Object?> m in filas) {
      final String? persona = m['persona_id'] as String?;
      porId['${m['id']}'] = persona != null && persona == personaId
          ? yoMismo
          : miembroReal(
              id: persona ?? 'miembro:${m['id']}',
              nombre: '${m['nombre'] ?? ''}',
              telefono: telefonos['${m['id']}'] ?? '');
    }

    // 0.34.1: dentro de un san, dos personas con el mismo nombre corto se muestran con el nombre completo.
    final Map<String, List<Map<String, Object?>>> porCorto = <String, List<Map<String, Object?>>>{};
    for (final Map<String, Object?> m in filas) {
      final Miembro x = porId['${m['id']}']!;
      if (identical(x, yoMismo)) continue;
      porCorto.putIfAbsent(x.corto, () => <Map<String, Object?>>[]).add(m);
    }
    for (final List<Map<String, Object?>> grupo in porCorto.values) {
      if (grupo.length < 2) continue;
      for (final Map<String, Object?> m in grupo) {
        final String nombre = '${m['nombre'] ?? ''}'.trim();
        final String? persona = m['persona_id'] as String?;
        porId['${m['id']}'] = miembroReal(
            id: persona ?? 'miembro:${m['id']}',
            nombre: nombre,
            telefono: telefonos['${m['id']}'] ?? '',
            corto: nombre);
      }
    }

    // Las fechas, en su orden, y quién cobra en cada una.
    final List<Map<String, Object?>> susFechas = fechas.where((Map<String, Object?> f) => '${f['san_id']}' == sanId).toList()
      ..sort((Map<String, Object?> a, Map<String, Object?> b) => _entero(a['n']).compareTo(_entero(b['n'])));
    final Map<String, PagoVia> viaDeMiembro = <String, PagoVia>{};
    // Quien salió o rechazó ya no está en el san: no paga ni cobra (su cobro pasó a quien tomó su
    // número, que puede ser quien organiza con una fecha más: `cobros.tomado_de`).
    final Set<String> fuera = <String>{
      for (final Map<String, Object?> m in filas)
        if (m['estado'] == 'salio' || m['estado'] == 'rechazo') '${m['id']}',
    };
    final List<List<Cobro>> cobrosFijos = <List<Cobro>>[];
    final Set<String> pedidosDelSan = <String>{};
    for (final Map<String, Object?> f in susFechas) {
      final List<Cobro> cobran = <Cobro>[];
      for (final Map<String, Object?> c in cobros) {
        if ('${c['fecha_id']}' != '${f['id']}') continue;
        final Miembro? m = porId['${c['miembro_id']}'];
        if (m == null || fuera.contains('${c['miembro_id']}')) continue;
        cobran.add(Cobro(m, unidadesDe(c['numeros'], escala)));
        if (c['pedido'] == true) pedidosDelSan.add('${m.id}|${cobrosFijos.length}');
        viaDeMiembro['${c['miembro_id']}'] = viaDe(c['via'] as String?);
      }
      cobrosFijos.add(cobran);
    }
    final List<DateTime> fechasFijas = <DateTime>[for (final Map<String, Object?> f in susFechas) _dia(f['fecha'])];
    final List<bool> entregadas = <bool>[for (final Map<String, Object?> f in susFechas) f['entregada'] == true];
    pedidos?[sanId] = pedidosDelSan;
    // La clave del último sorteo del orden (el de las fechas, no el de una rifa).
    String? claveSorteo;
    String hechoSorteo = '';
    for (final Map<String, Object?> o in sorteos) {
      if ('${o['san_id']}' != sanId || o['fecha_id'] != null) continue;
      final String hecho = '${o['hecho'] ?? ''}';
      if (claveSorteo == null || hecho.compareTo(hechoSorteo) > 0) {
        claveSorteo = '${o['semilla'] ?? ''}';
        hechoSorteo = hecho;
      }
    }
    // Para armar un san todavía sin fechas, las fechas salen del calendario (como en la maqueta).
    final bool calcula = paraArmar && fechasFijas.isEmpty;
    // Quienes cuentan: invitados y activos (quien rechazó o salió ya no paga).
    final List<Participacion> gente = <Participacion>[
      for (final Map<String, Object?> m in filas)
        if (m['estado'] == 'activo' || m['estado'] == 'invitado')
          Participacion(porId['${m['id']}']!, unidadesDe(m['numeros'], escala),
              recibeVia: viaDeMiembro['${m['id']}']),
    ];
    Miembro? organiza;
    for (final Map<String, Object?> m in filas) {
      if (m['rol'] == 'organizadora') organiza = porId['${m['id']}'];
    }
    final bool administro = '${s['organizadora_id']}' == personaId;
    final int cuota = _entero(s['cuota']);
    final int cupo = _entero(s['cupo']);
    final int porFecha = _entero(s['numeros_por_fecha'], 1);
    final Object? tope = s['tope_por_persona'];
    final List<int> dias = <int>[
      for (final Object? d in (s['dias'] as List<Object?>? ?? const <Object?>[])) _entero(d),
    ];
    final Frecuencia frecuencia = frecuenciaDe(s['frecuencia'] as String?);
    final DateTime primerPago = _dia(s['primer_pago']);
    final DateTime h = hoy;
    String fechaCuota = '';
    for (final DateTime f in fechasFijas) {
      if (!f.isBefore(h)) {
        fechaCuota = diaMes(f);
        break;
      }
    }
    if (fechaCuota.isEmpty && fechasFijas.isNotEmpty) fechaCuota = diaMes(fechasFijas.last);
    r.add(San(
      id: sanId,
      nombre: '${s['nombre'] ?? ''}',
      rol: administro ? Rol.administras : Rol.participas,
      cuota: cuota,
      moneda: Moneda.deCodigo(s['moneda'] as String?),
      frecuencia: s['frecuencia'] == frecuenciaAMedida ? frecuenciaAMedida : frecuencia.name,
      numeros: cupo * escala,
      ganancia: 0,
      gananciaPct: _entero(s['ganancia_pct']),
      entrega: cuota * cupo,
      fechaCuota: fechaCuota,
      proximo: entregadas.where((bool e) => e).length,
      tuNumero: 0,
      administradora: organiza?.corto ?? '',
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      gracia: _entero(s['gracia_dias'], 1),
      orden: ordenDe(s['orden'] as String?),
      ordenFecha: '',
      ordenPor: '',
      clave: claveSorteo == null || claveSorteo.isEmpty ? null : claveSorteo,
      modalidad: s['modalidad'] == 'por_numeros' ? ModalidadSan.porNumeros : ModalidadSan.igual,
      pagoVia: viaDe(s['pago_via'] as String?),
      valorNumero: cuota,
      topeNumeros: (tope == null ? cupo : _entero(tope)) * escala,
      numerosPorFecha: porFecha * escala,
      participaciones: gente,
      calendario: Calendario(frecuencia, dias.isEmpty ? <int>[primerPago.day] : dias),
      primerPago: primerPago,
      fechasFijas: calcula ? null : fechasFijas,
      cobrosFijos: calcula ? null : cobrosFijos,
      escala: escala,
      quienOrganiza: organiza,
      entregadas: entregadas,
      migracion: s['migracion'] as String?,
      migradoHasta: s['migrado_hasta'] == null ? null : _entero(s['migrado_hasta']),
      topePersonas: s['tope_personas'] == null ? null : _entero(s['tope_personas']),
      sabePersonas: s.containsKey('tope_personas'),
      pideFecha: s['pide_fecha'] == true,
    ));
  }
  return r;
}

/// Los sanes del modo real: carga, error y la lista ya armada. Las pantallas lo escuchan.
class SanesReales extends ChangeNotifier {
  bool cargando = false;
  bool cargado = false;
  String? error;

  /// Mi persona, tal como se leyó en la última carga.
  PersonaReal? persona;

  /// Estado del servidor de cada san («formando», «activo»…) y su clave de invitación.
  final Map<String, String> estadoDe = <String, String>{};
  final Map<String, String> claveDe = <String, String>{};

  /// Las cuotas y los pagos de mis sanes (modo real, del servidor).
  LibroReal libro = LibroReal.vacio;

  /// Mis sanes sin terminar (borradores del servidor), del más reciente al más viejo.
  List<BorradorReal> borradores = const <BorradorReal>[];

  /// El borrador de /armar de cada san (cuando ya se sabe cuál es).
  final Map<String, String> borradorDeSan = <String, String>{};

  /// Lo armado que se leyó de un borrador y espera a que /armar lo abra.
  final Map<String, Armado> armadoPendiente = <String, Armado>{};

  /// Lo que Armar enseña fijo arriba cuando se abrió sin poder cerrar solo («Faltan 2 personas por colocar…»).
  final Map<String, String> franjaArmar = <String, String>{};

  /// Por san, la fila de miembro de cada persona (por `Miembro.id`): para responder o retirar.
  final Map<String, Map<String, String>> filaDe = <String, Map<String, String>>{};

  /// Las personas «sin la app» de cada san (por su clave en el modelo), según `miembros.sin_app`.
  final Map<String, Set<String>> sinApp = <String, Set<String>>{};

  /// Por san, las personas que todavía no aceptaron la invitación (por `Miembro.id`).
  final Map<String, Set<String>> invitados = <String, Set<String>>{};

  /// Los sanes donde me invitaron y no he respondido: san -> mi fila de miembro.
  final Map<String, String> misInvitaciones = <String, String>{};

  bool esInvitado(String sanId, Miembro m) => invitados[sanId]?.contains(m.id) ?? false;

  /// Si [m] no usa la app en [sanId] (la lleva quien organiza).
  bool esSinAppReal(String sanId, Miembro m) => sinApp[sanId]?.contains(m.id) ?? false;

  /// Si [m] entró sola con el enlace del san: está activa, con cuenta, y quien organiza no le
  /// puso teléfono (no la agregó a mano). Solo lo sabe quien organiza (ve los teléfonos).
  bool entroConElEnlace(String sanId, Miembro m) {
    final String? fila = filaDe[sanId]?[m.id];
    if (fila == null) return false;
    for (final Map<String, Object?> x in _filas['miembros'] ?? const <Map<String, Object?>>[]) {
      if ('${x['id']}' != fila) continue;
      if (x['estado'] != 'activo' || x['persona_id'] == null || x['rol'] == 'organizadora' || x['sin_app'] == true) {
        return false;
      }
    }
    for (final Map<String, Object?> c in _filas['miembros_contacto'] ?? const <Map<String, Object?>>[]) {
      if ('${c['miembro_id']}' == fila) return false;
    }
    return true;
  }

  /// La fila del servidor de [m] en [sanId], o nula.
  String? filaDeMiembro(String sanId, Miembro m) => filaDe[sanId]?[m.id];

  /// Por san, los turnos que quien organiza puso a mano: «idDePersona|posiciónDeFecha».
  final Map<String, Set<String>> pedidos = <String, Set<String>>{};

  /// Las filas de la última carga (para armar otra vez un san, p. ej. para /armar).
  Map<String, List<Map<String, Object?>>> _filas = <String, List<Map<String, Object?>>>{};

  bool _vigilando = false;

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  /// Avisa a las pantallas que algo de aquí cambió sin volver a leer (p. ej. un borrador borrado).
  void cambio() => notifyListeners();

  /// Olvida todo (al cerrar o vencer la sesión).
  void limpiar() {
    cargando = false;
    cargado = false;
    error = null;
    persona = null;
    estadoDe.clear();
    claveDe.clear();
    pedidos.clear();
    borradores = const <BorradorReal>[];
    libro = LibroReal.vacio;
    borradorDeSan.clear();
    armadoPendiente.clear();
    filaDe.clear();
    sinApp.clear();
    invitados.clear();
    misInvitaciones.clear();
    _filas = <String, List<Map<String, Object?>>>{};
    sanesDelServidor = const <San>[];
    yoDelServidor = null;
    notifyListeners();
  }

  /// Vuelve a armar los sanes con las filas ya leídas, sin red: al cambiar de idioma, para que las fechas que un san
  /// guarda escritas («5 dic») salgan en el idioma nuevo.
  void rearmar() {
    final PersonaReal? p = persona;
    final Miembro? mia = yoDelServidor;
    if (!cargado || p == null || mia == null) return;
    sanesDelServidor = List<San>.unmodifiable(armarSanes(
      sanes: _filas['sanes'] ?? const <Map<String, Object?>>[],
      miembros: _filas['miembros'] ?? const <Map<String, Object?>>[],
      fechas: _filas['fechas'] ?? const <Map<String, Object?>>[],
      cobros: _filas['cobros'] ?? const <Map<String, Object?>>[],
      contactos: _filas['miembros_contacto'] ?? const <Map<String, Object?>>[],
      sorteos: _filas['sorteos'] ?? const <Map<String, Object?>>[],
      personaId: p.id,
      yoMismo: mia,
    ));
  }

  /// Lee mi persona y mis sanes y los arma. Devuelve la persona (o null si falló).
  Future<PersonaReal?> cargar() async {
    if (!_vigilando) {
      _vigilando = true;
      sesionReal.addListener(_alCambiarSesion);
    }
    cargando = true;
    error = null;
    notifyListeners();
    try {
      final PersonaReal p = await miPersona();
      final List<Map<String, Object?>> sanes =
          await vigilarSesion(() => servidor.leer('sanes', columnas: columnasSanes, orden: 'creado'));
      final List<Map<String, Object?>> miembros =
          await vigilarSesion(() => servidor.leer('miembros', columnas: columnasMiembros));
      final List<Map<String, Object?>> fechas =
          await vigilarSesion(() => servidor.leer('fechas', columnas: columnasFechas, orden: 'n'));
      final List<Map<String, Object?>> cobros =
          await vigilarSesion(() => servidor.leer('cobros', columnas: columnasCobros));
      // Los teléfonos solo los ve quien organiza (a los demás la base no les devuelve filas).
      final List<Map<String, Object?>> contactos =
          await vigilarSesion(() => servidor.leer('miembros_contacto', columnas: columnasContactos));
      final List<Map<String, Object?>> sorteos =
          await vigilarSesion(() => servidor.leer('sorteos', columnas: columnasSorteos));
      // Mi persona en el modelo: una sola, la misma en todos los sanes.
      final Miembro mia = miembroReal(id: p.id, nombre: p.nombreCompleto);
      yoDelServidor = mia;
      sinAppDelServidor = esSinAppReal;
      pedidos.clear();
      sanesDelServidor = List<San>.unmodifiable(armarSanes(
        sanes: sanes,
        miembros: miembros,
        fechas: fechas,
        cobros: cobros,
        personaId: p.id,
        yoMismo: mia,
        contactos: contactos,
        sorteos: sorteos,
        pedidos: pedidos,
      ));
      _filas = <String, List<Map<String, Object?>>>{
        'sanes': sanes,
        'miembros': miembros,
        'fechas': fechas,
        'cobros': cobros,
        'miembros_contacto': contactos,
        'sorteos': sorteos,
      };
      borradores = await _leerBorradores();
      final ({List<CuotaReal> cuotas, List<PagoReal> pagos, List<CubiertaReal> cubiertas, List<SalidaReal> salidas}) l =
          await leerLibroReal(sanIds: <String>[for (final Map<String, Object?> x in sanes) '${x['id']}']);
      libro = LibroReal(
          cuotas: l.cuotas,
          pagos: l.pagos,
          miembros: miembros,
          cobros: cobros,
          fechas: fechas,
          cubiertas: l.cubiertas,
          salidas: l.salidas);
      filaDe.clear();
      invitados.clear();
      sinApp.clear();
      misInvitaciones.clear();
      for (final Map<String, Object?> m in miembros) {
        final String san = '${m['san_id']}';
        final String? persona = m['persona_id'] as String?;
        final String clave = persona ?? 'miembro:${m['id']}';
        filaDe.putIfAbsent(san, () => <String, String>{})[clave] = '${m['id']}';
        if (m['sin_app'] == true) sinApp.putIfAbsent(san, () => <String>{}).add(clave);
        if (m['estado'] == 'invitado') {
          invitados.putIfAbsent(san, () => <String>{}).add(clave);
          if (persona == p.id) misInvitaciones[san] = '${m['id']}';
        }
      }
      estadoDe
        ..clear()
        ..addAll(<String, String>{for (final Map<String, Object?> s in sanes) '${s['id']}': '${s['estado'] ?? ''}'});
      claveDe
        ..clear()
        ..addAll(<String, String>{for (final Map<String, Object?> s in sanes) '${s['id']}': '${s['clave'] ?? ''}'});
      persona = p;
      cargando = false;
      cargado = true;
      notifyListeners();
      return p;
    } on ErrorDeServidor catch (e) {
      cargando = false;
      // Con la sesión vencida la app ya va a «Entrar»: no se enseña un error aquí.
      error = e.sesionVencida ? null : e.mensaje;
      notifyListeners();
      return null;
    }
  }
}

/// Un san sin terminar guardado en el servidor (`mis_borradores`).
class BorradorReal {
  const BorradorReal({required this.id, required this.nombre, this.tocado, this.seBorra, this.sanId});

  final String id;

  /// El san al que pertenece (de `mis_borradores`), si se vinculó.
  final String? sanId;
  final String nombre;
  final DateTime? tocado;
  final DateTime? seBorra;

  /// «Se borra el 4 ene» (o vacío si el servidor no lo dijo).
  String get lineaSeBorra => seBorra == null ? '' : tr('Se borra el {diaMes}', {'diaMes': diaMes(seBorra!)});
}

/// Lee `mis_borradores`. Si falla por otra cosa que la sesión, la lista queda vacía: no tumba
/// la carga de los sanes.
Future<List<BorradorReal>> _leerBorradores() async {
  try {
    final Object? r = await vigilarSesion(() => servidor.rpc('mis_borradores'));
    if (r is! List) return const <BorradorReal>[];
    return <BorradorReal>[
      for (final Object? x in r)
        if (x is Map)
          BorradorReal(
            id: '${x['id']}',
            nombre: '${x['nombre'] ?? ''}',
            tocado: DateTime.tryParse('${x['tocado']}'),
            seBorra: DateTime.tryParse('${x['se_borra']}'),
            sanId: x['san_id'] is String ? x['san_id']! as String : null,
          ),
    ];
  } on ErrorDeServidor catch (e) {
    if (e.sesionVencida) rethrow;
    return const <BorradorReal>[];
  }
}

extension ParaArmar on SanesReales {
  /// La gente de un san tal como está en el servidor (sin quien organiza): fila, nombre y estado.
  List<({String fila, String nombre, String estado})> genteDe(String sanId) => <({String fila, String nombre, String estado})>[
        for (final Map<String, Object?> m in _filas['miembros'] ?? const <Map<String, Object?>>[])
          if ('${m['san_id']}' == sanId && m['rol'] != 'organizadora')
            (fila: '${m['id']}', nombre: '${m['nombre'] ?? ''}', estado: '${m['estado'] ?? ''}'),
      ];

  /// El san [id] listo para /armar: si todavía no tiene fechas, las fechas salen del calendario.
  San? sanParaArmar(String id) {
    final PersonaReal? p = persona;
    final Miembro? mia = yoDelServidor;
    if (p == null || mia == null) return null;
    final List<San> r = armarSanes(
      sanes: <Map<String, Object?>>[
        for (final Map<String, Object?> s in _filas['sanes'] ?? const <Map<String, Object?>>[])
          if ('${s['id']}' == id) s,
      ],
      miembros: _filas['miembros'] ?? const <Map<String, Object?>>[],
      fechas: _filas['fechas'] ?? const <Map<String, Object?>>[],
      cobros: _filas['cobros'] ?? const <Map<String, Object?>>[],
      contactos: _filas['miembros_contacto'] ?? const <Map<String, Object?>>[],
      sorteos: _filas['sorteos'] ?? const <Map<String, Object?>>[],
      personaId: p.id,
      yoMismo: mia,
      paraArmar: true,
    );
    return r.isEmpty ? null : r.first;
  }
}

/// [a] con la marca «turno pedido» como la tiene el servidor (al leer, todos los cobros vienen
/// fijos; solo los que quien organiza puso a mano son pedidos).
Armado conPedidosDelServidor(Armado a, Set<String> pedidos) => Armado(
      fechas: a.fechas,
      personas: a.personas,
      puestos: <Puesto>[
        for (final Puesto x in a.puestos)
          x.fecha == null
              ? x
              : Puesto(x.personaId, x.numeros, x.fecha, pedidos.contains('${a.persona(x.personaId).miembro.id}|${x.fecha}')),
      ],
      cupo: a.cupo,
      porFecha: a.porFecha,
      tope: a.tope,
      cuota: a.cuota,
      escala: a.escala,
      gananciaPct: a.gananciaPct,
      organizaId: a.organizaId,
    );

final SanesReales sanesReales = SanesReales();

/// La persona de la cuenta, ya cargada. Si la app arrancó directo en una pantalla (p. ej. el enlace de una invitación)
/// y todavía no se leyó, se lee ahora (una sola lectura de `personas`, la misma de siempre) y se guarda en
/// [SanesReales.persona]. Si falla o tarda más de [espera], devuelve nulo: quien llama sigue sin ella.
Future<PersonaReal?> personaCargada({Duration espera = const Duration(seconds: 8)}) async {
  final PersonaReal? ya = sanesReales.persona;
  if (ya != null) return ya;
  try {
    final PersonaReal p = await miPersona().timeout(espera);
    sanesReales.persona ??= p;
    return sanesReales.persona;
  } catch (_) {
    return null;
  }
}

/// Vuelve a leer los sanes después de guardar algo. Si lo guardado salió bien pero la lectura falla,
/// lo dice («Se guardó, pero no pudimos actualizar la pantalla.») con «Reintentar»: nunca queda la
/// pantalla vieja sin avisar.
Future<void> recargarTrasGuardar() async {
  final PersonaReal? p = await sanesReales.cargar();
  if (p != null || sanesReales.error == null) return;
  // Después del cuadro: así el aviso de «guardado» de la pantalla no lo tapa.
  WidgetsBinding.instance.addPostFrameCallback((Duration _) {
    final BuildContext? c = claveAvisos.currentContext;
    if (c == null) return;
    avisar(c, textoNoSeActualizo, accion: tr('Reintentar'), alTocar: () => recargarTrasGuardar());
  });
  WidgetsBinding.instance.scheduleFrame();
}

String get textoNoSeActualizo => tr('Se guardó, pero no pudimos actualizar la pantalla.');

extension TelefonoDeFila on SanesReales {
  /// El celular de una fila de miembro, si quien organiza lo puede leer (vacío si no hay).
  String telefonoDeFila(String fila) {
    for (final Map<String, Object?> c in _filas['miembros_contacto'] ?? const <Map<String, Object?>>[]) {
      if ('${c['miembro_id']}' == fila && c['telefono'] != null) return '${c['telefono']}';
    }
    return '';
  }
}
