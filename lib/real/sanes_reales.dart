import 'package:flutter/foundation.dart';

import '../datos.dart';
import '../servidor/servidor.dart';
import 'persona_real.dart';
import 'sesion_real.dart';

// Los sanes del modo real: se leen del servidor (la base solo deja ver los míos) y se arman con
// el MISMO modelo de la maqueta (`San`, `Miembro`, `Participacion`, `Cobro`), para que las
// pantallas de la maqueta los enseñen tal cual. Aquí no hay reglas de dinero: solo se copian los
// datos del servidor al modelo.

/// Columnas que se leen de cada tabla (las mismas del esquema de `supabase/`).
const String columnasSanes =
    'id,nombre,modalidad,frecuencia,dias,cuota,cupo,numeros_por_fecha,tope_por_persona,pago_via,'
    'gracia_dias,orden,primer_pago,estado,clave,organizadora_id,medios,ganancia_pct,creado';
const String columnasMiembros = 'id,san_id,persona_id,nombre,numeros,rol,estado';
const String columnasFechas = 'id,san_id,n,fecha,entregada';
const String columnasCobros = 'id,fecha_id,miembro_id,numeros,via,pedido';

/// «Ana Pérez» -> «Ana P.»; una sola palabra se queda igual.
String cortoDe(String nombre) {
  final List<String> p = nombre.trim().split(RegExp(r'\s+')).where((String x) => x.isNotEmpty).toList();
  if (p.isEmpty) return '';
  if (p.length == 1) return p.first;
  return '${p.first} ${p.last.substring(0, 1).toUpperCase()}.';
}

/// Una persona del modelo con el nombre que trae el servidor.
Miembro miembroReal({required String id, required String nombre}) => Miembro(
      nombre.trim(),
      cortoDe(nombre),
      inicialesDe(nombre.trim().isEmpty ? '?' : nombre.trim()),
      id: id,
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
}) {
  final List<San> r = <San>[];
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
          : miembroReal(id: persona ?? 'miembro:${m['id']}', nombre: '${m['nombre'] ?? ''}');
    }

    // Las fechas, en su orden, y quién cobra en cada una.
    final List<Map<String, Object?>> susFechas = fechas.where((Map<String, Object?> f) => '${f['san_id']}' == sanId).toList()
      ..sort((Map<String, Object?> a, Map<String, Object?> b) => _entero(a['n']).compareTo(_entero(b['n'])));
    final Map<String, PagoVia> viaDeMiembro = <String, PagoVia>{};
    final List<List<Cobro>> cobrosFijos = <List<Cobro>>[];
    for (final Map<String, Object?> f in susFechas) {
      final List<Cobro> cobran = <Cobro>[];
      for (final Map<String, Object?> c in cobros) {
        if ('${c['fecha_id']}' != '${f['id']}') continue;
        final Miembro? m = porId['${c['miembro_id']}'];
        if (m == null) continue;
        cobran.add(Cobro(m, unidadesDe(c['numeros'], escala)));
        viaDeMiembro['${c['miembro_id']}'] = viaDe(c['via'] as String?);
      }
      cobrosFijos.add(cobran);
    }
    final List<DateTime> fechasFijas = <DateTime>[for (final Map<String, Object?> f in susFechas) _dia(f['fecha'])];
    final List<bool> entregadas = <bool>[for (final Map<String, Object?> f in susFechas) f['entregada'] == true];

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
      frecuencia: frecuencia.name,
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
      modalidad: s['modalidad'] == 'por_numeros' ? ModalidadSan.porNumeros : ModalidadSan.igual,
      pagoVia: viaDe(s['pago_via'] as String?),
      valorNumero: cuota,
      topeNumeros: (tope == null ? cupo : _entero(tope)) * escala,
      numerosPorFecha: porFecha * escala,
      participaciones: gente,
      calendario: Calendario(frecuencia, dias.isEmpty ? <int>[primerPago.day] : dias),
      primerPago: primerPago,
      fechasFijas: fechasFijas,
      cobrosFijos: cobrosFijos,
      escala: escala,
      quienOrganiza: organiza,
      entregadas: entregadas,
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

  bool _vigilando = false;

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  /// Olvida todo (al cerrar o vencer la sesión).
  void limpiar() {
    cargando = false;
    cargado = false;
    error = null;
    persona = null;
    estadoDe.clear();
    claveDe.clear();
    sanesDelServidor = const <San>[];
    yoDelServidor = null;
    notifyListeners();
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
      // Mi persona en el modelo: una sola, la misma en todos los sanes.
      final Miembro mia = miembroReal(id: p.id, nombre: p.nombreCompleto);
      yoDelServidor = mia;
      sanesDelServidor = List<San>.unmodifiable(armarSanes(
        sanes: sanes,
        miembros: miembros,
        fechas: fechas,
        cobros: cobros,
        personaId: p.id,
        yoMismo: mia,
      ));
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

final SanesReales sanesReales = SanesReales();
