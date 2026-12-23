import '../datos.dart';
import '../excel.dart' show DatosExcel, FilaImportada, miembroImportado;
import '../idioma.dart';
import '../sin_terminar.dart' show armadoAJson, armadoDeJson;
import '../servidor/servidor.dart';
import '../servidor/modo.dart' show misanApp;
import 'mensajes.dart';
import 'sanes_reales.dart';
import 'opiniones.dart';
import 'sesion_real.dart';

// Las acciones del modo real: cada una es UNA llamada a una función del servidor y después se
// vuelven a leer los sanes. Aquí no se decide nada del dinero: si el servidor se niega, su
// mensaje (ya en español) es lo que se enseña.

String fechaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// [unidades] del modelo en números del servidor: 1, 2… o 0.5, 1.5…
num numerosDelServidor(int unidades, int escala) =>
    unidades % escala == 0 ? unidades ~/ escala : unidades / escala;

String ordenDelServidor(OrdenSan o) {
  switch (o) {
    case OrdenSan.sorteo:
      return 'sorteo_app';
    case OrdenSan.rifaCadaEntrega:
      return 'rifa_cada_entrega';
    case OrdenSan.papelitos:
    case OrdenSan.acuerdo:
      return 'a_mano';
  }
}

/// Lo que se le manda a `crear_san` por un san de «Nuevo san».
Map<String, Object?> datosDeCrear(SanNuevo n) {
  final bool porNumeros = n.porNumeros;
  final int escala = n.escala;
  final int porFecha = porNumeros ? n.numerosPorFecha : 1;
  final int cupo = porNumeros ? n.participantes * porFecha : n.participantes * escala;
  // El servidor guarda el cupo y los números por fecha en números enteros, y el tope en ½ o
  // enteros: si no cuadra, se dice antes de llamar (nunca se trunca).
  if (porNumeros && (porFecha % escala != 0 || cupo % escala != 0)) {
    throw ErrorDeServidor('Los números por fecha y el cupo van en números enteros.');
  }
  if (porNumeros && !n.sinTope && !cantidadValida(n.topeNumeros, escala)) {
    throw ErrorDeServidor(mediosOEnterosEnEspanol);
  }
  // Mis números al crear: los elegidos en «Tú llevas»; si no, uno (o ½ si el tope es de medio). /armar parte de ellos.
  final int misUnidades =
      n.misUnidades ?? (porNumeros && !n.sinTope && n.topeNumeros < escala ? n.topeNumeros : escala);
  return <String, Object?>{
    'nombre': n.nombre.trim(),
    'modalidad': porNumeros ? 'por_numeros' : 'igual',
    'frecuencia': n.aMedida ? frecuenciaAMedida : n.calendario.frecuencia.name,
    'dias': List<int>.of(n.calendario.dias),
    'cuota': n.cuota,
    'moneda': n.moneda.codigo,
    'cupo': porNumeros ? numerosDelServidor(cupo, escala) : n.participantes,
    'numeros_por_fecha': porNumeros ? numerosDelServidor(porFecha, escala) : 1,
    // «Sin tope» (fechas a mano, 0.33.0): nulo. Quien lleva más de lo que cobra una fecha cobra en varias.
    if (porNumeros) 'tope_por_persona': n.sinTope ? null : numerosDelServidor(n.topeNumeros, escala),
    if (porNumeros && n.topePersonas != null) 'tope_personas': n.topePersonas,
    'pago_via': n.pagoVia == PagoVia.organizadora ? 'organizadora' : 'directo',
    'gracia_dias': n.gracia,
    // 0.34.0: con fechas a la medida van las fechas exactas y el orden siempre a mano (DB46).
    'orden': n.aMedida || n.migrar ? 'a_mano' : ordenDelServidor(n.orden),
    'primer_pago': fechaIso(n.primerPago),
    if (n.aMedida) 'fechas': <String>[for (final DateTime d in n.fechasAMedida!) fechaIso(d)],
    'mis_numeros': numerosDelServidor(misUnidades, escala),
    'medios': n.medios,
    'ganancia_pct': n.gananciaPct,
    'entran_solos': n.entranSolos,
    // 0.40.0: «Migrar un san»: el servidor acepta fechas pasadas y lo deja «por migrar».
    if (n.migrar) 'migrar': true,
    // 0.42.0: solo por números con sorteo: cada quien puede decir cuándo prefiere cobrar.
    if (porNumeros && n.pideFecha && n.orden == OrdenSan.sorteo && !n.aMedida && !n.migrar) 'pide_fecha': true,
  };
}

/// Lo que se le manda a `armar_san` por lo armado en /armar. Con [soloPedidos] (san que se sortea
/// en la app) solo van los turnos que quien organiza puso a mano; el resto lo sortea el servidor.
({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) datosDeArmar(
    Armado a,
    {required bool soloPedidos,
    Map<String, String> codigos = const <String, String>{},
    Map<String, String> filas = const <String, String>{}}) {
  final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
    for (int i = 0; i < a.fechas.length; i++) <String, Object?>{'n': i + 1, 'fecha': fechaIso(a.fechas[i])},
  ];
  final List<Map<String, Object?>> gente = <Map<String, Object?>>[];
  for (final PersonaArmada p in a.personas) {
    final int suyos = a.numerosDe(p.id);
    if (suyos <= 0) continue;
    final bool esQuienOrganiza = p.id == a.organizaId;
    // Quien ya existe en el servidor (con enlace o aceptada) va con su `miembro_id`: se conserva su fila y su enlace.
    final String? fila = esQuienOrganiza || p.sinApp ? null : (filas[p.id] ?? p.filaId);
    gente.add(<String, Object?>{
      if (fila != null) 'miembro_id': fila else 'nombre': p.nombre,
      'numeros': numerosDelServidor(suyos, a.escala),
      if (esQuienOrganiza)
        'yo': true
      else if (p.sinApp) ...<String, Object?>{
        'sin_app': true,
        if (p.telefono.trim().isNotEmpty) 'telefono': p.telefono,
      } else if (fila == null && p.telefono.trim().isNotEmpty)
        'telefono': p.telefono,
      // El enlace personal que ya se mandó: el servidor lo conserva si esa persona sigue sin aceptar.
      if (!esQuienOrganiza && !p.sinApp && fila == null && codigos[p.nombre.trim()] != null)
        'codigo': codigos[p.nombre.trim()],
      'cobros': <Map<String, Object?>>[
        for (final Puesto x in a.puestos)
          if (x.personaId == p.id && x.fecha != null && (!soloPedidos || x.pedido))
            <String, Object?>{
              'n': x.fecha! + 1,
              'numeros': numerosDelServidor(x.numeros, a.escala),
              'pedido': soloPedidos || x.pedido,
            },
      ],
    });
  }
  return (fechas: fechas, gente: gente);
}

/// Llama a [funcion] una sola vez y vuelve a leer los sanes.
Future<Object?> _llamarYLeer(String funcion, Map<String, Object?> datos) async {
  final Object? r = await vigilarSesion(() => servidor.rpc(funcion, datos));
  await recargarTrasGuardar();
  return r;
}

/// Crea el san y devuelve su id.
Future<String> crearSanReal(SanNuevo n) async {
  final Object? id = await vigilarSesion(() => servidor.rpc('crear_san', <String, Object?>{'p': datosDeCrear(n)}));
  // El san ya existe en el servidor: si volver a leer todo falla o tarda, no se pierde el id (antes eso dejaba
  // el botón gris y sin respuesta, con el san ya creado).
  try {
    await recargarTrasGuardar().timeout(const Duration(seconds: 10));
  } catch (_) {}
  return '$id';
}

/// Tras un intento de crear que no respondió: ¿el servidor sí lo creó? Vuelve a leer y busca un san que no estaba
/// en [antes] con el mismo [nombre] que administras. Evita crear dos sanes al reintentar.
Future<String?> sanCreadoSinRespuesta(Set<String> antes, String nombre) async {
  try {
    await recargarTrasGuardar().timeout(const Duration(seconds: 10));
  } catch (_) {
    return null;
  }
  for (final San s in sanesQueAdministras) {
    if (!antes.contains(s.id) && s.nombre.trim() == nombre.trim()) return s.id;
  }
  return null;
}

/// Guarda lo armado con `armar_san`. Si el cupo armado ([a].cupo) no es el que tiene el servidor
/// ([cupoAnterior], en las mismas unidades), el cupo viaja en la MISMA llamada (`p_cupo`): o se guarda
/// todo o no cambia nada. Si el servidor aún no acepta `p_cupo`, se hace como antes (`cambiar_cupo` y
/// luego `armar_san`) y, si el armado falla, se devuelve el cupo al valor anterior (mejor esfuerzo).
Future<void> armarSanReal(String sanId, Armado a, {required bool soloPedidos, int? cupoAnterior}) async {
  await _conocerCodigos(sanId);
  final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) d = datosDeArmar(a,
      soloPedidos: soloPedidos,
      codigos: codigosConocidos[sanId] ?? const <String, String>{},
      filas: filasDelServidor(sanId, a));
  final Map<String, Object?> datos = <String, Object?>{'p_san': sanId, 'p_fechas': d.fechas, 'p_gente': d.gente};
  if (cupoAnterior == null || a.cupo == cupoAnterior) {
    await _llamarYLeer('armar_san', datos);
    return;
  }
  try {
    await _llamarYLeer('armar_san', <String, Object?>{...datos, 'p_cupo': numerosDelServidor(a.cupo, a.escala)});
    return;
  } on ErrorDeServidor catch (e) {
    if (!e.funcionNoExiste) rethrow;
  }
  // Servidor viejo: el camino de antes.
  await cambiarCupoReal(sanId, a.cupo, a.escala);
  try {
    await _llamarYLeer('armar_san', datos);
  } on ErrorDeServidor {
    try {
      await cambiarCupoReal(sanId, cupoAnterior, a.escala);
    } on ErrorDeServidor {
      // Mejor esfuerzo: se enseña el error del armado, no este.
    }
    rethrow;
  }
}

/// El sorteo del servidor. Devuelve la clave; si no hubo reparto, lanza el mensaje del servidor.
Future<String> sortearReal(String sanId) async {
  final Object? r = await _llamarYLeer('sortear_reparto', <String, Object?>{'p_san': sanId});
  final Map<String, Object?> m = r is Map ? Map<String, Object?>.from(r) : <String, Object?>{};
  if (m['ok'] != true) {
    throw ErrorDeServidor('${m['mensaje'] ?? 'No se pudo sortear. Vuelve a intentarlo.'}');
  }
  return '${m['clave'] ?? ''}';
}

/// 0.40.0 «Migrar un san»: UNA llamada a `migrar_san` empieza el san, marca lo de antes (hasta la entrega [hasta], de 1 a
/// N) como pagado «antes de MiSan» y deja como atrasadas las cuotas que [deben] dice (cuántas cuotas de antes debe cada
/// quien, por su fila de miembro). Solo va quien debe algo.
Future<void> migrarSan(String sanId, int hasta, List<({String miembroId, int cuotas})> deben) async {
  await _llamarYLeer('migrar_san', <String, Object?>{
    'p_san': sanId,
    'p_hasta': hasta,
    'p_deben': <Map<String, Object?>>[
      for (final ({String miembroId, int cuotas}) d in deben)
        if (d.cuotas > 0) <String, Object?>{'miembro_id': d.miembroId, 'cuotas': d.cuotas},
    ],
  });
  opiniones.momentoBueno('san_empezado');
}

Future<void> activarSanReal(String sanId) async {
  await _llamarYLeer('activar_san', <String, Object?>{'p_san': sanId});
  opiniones.momentoBueno('san_empezado');
}

/// «Cómo se comprueba» con lo que guarda el servidor: la clave, cuántos entraron y qué sale al
/// repetirlo (sin cambiar nada).
Future<({String clave, int entraron, int fuera, RepeticionSorteo repeticion})> comprobarSorteoReal(
    String sanId) async {
  final Object? v = await vigilarSesion(() => servidor.rpc('ver_sorteo', <String, Object?>{'p_san': sanId}));
  final Object? r = await vigilarSesion(() => servidor.rpc('repetir_sorteo', <String, Object?>{'p_san': sanId}));
  final Map<String, Object?> ver = v is Map ? Map<String, Object?>.from(v) : <String, Object?>{};
  final Map<String, Object?> rep = r is Map ? Map<String, Object?>.from(r) : <String, Object?>{};
  final Object? entrada = ver['entrada'];
  final List<Object?> entran =
      entrada is Map && entrada['entran'] is List ? List<Object?>.from(entrada['entran'] as List) : const <Object?>[];
  final List<Object?> fuera = ver['fuera'] is List ? List<Object?>.from(ver['fuera'] as List) : const <Object?>[];
  final List<String> movidos = <String>[];
  final bool igual = rep['igual'] == true;
  if (!igual) {
    final Object? cambios = rep['diferencias'];
    if (cambios is List) {
      for (final Object? c in cambios) {
        final String n = c is Map ? '${c['nombre'] ?? ''}' : '';
        if (n.isNotEmpty && !movidos.contains(n)) movidos.add(n);
      }
    }
    if (movidos.isEmpty) movidos.add(tr('la lista cambió'));
  }
  final int total = entran.length;
  return (
    clave: '${ver['clave'] ?? ''}',
    entraron: total,
    fuera: fuera.length,
    repeticion: RepeticionSorteo(total, igual ? total : (total > movidos.length ? total - movidos.length : 0), movidos),
  );
}

// ---------- Invitación ----------

/// La clave de un san como la guarda el servidor: «K7M2-QX9P» (el enlace la trae sin guion).
String claveNormal(String texto) {
  final String l = texto.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (l.length == 8) return '${l.substring(0, 4)}-${l.substring(4)}';
  if (l.length == 12) return '${l.substring(0, 4)}-${l.substring(4, 8)}-${l.substring(8)}';
  return l;
}

/// Lo que se pegó en «Unirme con un código» convertido en lo que va después de «/u/»: el código
/// personal tal cual (distingue mayúsculas), o la clave del san sin guiones y en mayúsculas.
/// Acepta el código solo, con o sin guiones, o un enlace completo (lo que sigue a «#/u/»).
/// Nulo si no hay nada que buscar.
String? codigoDeTexto(String texto) {
  String t = texto.trim();
  if (t.isEmpty) return null;
  final int marca = t.contains('#/u/') ? t.indexOf('#/u/') + 4 : (t.contains('/u/') ? t.indexOf('/u/') + 3 : -1);
  if (marca >= 0) {
    t = t.substring(marca);
    final int corte = t.indexOf(RegExp(r'[?#/\s]'));
    if (corte >= 0) t = t.substring(0, corte);
    t = t.trim();
  }
  if (t.isEmpty) return null;
  if (esCodigoPersonal(t)) return t;
  final String clave = claveNormal(t).replaceAll('-', '');
  return clave.isEmpty ? null : clave;
}

/// El enlace de invitación de la versión conectada.
String enlaceDeInvitacion(String clave) =>
    '$misanApp/#/u/${claveNormal(clave).replaceAll('-', '')}';

/// Un código personal de invitación: 16 caracteres que distinguen mayúsculas (no es la clave).
bool esCodigoPersonal(String texto) => texto.trim().length == 16;

/// El enlace personal de una invitación (el código va tal cual).
String enlacePersonal(String codigo) => '$misanApp/#/u/${codigo.trim()}';

/// Lo que se manda al servidor por lo que viene en el enlace: el código tal cual o la clave.
String claveOCodigo(String texto) => esCodigoPersonal(texto) ? texto.trim() : claveNormal(texto);

/// Lo que enseña la página de invitación (`ver_invitacion`, que se ve sin sesión).
class InvitacionReal {
  const InvitacionReal({
    required this.clave,
    required this.nombre,
    required this.porNumeros,
    required this.frecuencia,
    required this.cuota,
    required this.moneda,
    this.sinImportes = false,
    required this.cupo,
    required this.organiza,
    required this.libres,
    required this.medios,
    required this.gananciaPct,
    this.orden,
    this.dias = const <int>[],
    this.primeraFecha,
    this.numerosPorFecha,
    this.tope,
    this.entranSolos,
    this.personal = false,
    this.paraNombre,
    this.numeros,
    this.porSalida = false,
    this.saleNombre,
    this.estado,
    this.personas,
    this.topePersonas,
    this.miFecha,
    this.misFechas = const <DateTime>[],
    this.fechas = const <DateTime>[],
  });

  /// 0.34.0: todas las fechas del san (`fechas` de `ver_invitacion`, en orden); vacía si no viene.
  final List<DateTime> fechas;

  /// El san tiene las fechas a la medida.
  bool get aMedida => frecuencia == frecuenciaAMedida;

  final String clave;

  /// 0.33.0: todas las fechas en que cobra (`mis_fechas`, en orden); vacía si el servidor no la manda.
  final List<DateTime> misFechas;

  /// En la invitación personal: la fecha en que cobra (`mi_fecha`), nula si todavía no tiene turno.
  final DateTime? miFecha;

  /// Personas que van y tope de personas (nulos si el servidor todavía no lo manda).
  final int? personas;
  final int? topePersonas;

  /// Lo que trae `ver_invitacion` desde DB11 (nulo si el servidor todavía no lo manda).
  final OrdenSan? orden;
  final List<int> dias;
  final DateTime? primeraFecha;

  /// En unidades del modelo.
  final int? numerosPorFecha;
  final int? tope;

  /// Falso: el san es por invitación (con la clave general no se entra).
  final bool? entranSolos;

  /// Verdadero si el enlace es la invitación de una persona ([paraNombre], con [numeros]).
  final bool personal;
  final String? paraNombre;
  final int? numeros;

  /// La invitación es para tomar el número de alguien que sale ([saleNombre]): aceptar o rechazar
  /// equivale a responder la salida.
  final bool porSalida;
  final String? saleNombre;

  /// Estado del san si el servidor lo manda; null o «formando» = todavía se puede entrar.
  final String? estado;
  bool get yaEmpezo => estado != null && estado != 'formando';
  final String nombre;
  final bool porNumeros;
  final String frecuencia;
  final int cuota;

  /// La moneda del san (ausente en `ver_invitacion`, de un servidor sin monedas, = pesos).
  final Moneda moneda;

  /// El servidor mandó `moneda` nula (el san ya empezó, igual que `cuota`): no se pinta ningún importe.
  final bool sinImportes;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);
  final int cupo;
  final String organiza;

  /// Lugares libres en unidades del modelo (medios si [medios]).
  final int libres;
  final bool medios;
  final int gananciaPct;

  int get escala => medios ? 2 : 1;

  factory InvitacionReal.deFila(String clave, Map<String, Object?> f) {
    final bool medios = f['medios'] == true;
    final int escala = medios ? 2 : 1;
    int entero(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
    return InvitacionReal(
      clave: clave,
      nombre: '${f['nombre'] ?? ''}',
      porNumeros: f['modalidad'] == 'por_numeros',
      frecuencia: '${f['frecuencia'] ?? ''}',
      cuota: entero(f['cuota']),
      moneda: Moneda.deCodigo(f['moneda'] as String?),
      sinImportes: f.containsKey('moneda') && f['moneda'] == null,
      cupo: entero(f['cupo']),
      organiza: '${f['organizadora'] ?? ''}',
      libres: unidadesDe(f['lugares_libres'], escala),
      medios: medios,
      gananciaPct: entero(f['ganancia_pct']),
      orden: f['orden'] == null ? null : ordenDe('${f['orden']}'),
      dias: <int>[
        if (f['dias'] is List)
          for (final Object? d in f['dias']! as List) entero(d),
      ],
      primeraFecha: DateTime.tryParse('${f['primera_fecha']}'),
      numerosPorFecha: f['numeros_por_fecha'] == null ? null : unidadesDe(f['numeros_por_fecha'], escala),
      tope: f['tope_por_persona'] == null ? null : unidadesDe(f['tope_por_persona'], escala),
      entranSolos: f['entran_solos'] is bool ? f['entran_solos']! as bool : null,
      personal: f['personal'] == true,
      paraNombre: f['para_nombre'] as String?,
      numeros: f['numeros'] == null ? null : unidadesDe(f['numeros'], escala),
      porSalida: f['por_salida'] == true,
      saleNombre: f['sale_nombre'] as String?,
      estado: f['estado'] as String?,
      personas: f['personas'] == null ? null : entero(f['personas']),
      topePersonas: f['tope_personas'] == null ? null : entero(f['tope_personas']),
      miFecha: f['mi_fecha'] == null ? null : DateTime.tryParse('${f['mi_fecha']}'),
      fechas: <DateTime>[
        if (f['fechas'] is List)
          for (final Object? d in f['fechas']! as List)
            if (DateTime.tryParse('$d') != null) DateTime.tryParse('$d')!,
      ]..sort(),
      misFechas: <DateTime>[
        if (f['mis_fechas'] is List)
          for (final Object? d in f['mis_fechas']! as List)
            if (DateTime.tryParse('$d') != null) DateTime.tryParse('$d')!,
      ]..sort(),
    );
  }
}

/// Lee la invitación; null si la clave no existe o el san ya empezó.
Future<InvitacionReal?> verInvitacionReal(String clave) async {
  final String c = claveOCodigo(clave);
  final Object? r = await servidor.rpc('ver_invitacion', <String, Object?>{'p_clave': c});
  final List<Object?> filas = r is List ? r : (r is Map ? <Object?>[r] : const <Object?>[]);
  if (filas.isEmpty || filas.first is! Map) return null;
  return InvitacionReal.deFila(c, Map<String, Object?>.from(filas.first! as Map));
}

/// Entra al san con la clave y [unidades] números; devuelve el id del san (o null si no se halla).
Future<String?> unirseReal(String clave, int unidades, int escala) async {
  final String c = claveNormal(clave);
  await _llamarYLeer('unirse_con_clave', <String, Object?>{
    'p_clave': c,
    'p_numeros': numerosDelServidor(unidades, escala),
  });
  for (final MapEntry<String, String> e in sanesReales.claveDe.entries) {
    if (e.value == c) return e.key;
  }
  return null;
}

Future<void> responderInvitacionReal(String miembroId, bool acepta) async {
  await _llamarYLeer('responder_invitacion', <String, Object?>{'p_miembro': miembroId, 'p_acepta': acepta});
}

Future<void> retirarInvitacionReal(String sanId, String miembroId) async {
  await _llamarYLeer('retirar_invitacion', <String, Object?>{'p_san': sanId, 'p_miembro': miembroId});
}

// ---------- Sanes sin terminar (borradores del servidor) ----------

/// Lo que se guarda en el borrador de /armar: qué san y lo armado hasta ahora.
Map<String, Object?> datosDeBorrador(String sanId, Armado a) =>
    <String, Object?>{'tipo': 'armar', 'san_id': sanId, 'armado': armadoAJson(a)};

/// [a] con la persona de la sesión como la misma de siempre (para «Tú»).
Armado conYo(Armado a) => Armado(
      fechas: a.fechas,
      personas: <PersonaArmada>[
        for (final PersonaArmada p in a.personas)
          p.miembro.clave == yo.clave ? PersonaArmada(p.id, yo, excepcion: p.excepcion, sinApp: p.sinApp) : p,
      ],
      puestos: a.puestos,
      cupo: a.cupo,
      porFecha: a.porFecha,
      tope: a.tope,
      cuota: a.cuota,
      escala: a.escala,
      abiertas: a.abiertas,
      eligenHasta: a.eligenHasta,
      porAceptar: a.porAceptar,
      marcas: a.marcas,
      gananciaPct: a.gananciaPct,
      organizaId: a.organizaId,
    );

/// Guarda lo armado de [san] como borrador (una llamada); devuelve el id del borrador.
Future<String> guardarBorradorArmar(San san, Armado a) async {
  final Object? r = await vigilarSesion(() => servidor.rpc('guardar_borrador', <String, Object?>{
        'p_id': sanesReales.borradorDeSan[san.id],
        'p_nombre': san.nombre,
        'p_datos': datosDeBorrador(san.id, a),
      }));
  final String id = '$r';
  // Un borrador nuevo queda unido a su san (`vincular_borrador`): luego se encuentra por el san.
  if (sanesReales.borradorDeSan[san.id] != id) {
    try {
      await vigilarSesion(
          () => servidor.rpc('vincular_borrador', <String, Object?>{'p_borrador': id, 'p_san': san.id}));
    } on ErrorDeServidor catch (e) {
      // Si el servidor aún no tiene `vincular_borrador`, se sigue encontrando por el nombre.
      if (!e.funcionNoExiste) rethrow;
    }
  }
  sanesReales.borradorDeSan[san.id] = id;
  return id;
}

/// Lee un borrador; si es de /armar deja lo armado listo para abrir y devuelve el id del san.
Future<String?> leerBorradorArmar(String borradorId) async {
  final Object? r =
      await vigilarSesion(() => servidor.rpc('leer_borrador', <String, Object?>{'p_id': borradorId}));
  if (r is! Map || r['tipo'] != 'armar' || r['armado'] is! Map) return null;
  final String sanId = '${r['san_id']}';
  sanesReales.armadoPendiente[sanId] = conYo(armadoDeJson(Map<String, Object?>.from(r['armado']! as Map)));
  sanesReales.borradorDeSan[sanId] = borradorId;
  return sanId;
}

/// Busca el borrador de /armar de [san] (los que llevan su nombre) y lo deja listo para abrir.
Future<bool> buscarBorradorArmar(San san) async {
  final String? ya = sanesReales.borradorDeSan[san.id];
  // Primero el que el servidor dice que es de este san (`san_id`); los viejos sin san, por el nombre.
  final List<String> candidatos = <String>[
    if (ya != null) ya,
    for (final BorradorReal b in sanesReales.borradores)
      if (b.sanId == san.id && b.id != ya) b.id,
    for (final BorradorReal b in sanesReales.borradores)
      if (b.sanId == null && b.nombre == san.nombre && b.id != ya) b.id,
  ];
  for (final String id in candidatos) {
    if (await leerBorradorArmar(id) == san.id) return true;
  }
  return false;
}

Future<void> borrarBorradorReal(String borradorId) async {
  await vigilarSesion(() => servidor.rpc('borrar_borrador', <String, Object?>{'p_id': borradorId}));
  sanesReales.borradorDeSan.removeWhere((String _, String v) => v == borradorId);
  sanesReales.borradores = <BorradorReal>[
    for (final BorradorReal b in sanesReales.borradores)
      if (b.id != borradorId) b,
  ];
  sanesReales.cambio();
}

// ---------- Invitación personal (DB11) ----------

/// Acepta la invitación personal (una llamada); devuelve el id del san si ya se leyó.
Future<String?> aceptarInvitacionReal(String codigo) async {
  final Object? miembro = await _llamarYLeer('aceptar_invitacion', <String, Object?>{'p_codigo': codigo.trim()});
  for (final MapEntry<String, Map<String, String>> e in sanesReales.filaDe.entries) {
    if (e.value.containsValue('$miembro')) return e.key;
  }
  return null;
}

Future<void> rechazarInvitacionReal(String codigo) async {
  await _llamarYLeer('rechazar_invitacion', <String, Object?>{'p_codigo': codigo.trim()});
}

/// Enciende o apaga que cualquiera con el código del san entre solo (`cambiar_entran_solos`).
Future<void> cambiarEntranSolosReal(String sanId, bool si) async {
  await vigilarSesion(
      () => servidor.rpc('cambiar_entran_solos', <String, Object?>{'p_san': sanId, 'p_si': si}));
}

/// Si el san deja entrar con el código del san (`sanes.entran_solos`); falso si no se sabe.
Future<bool> entranSolosDeReal(String sanId) async {
  final List<Map<String, Object?>> filas = await vigilarSesion(
      () => servidor.leer('sanes', columnas: 'entran_solos', iguales: <String, Object?>{'id': sanId}));
  return filas.isNotEmpty && filas.first['entran_solos'] == true;
}

/// Los códigos personales de quienes no han respondido (`invitaciones_del_san`), por fila de miembro.
Future<Map<String, String>> codigosDelSan(String sanId) async {
  final Object? r =
      await vigilarSesion(() => servidor.rpc('invitaciones_del_san', <String, Object?>{'p_san': sanId}));
  return <String, String>{
    if (r is List)
      for (final Object? x in r)
        if (x is Map && x['codigo'] != null) '${x['miembro_id']}': '${x['codigo']}',
  };
}

// ---------- Personas «sin la app» ----------

/// «Ahora tiene la app» ([si] falso) o «La llevo yo» ([si] verdadero), con el san sin empezar.
Future<void> llevarSinAppReal(String miembroId, bool si) async {
  await _llamarYLeer('llevar_sin_app', <String, Object?>{'p_miembro': miembroId, 'p_si': si});
}

/// «Pasarla a la app»: el servidor da su código personal; devuelve el enlace para compartir.
Future<String?> invitarALaAppReal(String miembroId) async {
  final Object? r = await _llamarYLeer('invitar_a_la_app', <String, Object?>{'p_miembro': miembroId});
  return r is String && r.isNotEmpty ? enlacePersonal(r) : null;
}

/// Quien organiza anota que una persona sin la app ya pagó su cuota de [fechaId].
Future<void> anotarPagoPorReal(String fechaId, String miembroId) async {
  await _llamarYLeer('anotar_pago_por', <String, Object?>{'p_fecha': fechaId, 'p_miembro': miembroId});
}

/// Agranda (o achica) el cupo del san en formación (`cambiar_cupo`), en números del servidor.
Future<void> cambiarCupoReal(String sanId, int unidades, int escala) async {
  await _llamarYLeer('cambiar_cupo', <String, Object?>{'p_san': sanId, 'p_cupo': numerosDelServidor(unidades, escala)});
}


// ---------- Gestión del san en formación, mi cuenta y reportes (0.22.0) ----------

/// `borrar_san`: una llamada y se relee.
Future<void> borrarSanReal(String sanId) => _llamarYLeer('borrar_san', <String, Object?>{'p_san': sanId});

/// `salir_del_san`: quien no organiza sale de un san en formación.
Future<void> salirDelSanReal(String sanId) => _llamarYLeer('salir_del_san', <String, Object?>{'p_san': sanId});

/// `quitar_miembro`: quien organiza quita a alguien que ya entró (san en formación).
Future<void> quitarMiembroReal(String miembroId) =>
    _llamarYLeer('quitar_miembro', <String, Object?>{'p_miembro': miembroId});

/// `cambiar_san`: el nombre del san (con el san ya empezado; en formación se usa `editar_san`).
Future<void> cambiarSanReal(String sanId, {required String nombre}) =>
    _llamarYLeer('cambiar_san', <String, Object?>{'p_san': sanId, 'p_nombre': nombre});

/// `cambiar_nombre_miembro`: quien organiza corrige el nombre de una persona que aún no tiene cuenta.
Future<void> corregirNombreReal(String fila, String nombre) =>
    _llamarYLeer('cambiar_nombre_miembro', <String, Object?>{'p_miembro': fila, 'p_nombre': nombre});

/// `reportar_problema`: el texto, la pantalla desde donde se abrió y la versión. Con [detalle] (un fallo de la
/// app) viaja también `p_detalle` y `p_origen = 'error'`; si el servidor todavía no acepta esos parámetros,
/// el detalle va dentro del texto.
Future<void> reportarProblemaReal(String texto, String pantalla, String version, {String? detalle}) async {
  final Map<String, Object?> base = <String, Object?>{'p_texto': texto, 'p_pantalla': pantalla, 'p_version': version};
  if (detalle == null) {
    await vigilarSesion(() => servidor.rpc('reportar_problema', base));
    return;
  }
  try {
    await vigilarSesion(() => servidor.rpc(
        'reportar_problema', <String, Object?>{...base, 'p_detalle': detalle, 'p_origen': 'error'}));
  } on ErrorDeServidor catch (e) {
    if (!e.funcionNoExiste) rethrow;
    await vigilarSesion(
        () => servidor.rpc('reportar_problema', <String, Object?>{...base, 'p_texto': '$texto\n\n$detalle'}));
  }
}

/// `reportar_fallo_sin_sesion`: el fallo de quien todavía no ha entrado (pantalla «Entrar»). Se abre a todo el
/// mundo, así que no hay sesión que vigilar: no pasa por `vigilarSesion`.
/// Devuelve falso si el servidor puso tope («tope»); cualquier otra respuesta (o ninguna) cuenta como recibido.
Future<bool> reportarFalloSinSesionReal(String detalle, String pantalla, String version) async {
  final Object? r = await servidor.rpc('reportar_fallo_sin_sesion',
      <String, Object?>{'p_detalle': detalle, 'p_pantalla': pantalla, 'p_version': version});
  return r != 'tope';
}

// ---------- Invitar por WhatsApp ----------

/// Por san, el código del enlace personal de cada persona que no ha aceptado (por nombre): se manda en
/// cada `armar_san` para que guardar otra vez no cambie un enlace que ya se envió.
final Map<String, Map<String, String>> codigosConocidos = <String, Map<String, String>>{};

/// Lee los códigos del san una vez por sesión (si ya se leyeron, no llama). Si falla, se sigue sin ellos.
Future<void> _conocerCodigos(String sanId) async {
  if (codigosConocidos.containsKey(sanId)) return;
  try {
    await porInvitarDelSan(sanId);
  } on ErrorDeServidor {
    // Sin la lista, el servidor decide.
  }
}

/// Una persona con la app a la que todavía no se le manda su invitación.
class PorInvitar {
  const PorInvitar(
      {required this.fila, required this.nombre, required this.enlace, required this.telefono, required this.mensaje});

  final String fila;
  final String nombre;
  final String enlace;

  /// Lo que se le manda por WhatsApp o se copia: el motivo y su enlace (`mensajes.dart`).
  final String mensaje;

  /// Vacío si no se tiene su celular.
  final String telefono;
}

/// Las filas a las que ya se les mandó su invitación: las que el servidor dice (`enviada_en`, DB47) más las que se
/// tocaron en esta sesión.
final Set<String> invitacionesEnviadas = <String>{};

/// Verdadero cuando `invitaciones_del_san` ya trae `enviada_en` (el servidor guarda quién recibió su enlace). Si no,
/// «Invitaciones» queda como antes («Sin aceptar»).
bool invitacionesConEnviada = false;

bool _marcarEnviadaNoExiste = false;

/// Anota que a [fila] se le mandó su invitación: la marca al momento y se lo dice al servidor SIN esperarlo (en Safari,
/// abrir WhatsApp no puede ir después de un `await`). Si el servidor aún no tiene la función, no pasa nada.
void marcarEnviada(String fila) {
  invitacionesEnviadas.add(fila);
  if (_marcarEnviadaNoExiste) return;
  () async {
    try {
      await servidor.rpc('marcar_invitacion_enviada', <String, Object?>{'p_miembro': fila});
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) _marcarEnviadaNoExiste = true;
    } catch (_) {}
  }();
}

/// La invitación de la persona de la fila [fila] del san [sanId], con su mensaje (`mensajes.dart`).
PorInvitar porInvitarDeFila(String sanId, String fila, String nombre, String codigo) {
  final String enlace = enlacePersonal(codigo);
  final San? san = sanPorId(sanId);
  Miembro? miembro;
  if (san != null) {
    for (final Participacion p in san.participaciones) {
      if (sanesReales.filaDeMiembro(sanId, p.miembro) == fila) miembro = p.miembro;
    }
  }
  return PorInvitar(
    fila: fila,
    nombre: nombre,
    enlace: enlace,
    telefono: sanesReales.telefonoDeFila(fila),
    mensaje: san == null
        ? tr('Hola {nombre}, te invitan a un san en MiSan. Entra aquí para aceptar: {enlace}', {'nombre': nombre, 'enlace': enlace})
        : mensajeInvitacionDeLaPersona(san, miembro, nombre: nombre, enlace: enlace),
  );
}

/// Quienes tienen la app y siguen sin responder, con su enlace personal (`invitaciones_del_san`).
/// Quien llevas tú (sin la app) no sale: no tiene enlace.
Future<List<PorInvitar>> porInvitarDelSan(String sanId) async {
  final Object? r =
      await vigilarSesion(() => servidor.rpc('invitaciones_del_san', <String, Object?>{'p_san': sanId}));
  final List<PorInvitar> gente = <PorInvitar>[];
  final Map<String, String> codigos = codigosConocidos[sanId] = <String, String>{};
  if (r is List) {
    for (final Object? x in r) {
      if (x is! Map || x['codigo'] == null) continue;
      final String fila = '${x['miembro_id']}';
      if (sanesReales.libro.esSinAppFila(fila)) continue;
      codigos['${x['nombre'] ?? ''}'.trim()] = '${x['codigo']}';
      if (x.containsKey('enviada_en')) {
        invitacionesConEnviada = true;
        if (x['enviada_en'] != null) invitacionesEnviadas.add(fila);
      }
      gente.add(porInvitarDeFila(sanId, fila, '${x['nombre'] ?? ''}', '${x['codigo']}'));
    }
  }
  return gente;
}

// ---------- Enlace general del san ----------

/// El enlace con el que cualquiera entra al san [sanId] (si quien organiza dejó entrar con el enlace).
String enlaceDelSan(String sanId) => enlaceDeInvitacion(claveNormal(sanesReales.claveDe[sanId] ?? ''));

// ---------- Desde Excel ----------

/// El armado de un san recién creado con la gente de Excel. Cada fila con fecha pide ese turno si la fecha
/// es del san y todavía tiene lugar; si no, la persona queda sin turno y se dice por qué en [avisos]. Sin
/// fecha, la persona queda sin turno (se reparte como siempre). Quien organiza, si va en la lista, lleva los
/// números de su fila. Nulo si el san todavía no está leído.
///
/// 0.33.0: quien lleva más números de los que cobra una fecha cobra en varias fechas: la fecha de su fila es
/// la de UNO de sus turnos (pedido, de hasta lo que cobra una fecha) y el resto queda sin fecha. Con [aMano]
/// (san con fechas a mano) la app coloca después a todos los que quedaron sin fecha ([Armado.acomodar]).
///
/// 0.34.0: con [fechas] (las de un san a la medida) el armado usa esas fechas exactas.
Armado? armadoDeExcel(String sanId, DatosExcel d, List<String> avisos, {bool aMano = false, List<DateTime>? fechas}) {
  final San? san = sanesReales.sanParaArmar(sanId);
  if (san == null) return null;
  Armado a = armadoInicial(san);
  if (fechas != null) a = a.conFechas(fechas);
  for (int fi = 0; fi < d.filas.length; fi++) {
    final FilaImportada f = d.filas[fi];
    int? u = f.unidades;
    if (u == null || u <= 0) continue;
    if (a.escala == 1) {
      if (u.isOdd) {
        avisos.add(tr('{nombre}: el medio número no cabe en este san.', {'nombre': f.nombre}));
        continue;
      }
      u ~/= 2;
    }
    // Lo que va en la fecha pedida: un turno, de hasta lo que cobra una fecha.
    final int turno = u > a.porFecha ? a.porFecha : u;
    int? fecha;
    final DateTime? df = f.fecha;
    if (df != null) {
      final int i = a.fechas.indexWhere((DateTime x) => x.year == df.year && x.month == df.month && x.day == df.day);
      if (i < 0) {
        avisos.add(tr('A {nombre} no se le puso el {fechaCorta}: no es una fecha de este san.', {'nombre': f.nombre, 'fechaCorta': fechaCorta(df)}));
      } else if (a.faltanEn(i) < turno) {
        avisos.add(tr('A {nombre} no se le puso el {fechaCorta}: esa fecha ya está llena.', {'nombre': f.nombre, 'fechaCorta': fechaCorta(df)}));
      } else {
        fecha = i;
      }
    } else if (f.pedido != null && a.fechas.isNotEmpty) {
      final int i = f.pedido == 0 ? 0 : a.fechas.length - 1;
      if (a.faltanEn(i) >= turno) fecha = i;
    }
    String? id;
    if (fi == d.yoFila && a.organizaId != null) {
      id = a.organizaId;
      // Sus números (todos sin fecha) y, si pidió fecha, uno de sus turnos ahí.
      a = a.quitarPuestos(id!).cambiarTotal(id, u);
    } else {
      try {
        final (Armado b, String nuevo) = a.agregar(miembroImportado(f.nombre, f.telefonoOk), u, sinApp: !d.conEnlace);
        a = b;
        id = nuevo;
      } catch (_) {
        avisos.add(tr('No pudimos poner a {nombre}: agrégala desde aquí.', {'nombre': f.nombre}));
        continue;
      }
    }
    if (fecha != null) a = a.colocar(id, fecha, numeros: turno, pedido: true);
  }
  // Quien organiza no está en la lista: lleva sus números aparte (el cupo ya los cuenta).
  final int? mis = d.misUnidades;
  if (d.yoFila == null && mis != null && a.organizaId != null) {
    final String yoId = a.organizaId!;
    if (a.numerosDe(yoId) != mis && (aMano || mis <= a.porFecha)) {
      final int? suFecha = a.fechaDe(yoId);
      a = a.quitarPuestos(yoId).cambiarTotal(yoId, mis);
      if (suFecha != null && mis <= a.porFecha) a = a.colocar(yoId, suFecha, pedido: true);
    }
  }
  // Con fechas a mano, la app pone a los demás en las fechas libres (las del Excel se respetan).
  if (aMano && a.sinFecha.isNotEmpty) a = a.acomodar(semilla: san.clave ?? 'AAAA-AAAA').armado;
  return a;
}

// ---------- Gente que ya existe en el servidor (0.31.0) ----------

/// La fila del servidor de cada persona de [a] que ya existe allá (con enlace o aceptada): por su `filaId` o,
/// si viene del servidor, por su miembro. Quien organiza y a quien llevas tú no tienen.
Map<String, String> filasDelServidor(String sanId, Armado a) => <String, String>{
      for (final PersonaArmada p in a.personas)
        if (p.id != a.organizaId && !p.sinApp)
          if ((p.filaId ?? sanesReales.filaDeMiembro(sanId, p.miembro)) != null)
            p.id: (p.filaId ?? sanesReales.filaDeMiembro(sanId, p.miembro))!,
    };

/// [a] con el `filaId` puesto a quienes ya existen en el servidor.
Armado conFilasDelServidor(String sanId, Armado a) {
  final Map<String, String> f = filasDelServidor(sanId, a);
  Armado r = a;
  for (final PersonaArmada p in a.personas) {
    final String? fila = f[p.id];
    if (fila != null && p.filaId != fila) r = r.conPersona(p.copiar(filaId: fila));
  }
  return r;
}

/// Lo que crea `agregar_enlace`: la fila y el código de su enlace personal.
class EnlaceNuevo {
  const EnlaceNuevo(this.fila, this.codigo, this.nombre);

  final String fila;
  final String codigo;

  /// «Invitación n» o lo que se puso en «¿Para quién es?».
  final String nombre;
}

/// Agrega ya, en el servidor, a alguien con su enlace: reserva sus [numeros] (los del servidor, 1 = un número).
/// Si falla, nada se agregó y el error es el del servidor.
Future<EnlaceNuevo> agregarEnlaceReal(String sanId, num numeros, {String? para}) async {
  final String? p = para == null || para.trim().isEmpty ? null : para.trim();
  final Object? r = await _llamarYLeer(
      'agregar_enlace', <String, Object?>{'p_san': sanId, 'p_numeros': numeros, if (p != null) 'p_para': p});
  final Object? fila = r is List && r.isNotEmpty ? r.first : r;
  if (fila is! Map || fila['miembro_id'] == null || fila['codigo'] == null) {
    throw ErrorDeServidor('No pudimos crear el enlace. Prueba otra vez.');
  }
  final String id = '${fila['miembro_id']}';
  final String codigo = '${fila['codigo']}';
  String nombre = p ?? '';
  if (nombre.isEmpty) {
    for (final ({String fila, String nombre, String estado}) g in sanesReales.genteDe(sanId)) {
      if (g.fila == id) nombre = g.nombre;
    }
  }
  if (nombre.isEmpty) nombre = 'Invitación'; // idiomas: no (como el «Invitación 2» del servidor: es un nombre)
  codigosPorFila[id] = codigo;
  (codigosConocidos[sanId] ??= <String, String>{})[nombre] = codigo;
  return EnlaceNuevo(id, codigo, nombre);
}

/// El código del enlace personal de cada fila con enlace (solo en memoria: nunca va al borrador).
final Map<String, String> codigosPorFila = <String, String>{};

/// Lee el servidor y dice, por fila, el estado de quienes ya existen: `invitado`, `activo` o nada si ya no está.
/// También deja en [codigosPorFila] sus códigos. Sin red devuelve nulo (se sigue con lo que hay).
Future<Map<String, ({String estado, String nombre})>?> leerGenteDelServidor(String sanId) async {
  try {
    await recargarTrasGuardar();
    await porInvitarDelSan(sanId);
  } on ErrorDeServidor {
    return null;
  }
  return <String, ({String estado, String nombre})>{
    for (final ({String fila, String nombre, String estado}) g in sanesReales.genteDe(sanId))
      g.fila: (estado: g.estado, nombre: g.nombre),
  };
}

// ---------- 0.42.0: fecha preferida, aviso tras la rifa y números que sobran ----------

int _enteroDe(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

/// Una fecha del san y cuántas personas la prefieren.
class FechaParaPedir {
  const FechaParaPedir({required this.n, required this.fecha, required this.pedidas});

  final int n;
  final DateTime fecha;
  final int pedidas;
}

/// Lo que responde `fechas_para_pedir` al tomar números.
class FechasParaPedir {
  const FechasParaPedir({required this.pideFecha, required this.opciones, required this.fechas});

  final bool pideFecha;

  /// Las cantidades que todavía dejan cuadrar el san, en unidades del modelo; nulo si no aplica.
  final List<int>? opciones;
  final List<FechaParaPedir> fechas;

  /// Se pregunta «¿Cuándo prefieres cobrar?».
  bool get pregunta => pideFecha && fechas.isNotEmpty;
}

/// `fechas_para_pedir` (se ve sin sesión, como `ver_invitacion`). Nulo si no aplica o el servidor aún no la tiene: la
/// invitación funciona como siempre.
Future<FechasParaPedir?> fechasParaPedirReal(String clave, int escala) async {
  try {
    final Object? r = await servidor.rpc('fechas_para_pedir', <String, Object?>{'p_clave': claveOCodigo(clave)});
    if (r is! Map) return null;
    final Object? op = r['opciones'];
    final List<int> opciones = <int>[
      if (op is List)
        for (final Object? x in op) unidadesDe(x, escala),
    ]..sort();
    final Object? f = r['fechas'];
    return FechasParaPedir(
      pideFecha: r['pide_fecha'] == true,
      // Sin ninguna cantidad que cuadre, no se filtra: responde el servidor al entrar.
      opciones: opciones.isEmpty ? null : opciones,
      fechas: <FechaParaPedir>[
        if (f is List)
          for (final Object? x in f)
            if (x is Map && DateTime.tryParse('${x['fecha']}') != null)
              FechaParaPedir(
                  n: _enteroDe(x['n']), fecha: DateTime.tryParse('${x['fecha']}')!, pedidas: _enteroDe(x['pedidas'])),
      ],
    );
  } on ErrorDeServidor {
    return null;
  }
}

/// La fecha que prefiero (`decir_fecha`).
Future<void> decirFechaReal(String sanId, int n) async {
  await vigilarSesion(() => servidor.rpc('decir_fecha', <String, Object?>{'p_san': sanId, 'p_n': n}));
}

/// Lo que pasó con la fecha que pedí en el último sorteo (`mi_sorteo`).
class MiSorteo {
  const MiSorteo({this.pidio, this.salio = false, this.pidieron = 0, this.cabian = 0});

  /// La fecha que pedí: la fecha misma o su número, como la mande el servidor; nulo si no pedí.
  final Object? pidio;
  final bool salio;
  final int pidieron;
  final int cabian;

  /// La fecha que pedí, dadas las [fechas] del san.
  DateTime? fechaPedida(List<DateTime> fechas) {
    final Object? p = pidio;
    if (p == null) return null;
    final DateTime? d = p is String ? DateTime.tryParse(p) : null;
    if (d != null) return d;
    final int n = _enteroDe(p);
    return n >= 1 && n <= fechas.length ? fechas[n - 1] : null;
  }
}

/// Nulo si no hay sorteo, o si el servidor todavía no tiene la función.
Future<MiSorteo?> miSorteoReal(String sanId) async {
  try {
    final Object? r = await vigilarSesion(() => servidor.rpc('mi_sorteo', <String, Object?>{'p_san': sanId}));
    if (r is! Map) return null;
    return MiSorteo(
      pidio: r['pidio_fecha'],
      salio: r['salio'] == true,
      pidieron: _enteroDe(r['pidieron']),
      cabian: _enteroDe(r['cabian']),
    );
  } on ErrorDeServidor catch (e) {
    if (e.sesionVencida) rethrow;
    return null;
  }
}

/// «Ofrecer los que quedan»: devuelve a cuántas personas se les avisó.
Future<int> ofrecerLibresReal(String sanId) async =>
    _enteroDe(await vigilarSesion(() => servidor.rpc('ofrecer_libres', <String, Object?>{'p_san': sanId})));

/// Tomar más números de un san que se está armando ([unidades] de más).
Future<void> tomarMasReal(String sanId, int unidades, int escala) async {
  await _llamarYLeer('tomar_mas', <String, Object?>{'p_san': sanId, 'p_numeros': numerosDelServidor(unidades, escala)});
}

// ---------- Cambiar mis números y «Editar el san» (0.43.0) ----------

/// Como [_llamarYLeer], con 20 s para la llamada. Una vez que el servidor respondió bien ya quedó guardado: si volver
/// a leer falla o tarda, no cuenta como error.
Future<Object?> _guardarYLeer(String funcion, Map<String, Object?> datos) async {
  final Object? r = await vigilarSesion(() => servidor.rpc(funcion, datos)).timeout(const Duration(seconds: 20));
  try {
    await recargarTrasGuardar().timeout(const Duration(seconds: 10));
  } catch (_) {}
  return r;
}

/// `cambiar_mis_numeros`: [unidades] es la cantidad FINAL que queda llevando quien llama.
Future<void> cambiarMisNumerosReal(String sanId, int unidades, int escala) async {
  await _guardarYLeer(
      'cambiar_mis_numeros', <String, Object?>{'p_san': sanId, 'p_numeros': numerosDelServidor(unidades, escala)});
}

/// Lo que se puede editar de un san en formación, con las MISMAS claves y formatos de [datosDeCrear]. Aquí van todas,
/// también las nulas y las falsas: la diferencia entre antes y después es lo que se manda ([cambiosDeEdicion]).
Map<String, Object?> datosEditables(SanNuevo n) {
  final bool porNumeros = n.porNumeros;
  final int escala = n.escala;
  return <String, Object?>{
    'nombre': n.nombre.trim(),
    'cuota': n.cuota,
    'moneda': n.moneda.codigo,
    'frecuencia': n.calendario.frecuencia.name,
    'dias': List<int>.of(n.calendario.dias),
    'primer_pago': fechaIso(n.primerPago),
    'cupo': porNumeros ? numerosDelServidor(n.participantes * n.numerosPorFecha, escala) : n.participantes,
    'numeros_por_fecha': porNumeros ? numerosDelServidor(n.numerosPorFecha, escala) : 1,
    if (porNumeros) 'tope_por_persona': n.sinTope ? null : numerosDelServidor(n.topeNumeros, escala),
    if (porNumeros) 'tope_personas': n.topePersonas,
    if (porNumeros) 'pide_fecha': n.pideFecha && n.orden == OrdenSan.sorteo,
    'ganancia_pct': n.gananciaPct,
    'pago_via': n.pagoVia == PagoVia.organizadora ? 'organizadora' : 'directo',
  };
}

/// Solo las claves de [ahora] que no son iguales a las de [antes]. Si cambia la frecuencia, los días van siempre con
/// ella aunque sean los mismos números (significan otra cosa: día de la semana o del mes).
Map<String, Object?> cambiosDeEdicion(Map<String, Object?> antes, Map<String, Object?> ahora) {
  final bool otraFrecuencia = ahora['frecuencia'] != antes['frecuencia'];
  return <String, Object?>{
    for (final MapEntry<String, Object?> e in ahora.entries)
      if ('${e.value}' != '${antes[e.key]}' || (e.key == 'dias' && otraFrecuencia)) e.key: e.value,
  };
}

/// Los cambios que les avisan a las demás personas del san (nombre, topes y fecha preferida no avisan).
bool cambioQueAvisa(Map<String, Object?> cambios) => const <String>[
      'cuota',
      'moneda',
      'frecuencia',
      'dias',
      'primer_pago',
      'cupo',
      'numeros_por_fecha',
      'ganancia_pct',
      'pago_via',
    ].any(cambios.containsKey);

/// `editar_san`: solo lo que cambió. Devuelve a cuántas personas se les avisó.
Future<int> editarSanReal(String sanId, Map<String, Object?> cambios) async {
  final Object? r = await _guardarYLeer('editar_san', <String, Object?>{'p_san': sanId, 'p': cambios});
  return r is Map ? _enteroDe(r['avisados']) : 0;
}
