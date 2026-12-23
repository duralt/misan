import 'dart:typed_data';

import '../archivos/archivos.dart' show ArchivoElegido, elegirComprobante;
import '../datos.dart' show Moneda;
import '../idioma.dart';
import '../servidor/servidor.dart';
import 'sanes_reales.dart';
import 'opiniones.dart';
import 'sesion_real.dart';

// Los pagos del modo real. Todo sale del servidor: lo que cada quien debe, envió y tiene
// confirmado en cada fecha (vista `estado_cuotas`) y los pagos (`pagos`). Aquí no se calcula
// cuánto debe nadie: si hace falta una cifra nueva, la da el servidor.

const String columnasCuotas = 'san_id,fecha_id,n,fecha,miembro_id,nombre,debe,enviado,confirmado,al_dia,'
    'bruto,cuota_propia,ganancia,neto,cubierto,debe_a_quien_cubrio';
const String columnasCubiertas =
    'id,san_id,fecha_id,deudor_miembro_id,cubre_miembro_id,cobra_miembro_id,monto,estado';
const String columnasSalidas = 'id,san_id,miembro_id,pedida_por,toma_miembro_id,estado';
const String columnasPagos =
    'id,fecha_id,de_miembro_id,para_miembro_id,tipo,monto,estado,captura_path,enviado,cubierta_id,salida_id,division_id,anotado_por,revisado,antes_de_misan';

/// 0.40.0: así se ve lo que ya estaba pagado cuando el san se migró a MiSan (nunca «Confirmado» en una fecha que no fue).
String get textoPagadoAntes => tr('Pagado antes de MiSan');

int _entero(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

DateTime _dia(Object? v) {
  final DateTime d = DateTime.tryParse('$v') ?? DateTime(2000);
  return DateTime(d.year, d.month, d.day);
}

/// Una fila de `estado_cuotas`: cómo va una persona en una fecha.
class CuotaReal {
  const CuotaReal({
    required this.sanId,
    required this.fechaId,
    required this.n,
    required this.fecha,
    required this.miembroId,
    required this.nombre,
    required this.debe,
    required this.enviado,
    required this.confirmado,
    required this.alDia,
    this.bruto = 0,
    this.cuotaPropia = 0,
    this.ganancia = 0,
    this.neto = 0,
    this.cubierto = 0,
    this.debeAQuienCubrio = 0,
  });

  factory CuotaReal.deFila(Map<String, Object?> f) => CuotaReal(
        sanId: '${f['san_id']}',
        fechaId: '${f['fecha_id']}',
        n: _entero(f['n']),
        fecha: _dia(f['fecha']),
        miembroId: '${f['miembro_id']}',
        nombre: '${f['nombre'] ?? ''}',
        debe: _entero(f['debe']),
        enviado: _entero(f['enviado']),
        confirmado: _entero(f['confirmado']),
        alDia: f['al_dia'] == true,
        bruto: _entero(f['bruto']),
        cuotaPropia: _entero(f['cuota_propia']),
        ganancia: _entero(f['ganancia']),
        neto: _entero(f['neto']),
        cubierto: _entero(f['cubierto']),
        debeAQuienCubrio: _entero(f['debe_a_quien_cubrio']),
      );

  final String sanId;
  final String fechaId;
  final int n;
  final DateTime fecha;
  final String miembroId;
  final String nombre;
  final int debe;
  final int enviado;
  final int confirmado;
  final bool alDia;
  final int bruto;
  final int cuotaPropia;
  final int ganancia;
  final int neto;
  final int cubierto;
  final int debeAQuienCubrio;

  /// Lo que todavía no ha mandado (lo enviado espera confirmación). Nunca menos de cero.
  int get porMandar {
    final int f = debe - enviado - confirmado;
    return f < 0 ? 0 : f;
  }

  /// El monto que se enseña de esta cuota: lo que falta por mandar o, si ya se mandó todo, la cuota entera.
  int get montoAPagar => porMandar > 0 ? porMandar : debe;
}

/// Una fila de `pagos`.
class PagoReal {
  const PagoReal({
    required this.id,
    required this.fechaId,
    required this.de,
    required this.para,
    required this.tipo,
    required this.monto,
    required this.estado,
    this.comprobante,
    this.enviado,
    this.enviadoTexto,
    this.cubiertaId,
    this.salidaId,
    this.divisionId,
    this.anotadoPor,
    this.revisado,
    this.antesDeMisan = false,
  });

  factory PagoReal.deFila(Map<String, Object?> f) => PagoReal(
        id: '${f['id']}',
        fechaId: '${f['fecha_id']}',
        de: '${f['de_miembro_id']}',
        para: '${f['para_miembro_id']}',
        tipo: '${f['tipo'] ?? 'cuota'}',
        monto: _entero(f['monto']),
        estado: '${f['estado'] ?? ''}',
        comprobante: f['captura_path'] as String?,
        enviado: DateTime.tryParse('${f['enviado']}')?.toLocal(),
        enviadoTexto: f['enviado'] == null ? null : '${f['enviado']}',
        cubiertaId: f['cubierta_id'] as String?,
        salidaId: f['salida_id'] as String?,
        divisionId: f['division_id'] as String?,
        anotadoPor: f['anotado_por'] as String?,
        revisado: f['revisado'] == null ? null : DateTime.tryParse('${f['revisado']}')?.toLocal(),
        antesDeMisan: f['antes_de_misan'] == true,
      );

  /// 0.40.0: un pago de antes de migrar el san a MiSan: ya estaba pagado afuera; no pide comprobante, no está «por
  /// confirmar» y no se puede rechazar.
  final bool antesDeMisan;

  final String id;
  final String fechaId;
  final String de;
  final String para;

  /// cuota, ganancia, devolucion, traspaso.
  final String tipo;
  final int monto;

  /// enviado, confirmado, no_llego, rechazado, pendiente.
  final String estado;
  final String? comprobante;
  final DateTime? enviado;

  /// El momento del envío tal como lo da el servidor (lo que se vio al confirmar).
  final String? enviadoTexto;
  final String? cubiertaId;
  final String? salidaId;

  /// La división de número a la que paga (si es de una).
  final String? divisionId;

  /// La persona (cuenta) de quien organiza si anotó este pago por alguien sin la app.
  final String? anotadoPor;

  /// Cuándo lo revisó quien recibe (si la lectura lo trae).
  final DateTime? revisado;
}

/// Un pedido de salida a mitad del san (tabla `salidas`).
class SalidaReal {
  const SalidaReal({
    required this.id,
    required this.sanId,
    required this.miembro,
    required this.pedidaPor,
    required this.toma,
    required this.estado,
    this.pedidaPorOrganiza,
    this.saleNombre,
    this.tomaNombre,
    this.monto,
    this.devuelto,
    this.falta,
  });

  /// Una fila de `ver_salidas` (con nombres y la cuenta de lo que se devuelve).
  factory SalidaReal.deVista(String sanId, Map<String, Object?> f) => SalidaReal(
        id: '${f['salida_id']}',
        sanId: sanId,
        miembro: '${f['sale_miembro_id']}',
        pedidaPor: null,
        toma: f['toma_miembro_id'] as String?,
        estado: '${f['estado'] ?? 'buscando'}',
        pedidaPorOrganiza: f['pedida_por_organiza'] is bool ? f['pedida_por_organiza']! as bool : null,
        saleNombre: f['sale_nombre'] as String?,
        tomaNombre: f['toma_nombre'] as String?,
        monto: f['monto'] == null ? null : _entero(f['monto']),
        devuelto: f['devuelto'] == null ? null : _entero(f['devuelto']),
        falta: f['falta'] == null ? null : _entero(f['falta']),
      );

  factory SalidaReal.deFila(Map<String, Object?> f) => SalidaReal(
        id: '${f['id']}',
        sanId: '${f['san_id']}',
        miembro: '${f['miembro_id']}',
        pedidaPor: f['pedida_por'] as String?,
        toma: f['toma_miembro_id'] as String?,
        estado: '${f['estado'] ?? 'buscando'}',
      );

  final String id;
  final String sanId;

  /// Quien sale.
  final String miembro;
  final String? pedidaPor;

  /// Quien toma el número (nulo mientras se busca).
  final String? toma;

  /// buscando, esperando_persona, por_devolver, aplicada, cancelada o rechazada.
  final String estado;

  /// De `ver_salidas`: si la pidió quien organiza (nulo si se leyó la tabla).
  final bool? pedidaPorOrganiza;
  final String? saleNombre;
  final String? tomaNombre;

  /// Lo que puso quien sale, lo devuelto y lo que falta (nulos si el servidor no lo da a esta persona).
  final int? monto;
  final int? devuelto;
  final int? falta;

  bool get abierta => estado == 'buscando' || estado == 'esperando_persona' || estado == 'por_devolver';
}

/// Una cuota que cubrió quien organiza («La cubro yo»): quien debía le paga a quien cubrió.
class CubiertaReal {
  const CubiertaReal({
    required this.id,
    required this.sanId,
    required this.fechaId,
    required this.deudor,
    required this.cubre,
    required this.monto,
    required this.estado,
  });

  factory CubiertaReal.deFila(Map<String, Object?> f) => CubiertaReal(
        id: '${f['id']}',
        sanId: '${f['san_id']}',
        fechaId: '${f['fecha_id']}',
        deudor: '${f['deudor_miembro_id']}',
        cubre: '${f['cubre_miembro_id']}',
        monto: _entero(f['monto']),
        estado: '${f['estado'] ?? 'abierta'}',
      );

  final String id;
  final String sanId;
  final String fechaId;
  final String deudor;
  final String cubre;
  final int monto;

  /// abierta o saldada.
  final String estado;
}

/// «Enviado, falta que confirme», «Confirmado», «No llegó»…
String textoEstadoPago(String estado) {
  switch (estado) {
    case 'confirmado':
      return tr('Confirmado');
    case 'no_llego':
      return tr('No llegó: vuelve a enviarlo');
    case 'rechazado':
      return tr('Rechazado');
    case 'pendiente':
      return tr('Pendiente');
    default:
      return tr('Enviado, falta que lo confirmen');
  }
}

/// El libro del modo real: cuotas y pagos leídos del servidor.
class LibroReal {
  LibroReal({
    required this.cuotas,
    required this.pagos,
    required this.miembros,
    required this.cobros,
    required this.fechas,
    this.cubiertas = const <CubiertaReal>[],
    this.salidas = const <SalidaReal>[],
  });

  static final LibroReal vacio = LibroReal(
    cuotas: const <CuotaReal>[],
    pagos: const <PagoReal>[],
    miembros: const <Map<String, Object?>>[],
    cobros: const <Map<String, Object?>>[],
    fechas: const <Map<String, Object?>>[],
  );

  final List<CuotaReal> cuotas;
  final List<PagoReal> pagos;
  final List<Map<String, Object?>> miembros;
  final List<Map<String, Object?>> cobros;
  final List<Map<String, Object?>> fechas;
  final List<CubiertaReal> cubiertas;
  final List<SalidaReal> salidas;

  SalidaReal? salida(String id) {
    for (final SalidaReal x in salidas) {
      if (x.id == id) return x;
    }
    return null;
  }

  /// La salida abierta de [miembro], o nula.
  SalidaReal? salidaAbiertaDe(String miembro) {
    for (final SalidaReal x in salidas) {
      if (x.miembro == miembro && x.abierta) return x;
    }
    return null;
  }

  /// Las salidas abiertas que me tocan: las de mis sanes si organizo, la mía o la que me proponen tomar.
  List<SalidaReal> misSalidasAbiertas() {
    final Set<String> mias = misFilas;
    return <SalidaReal>[
      for (final SalidaReal x in salidas)
        if (x.abierta &&
            (mias.contains(x.miembro) ||
                (x.toma != null && mias.contains(x.toma)) ||
                (filaOrganiza(x.sanId) != null && mias.contains(filaOrganiza(x.sanId)))))
          x,
    ];
  }

  /// Los pagos de devolución de [salidaId].
  List<PagoReal> pagosDeSalida(String salidaId) => <PagoReal>[
        for (final PagoReal p in pagos)
          if (p.salidaId == salidaId) p,
      ];

  /// Las cuotas mías que cubrió quien organiza y todavía no le devuelvo.
  List<CubiertaReal> misCubiertasAbiertas() {
    final Set<String> mias = misFilas;
    return <CubiertaReal>[
      for (final CubiertaReal c in cubiertas)
        if (mias.contains(c.deudor) && c.estado == 'abierta') c,
    ];
  }

  /// La devolución que ya mandé de [c] (pago de mí a quien cubrió, enviado o confirmado), o nula.
  PagoReal? devolucionDe(CubiertaReal c) {
    for (final PagoReal p in pagos) {
      if (p.cubiertaId == c.id && p.de == c.deudor && p.para == c.cubre) return p;
    }
    return null;
  }

  /// Si la fila [id] es de una persona sin la app (`miembros.sin_app`).
  bool esSinAppFila(String id) {
    for (final Map<String, Object?> m in miembros) {
      if ('${m['id']}' == id) return m['sin_app'] == true;
    }
    return false;
  }

  /// El nombre de quien anotó [p] (quien organiza en ese san), o nulo si no lo anotó nadie.
  String? nombreDeQuienAnoto(PagoReal p) {
    final String? persona = p.anotadoPor;
    if (persona == null) return null;
    final String? san = sanDeFecha(p.fechaId);
    for (final Map<String, Object?> m in miembros) {
      if (m['persona_id'] == persona && '${m['san_id']}' == san) return '${m['nombre']}';
    }
    return '';
  }

  /// Mi fila de miembro en [sanId] (la de la persona de la sesión), o nula.
  String? miFila(String sanId) {
    final String? yo = sesionReal.actual?.personaId;
    for (final Map<String, Object?> m in miembros) {
      if ('${m['san_id']}' == sanId && m['persona_id'] == yo && yo != null) return '${m['id']}';
    }
    return null;
  }

  /// Todas mis filas de miembro (una por san).
  Set<String> get misFilas {
    final String? yo = sesionReal.actual?.personaId;
    return <String>{
      for (final Map<String, Object?> m in miembros)
        if (yo != null && m['persona_id'] == yo) '${m['id']}',
    };
  }

  String? filaOrganiza(String sanId) {
    for (final Map<String, Object?> m in miembros) {
      if ('${m['san_id']}' == sanId && m['rol'] == 'organizadora') return '${m['id']}';
    }
    return null;
  }

  String nombreDe(String fila) {
    for (final Map<String, Object?> m in miembros) {
      if ('${m['id']}' == fila) return '${m['nombre'] ?? ''}';
    }
    return '';
  }

  String? sanDeFecha(String fechaId) {
    for (final Map<String, Object?> f in fechas) {
      if ('${f['id']}' == fechaId) return '${f['san_id']}';
    }
    return null;
  }

  DateTime? diaDeFecha(String fechaId) {
    for (final Map<String, Object?> f in fechas) {
      if ('${f['id']}' == fechaId) return _dia(f['fecha']);
    }
    return null;
  }

  CuotaReal? cuota(String fechaId, String fila) {
    for (final CuotaReal c in cuotas) {
      if (c.fechaId == fechaId && c.miembroId == fila) return c;
    }
    return null;
  }

  /// A quién se le paga en [fechaId]: a quien cobra directo, o a quien organiza si cobra por
  /// ella (la misma regla de `pagar_a` del servidor). Sin [yo] y sin repetidos.
  List<String> aQuienPagar(String fechaId, String? yo) {
    final String? san = sanDeFecha(fechaId);
    final String? org = san == null ? null : filaOrganiza(san);
    final List<String> r = <String>[];
    for (final Map<String, Object?> c in cobros) {
      if ('${c['fecha_id']}' != fechaId) continue;
      final String para = c['via'] == 'organizadora' && org != null ? org : '${c['miembro_id']}';
      if (para != yo && !r.contains(para)) r.add(para);
    }
    return r;
  }

  /// Mis cuotas que faltan (no al día), de la más vieja a la más nueva, en sanes que andan.
  List<CuotaReal> misPorPagar(bool Function(String sanId) anda) {
    final Set<String> mias = misFilas;
    return <CuotaReal>[
      for (final CuotaReal c in cuotas)
        if (mias.contains(c.miembroId) && anda(c.sanId) && !c.alDia && c.debe > 0) c,
    ]..sort((CuotaReal a, CuotaReal b) => a.fecha.compareTo(b.fecha));
  }

  /// Mis cuotas que faltan, separadas en «para ahora» y «más adelante» (ver [separarParaAhora]).
  ({List<CuotaReal> ahora, List<CuotaReal> masAdelante}) misCuotasParaAhora(
          bool Function(String sanId) anda, DateTime hoy) =>
      separarParaAhora(misPorPagar(anda), hoy);

  /// Las fechas futuras en que cobro (en sanes que andan): ahí no pago, la cuota ya viene descontada.
  /// Salen de las mismas filas de cuotas del servidor (la fila de quien cobra tiene `bruto` y no debe nada).
  List<CuotaReal> misCobrosPorVenir(bool Function(String sanId) anda, DateTime hoy) {
    final Set<String> mias = misFilas;
    final DateTime dia = DateTime(hoy.year, hoy.month, hoy.day);
    return <CuotaReal>[
      for (final CuotaReal c in cuotas)
        if (mias.contains(c.miembroId) && anda(c.sanId) && c.debe == 0 && c.bruto > 0 && c.fecha.isAfter(dia)) c,
    ]..sort((CuotaReal a, CuotaReal b) => a.fecha.compareTo(b.fecha));
  }

  /// Los pagos que me mandaron y esperan que los confirme.
  List<PagoReal> porConfirmar() {
    final Set<String> mias = misFilas;
    return <PagoReal>[
      for (final PagoReal p in pagos)
        if (mias.contains(p.para) && p.estado == 'enviado') p,
    ];
  }

  /// 0.40.0: la cuota de [miembroId] en [fechaId] se pagó antes de migrar el san a MiSan.
  bool pagadoAntesDeMisan(String fechaId, String miembroId) {
    for (final PagoReal p in pagos) {
      if (p.antesDeMisan && p.tipo == 'cuota' && p.fechaId == fechaId && p.de == miembroId) return true;
    }
    return false;
  }

  /// 0.40.0: el pago [pagoId] es de antes de migrar el san a MiSan.
  bool esAntesDeMisan(String? pagoId) {
    if (pagoId == null) return false;
    for (final PagoReal p in pagos) {
      if (p.id == pagoId) return p.antesDeMisan;
    }
    return false;
  }

  /// Mi pago de [tipo] a [para] en [fechaId] (sin los de cubiertas), o nulo.
  PagoReal? miPago(String fechaId, String de, String para, {String tipo = 'cuota'}) {
    for (final PagoReal p in pagos) {
      if (p.fechaId == fechaId && p.de == de && p.para == para && p.tipo == tipo && p.cubiertaId == null) {
        return p;
      }
    }
    return null;
  }
}

/// Lee cuotas y pagos (se llama dentro de la carga de los sanes).
Future<({List<CuotaReal> cuotas, List<PagoReal> pagos, List<CubiertaReal> cubiertas, List<SalidaReal> salidas})>
    leerLibroReal({List<String> sanIds = const <String>[]}) async {
  final List<Map<String, Object?>> c =
      await vigilarSesion(() => servidor.leer('estado_cuotas', columnas: columnasCuotas));
  final List<Map<String, Object?>> p = await vigilarSesion(() => servidor.leer('pagos', columnas: columnasPagos));
  final List<Map<String, Object?>> u =
      await vigilarSesion(() => servidor.leer('cubiertas', columnas: columnasCubiertas));
  final List<SalidaReal>? vistas = await _verSalidas(sanIds);
  final List<Map<String, Object?>> x = vistas != null
      ? const <Map<String, Object?>>[]
      : await vigilarSesion(() => servidor.leer('salidas', columnas: columnasSalidas));
  return (
    cuotas: <CuotaReal>[for (final Map<String, Object?> f in c) CuotaReal.deFila(f)],
    pagos: <PagoReal>[for (final Map<String, Object?> f in p) PagoReal.deFila(f)],
    cubiertas: <CubiertaReal>[for (final Map<String, Object?> f in u) CubiertaReal.deFila(f)],
    salidas: vistas ?? <SalidaReal>[for (final Map<String, Object?> f in x) SalidaReal.deFila(f)],
  );
}

// ---------- Acciones (UNA llamada cada una y volver a leer) ----------

/// Para las pruebas: cómo se elige el comprobante (en la web, el selector de fotos).
Future<ArchivoElegido?> Function() elegirComprobanteReal = elegirComprobante;

Future<Object?> _llamar(String funcion, Map<String, Object?> datos) async {
  final Object? r = await vigilarSesion(() => servidor.rpc(funcion, datos));
  await recargarTrasGuardar();
  return r;
}

/// Sube el comprobante (si hay) y devuelve su ruta.
Future<String?> subirComprobante(Uint8List? bytes) async {
  if (bytes == null) return null;
  return vigilarSesion(() => servidor.subirCaptura(bytes, 'jpg'));
}

/// Lo mismo que dice el servidor cuando nadie ha dicho cómo va a cobrar.
String get textoSinCuentaDeCobro => tr('Todavía no puso su cuenta de cobro');

/// La cuenta de quien cobra, tapada por el servidor.
Future<Map<String, Object?>> cuentaParaPagar(String fechaId, String para) async {
  final Object? r = await vigilarSesion(
      () => servidor.rpc('cuenta_para_pagar', <String, Object?>{'p_fecha': fechaId, 'p_para_miembro': para}));
  final Object? fila = r is List ? (r.isEmpty ? null : r.first) : r;
  if (fila is! Map) throw ErrorDeServidor(textoSinCuentaDeCobro);
  return Map<String, Object?>.from(fila);
}

Future<void> enviarPagoReal(String fechaId, String para, int monto, Uint8List? comprobante) async {
  if (monto <= 0) throw ErrorDeServidor(tr('Escribe cuánto mandaste.'));
  final String? ruta = await subirComprobante(comprobante);
  await _llamar('enviar_pago', <String, Object?>{
    'p_fecha': fechaId,
    'p_para_miembro': para,
    'p_monto': monto,
    'p_captura_path': ruta,
  });
  opiniones.momentoBueno('cuota_pagada');
}

/// «Me llegó» (confirmado) o «No llegó» (no_llego).
/// Confirmar o decir que no llegó (`revisar_pago`), con el envío que se vio en pantalla (`p_visto`,
/// el texto tal cual llegó). Si el pago cambió, el servidor lo dice: se vuelve a leer y se enseña el
/// mensaje; no se reintenta.
Future<void> revisarPagoReal(PagoReal pago, bool llego) async {
  try {
    await vigilarSesion(() => servidor.rpc('revisar_pago', <String, Object?>{
          'p_pago': pago.id,
          'p_estado': llego ? 'confirmado' : 'no_llego',
          'p_visto': pago.enviadoTexto,
        }));
  } on ErrorDeServidor catch (e) {
    if (!e.sesionVencida && e.original.startsWith('Ese pago cambió')) await recargarTrasGuardar();
    rethrow;
  }
  await recargarTrasGuardar();
  if (llego) opiniones.momentoBueno('pago_confirmado');
}

/// El monto escrito a mano: solo pesos enteros (dígitos). Nulo si trae punto, coma, letras o está vacío.
int? montoEnPesos(String texto) {
  final String t = texto.trim();
  if (!RegExp(r'^[0-9]+$').hasMatch(t)) return null;
  return int.tryParse(t);
}

Future<void> enviarGananciaReal(String fechaId, Uint8List? comprobante) async {
  final String? ruta = await subirComprobante(comprobante);
  await _llamar('enviar_ganancia', <String, Object?>{'p_fecha': fechaId, 'p_captura_path': ruta});
}

/// Mi cuenta de cobro tal como está en el servidor (nula si no la he puesto).
Future<Map<String, Object?>?> miCuentaReal() async {
  final String? yo = sesionReal.actual?.personaId;
  if (yo == null) throw ErrorDeServidor(tr('Tu sesión venció. Entra otra vez.'), sesionVencida: true);
  final List<Map<String, Object?>> f = await vigilarSesion(() => servidor.leer('cuentas_cobro',
      columnas: 'banco,tipo,numero,titular,documento', iguales: <String, Object?>{'persona_id': yo}));
  return f.isEmpty ? null : f.first;
}

Future<void> guardarMiCuentaReal(Map<String, Object?> fila) async {
  await vigilarSesion(() => servidor.guardarCuentaCobro(fila));
}

Future<String> enlaceDeComprobante(String ruta) => vigilarSesion(() => servidor.enlaceCaptura(ruta));

// ---------- «La cubro yo» y cuadre ----------

/// Quien organiza cubre la cuota de [miembro] en [fechaId] (`cubrir_cuota`).
Future<void> cubrirCuotaReal(String fechaId, String miembro) async {
  await _llamar('cubrir_cuota', <String, Object?>{'p_fecha': fechaId, 'p_miembro': miembro});
}

/// Quien debía le devuelve a quien cubrió (`devolver_cubierta`).
Future<void> devolverCubiertaReal(String cubiertaId, Uint8List? comprobante) async {
  final String? ruta = await subirComprobante(comprobante);
  await _llamar('devolver_cubierta', <String, Object?>{'p_cubierta': cubiertaId, 'p_captura_path': ruta});
}

/// Una fila del cuadre tal como la da el servidor.
class FilaCuadreReal {
  const FilaCuadreReal({
    required this.miembro,
    required this.nombre,
    required this.pagado,
    required this.cobrado,
    required this.debiaPagar,
    required this.debiaCobrar,
    required this.saldo,
  });

  factory FilaCuadreReal.deFila(Map<String, Object?> f) => FilaCuadreReal(
        miembro: '${f['miembro_id']}',
        nombre: '${f['nombre'] ?? ''}',
        pagado: _entero(f['pagado']),
        cobrado: _entero(f['cobrado']),
        debiaPagar: _entero(f['debia_pagar']),
        debiaCobrar: _entero(f['debia_cobrar']),
        saldo: _entero(f['saldo']),
      );

  final String miembro;
  final String nombre;
  final int pagado;
  final int cobrado;
  final int debiaPagar;
  final int debiaCobrar;

  /// Positivo: debe; negativo: le deben; cero: al día.
  final int saldo;
}

/// El cuadre del san: entero (`cuadre_san`, quien organiza) o el mío (`mi_cuadre`).
Future<List<FilaCuadreReal>> cuadreReal(String sanId, {required bool completo}) async {
  final Object? r = await vigilarSesion(
      () => servidor.rpc(completo ? 'cuadre_san' : 'mi_cuadre', <String, Object?>{'p_san': sanId}));
  return <FilaCuadreReal>[
    if (r is List)
      for (final Object? x in r)
        if (x is Map) FilaCuadreReal.deFila(Map<String, Object?>.from(x)),
  ];
}

// ---------- Salir a mitad ----------

/// Pedir salir (sin [miembro]) o sacar a [miembro] (quien organiza): `pedir_salida`. Devuelve el id.
Future<String?> pedirSalidaReal(String sanId, {String? miembro}) async {
  final Object? r = await _llamar('pedir_salida', <String, Object?>{
    'p_san': sanId,
    if (miembro != null) 'p_miembro': miembro,
  });
  return r is String ? r : null;
}

/// «Lo tomo yo» (sin nombre ni celular) o una persona nueva: `tomar_numero`.
Future<void> tomarNumeroReal(String salidaId, {String? nombre, String? telefono}) async {
  await _llamar('tomar_numero', <String, Object?>{
    'p_salida': salidaId,
    if (nombre != null) 'p_nombre': nombre,
    if (telefono != null) 'p_telefono': telefono,
  });
}

/// Quien proponen para tomar el número dice sí o no: `responder_salida`.
Future<void> responderSalidaReal(String salidaId, bool acepta) async {
  await _llamar('responder_salida', <String, Object?>{'p_salida': salidaId, 'p_acepta': acepta});
}

/// Cuánto se devuelve a quien sale, lo devuelto y lo que falta (`cuenta_de_salida`).
Future<({int monto, int devuelto, int falta})?> cuentaDeSalidaReal(String salidaId) async {
  final Object? r = await vigilarSesion(() => servidor.rpc('cuenta_de_salida', <String, Object?>{'p_salida': salidaId}));
  final Object? f = r is List ? (r.isEmpty ? null : r.first) : r;
  if (f is! Map) return null;
  return (monto: _entero(f['monto']), devuelto: _entero(f['devuelto']), falta: _entero(f['falta']));
}

/// Quien toma el número le devuelve a quien sale (`pagar_devolucion`), con comprobante si lo hay.
Future<void> pagarDevolucionReal(String salidaId, int monto, Uint8List? comprobante) async {
  final String? ruta = await subirComprobante(comprobante);
  await _llamar('pagar_devolucion', <String, Object?>{'p_salida': salidaId, 'p_monto': monto, 'p_captura_path': ruta});
}

/// Cancelar la salida (`cancelar_salida`).
Future<void> cancelarSalidaReal(String salidaId) async {
  await _llamar('cancelar_salida', <String, Object?>{'p_salida': salidaId});
}

/// Las salidas de mis sanes con `ver_salidas` (una lectura por san). Nulo si el servidor todavía no
/// tiene esa función: entonces se lee la tabla como antes.
Future<List<SalidaReal>?> _verSalidas(List<String> sanIds) async {
  final List<SalidaReal> r = <SalidaReal>[];
  for (final String san in sanIds) {
    final Object? x;
    try {
      x = await vigilarSesion(() => servidor.rpc('ver_salidas', <String, Object?>{'p_san': san}));
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) return null;
      rethrow;
    }
    if (x is! List) return null;
    for (final Object? f in x) {
      if (f is Map) r.add(SalidaReal.deVista(san, Map<String, Object?>.from(f)));
    }
  }
  return sanIds.isEmpty ? null : r;
}

// ---------- Lo que pago en una fecha (`mis_pagos_de_fecha`) ----------

/// Un pago que me toca en una fecha, tal como lo liquida el servidor.
class MiPagoDeFecha {
  const MiPagoDeFecha({
    required this.para,
    required this.nombre,
    required this.monto,
    required this.estado,
    required this.via,
    this.cubiertaPor,
    this.propio = false,
    this.revisado,
  });

  factory MiPagoDeFecha.deFila(Map<String, Object?> f) => MiPagoDeFecha(
        para: '${f['para_miembro_id']}',
        nombre: '${f['para_nombre'] ?? ''}',
        monto: _entero(f['monto']),
        estado: '${f['estado'] ?? 'pendiente'}',
        via: '${f['via'] ?? 'directo'}',
        cubiertaPor: f['cubierta_por'] as String?,
        propio: f['propio'] == true,
        revisado: f['revisado'] == null ? null : DateTime.tryParse('${f['revisado']}')?.toLocal(),
      );

  /// Cuándo lo revisó quien recibe, si la lectura lo trae.
  final DateTime? revisado;

  final String para;
  final String nombre;
  final int monto;

  /// pendiente (sin pago), enviado, confirmado, no_llego o rechazado.
  final String estado;
  final String via;

  /// Si quien organiza cubrió esta parte: su nombre (se le paga a esa persona).
  final String? cubiertaPor;

  /// La persona que cobra la llevo yo (sin la app): no hay a quién enviarle nada; se anota entregada.
  final bool propio;
}

/// Lo que me toca pagar en [fechaId], una fila por pago, tal como lo liquida el servidor.
Future<List<MiPagoDeFecha>> misPagosDeFechaReal(String fechaId) async {
  final Object? r =
      await vigilarSesion(() => servidor.rpc('mis_pagos_de_fecha', <String, Object?>{'p_fecha': fechaId}));
  if (r is! List) return const <MiPagoDeFecha>[];
  return <MiPagoDeFecha>[
    for (final Object? f in r)
      if (f is Map) MiPagoDeFecha.deFila(Map<String, Object?>.from(f)),
  ];
}

/// La cuenta de quien recibe una devolución (`cuenta_para_devolver`): de una salida o de una cuota
/// cubierta. Nula si no la tiene guardada o si el servidor todavía no tiene la función.
Future<Map<String, Object?>?> cuentaParaDevolverReal({String? salida, String? cubierta, String? division}) async {
  final Object? r;
  try {
    r = await vigilarSesion(() => servidor.rpc('cuenta_para_devolver', <String, Object?>{
          if (salida != null) 'p_salida': salida,
          if (cubierta != null) 'p_cubierta': cubierta,
          if (division != null) 'p_division': division,
        }));
  } on ErrorDeServidor catch (e) {
    if (e.funcionNoExiste) return null;
    rethrow;
  }
  final Object? f = r is List ? (r.isEmpty ? null : r.first) : r;
  return f is Map ? Map<String, Object?>.from(f) : null;
}

/// Lo que me llega en mi cobro de [fechaId] (`lo_que_te_llega`): neto, recibido y por confirmar.
/// Nulo si el servidor todavía no lo da.
Future<({int neto, int ganancia, int? recibido, int? porConfirmar})?> loQueTeLlegaReal(
    String fechaId, String miembroId) async {
  final Object? r;
  try {
    r = await vigilarSesion(
        () => servidor.rpc('lo_que_te_llega', <String, Object?>{'p_fecha': fechaId, 'p_miembro': miembroId}));
  } on ErrorDeServidor catch (e) {
    if (e.funcionNoExiste) return null;
    rethrow;
  }
  final Object? f = r is List ? (r.isEmpty ? null : r.first) : r;
  if (f is! Map) return null;
  return (
    neto: _entero(f['neto']),
    ganancia: _entero(f['ganancia']),
    recibido: f['recibido'] == null ? null : _entero(f['recibido']),
    porConfirmar: f['por_confirmar'] == null ? null : _entero(f['por_confirmar']),
  );
}

/// «Para ahora»: las cuotas sin pagar con fecha de hoy o anterior (vencidas y de hoy). «Más adelante»: el resto,
/// ordenado por fecha. Un solo criterio de fecha: una misma fecha nunca cae en los dos grupos. [cuotas] ya vienen
/// sin las pagadas; el orden de «para ahora» se conserva.
({List<CuotaReal> ahora, List<CuotaReal> masAdelante}) separarParaAhora(List<CuotaReal> cuotas, DateTime hoy) {
  final DateTime dia = DateTime(hoy.year, hoy.month, hoy.day);
  final List<CuotaReal> ahora = <CuotaReal>[for (final CuotaReal c in cuotas) if (!c.fecha.isAfter(dia)) c];
  final List<CuotaReal> luego = <CuotaReal>[for (final CuotaReal c in cuotas) if (c.fecha.isAfter(dia)) c]
    ..sort((CuotaReal a, CuotaReal b) => a.fecha.compareTo(b.fecha));
  return (ahora: ahora, masAdelante: luego);
}


/// `pagos_por_confirmar()`: de los pagos que me toca confirmar, los que traen un comprobante ya usado en otro
/// pago. Devuelve id del pago → dónde se usó (`repetido_donde`, vacío si el servidor no lo dice). Si la
/// función no existe o falla, vacío: la pantalla se ve como antes.
Future<Map<String, String>> pagosRepetidosReal() async {
  try {
    final Object? r = await vigilarSesion(() => servidor.rpc('pagos_por_confirmar'));
    if (r is! List) return const <String, String>{};
    return <String, String>{
      for (final Object? f in r)
        if (f is Map && f['repetido'] == true) '${f['id']}': '${f['repetido_donde'] ?? ''}'.trim(),
    };
  } on ErrorDeServidor catch (e) {
    if (e.sesionVencida) rethrow;
    return const <String, String>{};
  }
}

/// «Este comprobante ya se usó en otro pago (cuota del 15 dic; lo envió otra persona). Revisa en tu banco
/// antes de confirmar.» [donde] es lo que dice el servidor; un « (lo envió otra persona)» al final se
/// presenta con punto y coma, sin paréntesis dobles.
String textoComprobanteRepetido(String donde) {
  String d = donde.trim();
  final RegExp otra = RegExp(r'^(.*?)\s*\((lo envió otra persona)\)$');
  final Match? m = otra.firstMatch(d);
  if (m != null) {
    String antes = m.group(1)!.trim();
    if (antes.startsWith('(') && antes.endsWith(')')) antes = antes.substring(1, antes.length - 1).trim();
    d = antes.isEmpty ? m.group(2)! : '$antes; ${m.group(2)}';
  } else if (d.startsWith('(') && d.endsWith(')') && d.indexOf(')') == d.length - 1) {
    d = d.substring(1, d.length - 1).trim();
  }
  return tr('Este comprobante ya se usó en otro pago{v1}. Revisa en tu banco antes de confirmar.', {'v1': d.isEmpty ? '' : ' ($d)'});
}

// ---------- La comisión de quien organiza ----------

/// En qué va la comisión que quien cobra le pasa a quien organiza.
enum EstadoComision { noLlega, pendiente, enviada, confirmada, noLlego }

/// [pago] es el pago tipo `ganancia` de esa fecha (nulo si no se ha enviado). Si la fecha todavía no llega,
/// no hay nada que enviar.
EstadoComision estadoDeComision({required DateTime fecha, required DateTime hoy, PagoReal? pago}) {
  switch (pago?.estado) {
    case 'enviado':
      return EstadoComision.enviada;
    case 'confirmado':
      return EstadoComision.confirmada;
    case 'no_llego' || 'rechazado':
      return EstadoComision.noLlego;
  }
  final DateTime d = DateTime(fecha.year, fecha.month, fecha.day);
  final DateTime h = DateTime(hoy.year, hoy.month, hoy.day);
  return d.isAfter(h) ? EstadoComision.noLlega : EstadoComision.pendiente;
}

/// El pago tipo `ganancia` de [cobradorFila] en la fecha [fechaId], sea quien sea quien lo mira.
PagoReal? pagoDeComision(LibroReal l, String fechaId, String cobradorFila) {
  for (final PagoReal p in l.pagos) {
    if (p.fechaId == fechaId && p.de == cobradorFila && p.tipo == 'ganancia') return p;
  }
  return null;
}

/// «Tu comisión: RD$3,000 en el san (RD$750 por cobro). Te han mandado RD$750. Ya vencieron RD$1,500 (cobros del 26 nov
/// y 3 dic). Faltan RD$1,500 por venir.» Las cifras cuadran: lo que ya venció más lo que falta por venir es el total.
/// [porCobro] es nulo si no todos los cobros llevan lo mismo; [fechasVencidas] son las fechas cortas de los cobros que
/// ya llegaron. F7 (0.41.0): nunca «RD$0»: sin nada entregado dice «Todavía no te han mandado nada»; y «Todavía no
/// vence ningún cobro» solo si de verdad no ha pasado ninguna fecha ([pasoAlguna]).
String textoTuComision({
  required int total,
  required int entregado,
  required int vencido,
  int? porCobro,
  List<String> fechasVencidas = const <String>[],
  bool pasoAlguna = false,
  required Moneda moneda,
}) {
  final String cuando = fechasVencidas.isEmpty
      ? ''
      : tr(' ({v1} del {v2})', {'v1': fechasVencidas.length == 1 ? tr('cobro') : tr('cobros'), 'v2': fechasVencidas.length == 1 ? fechasVencidas.first : tr('{fechasVencidas} y {fechasVencidas2}', {'fechasVencidas': fechasVencidas.sublist(0, fechasVencidas.length - 1).join(', '), 'fechasVencidas2': fechasVencidas.last})});
  final int porVenir = total > vencido ? total - vencido : 0;
  final String vence = vencido > 0
      ? tr(' Ya vencieron {dinero}{cuando}.', {'dinero': moneda.escribe(vencido), 'cuando': cuando})
      : (pasoAlguna ? '' : tr(' Todavía no vence ningún cobro.'));
  return tr('Tu comisión: {dinero} en el san{v1}. '
      '{v2}'
      '{vence}'
      '{v3}', {'dinero': moneda.escribe(total), 'v1': porCobro == null ? '' : tr(' ({dinero} por cobro)', {'dinero': moneda.escribe(porCobro)}), 'v2': entregado > 0 ? tr('Te han mandado {dinero}.', {'dinero': moneda.escribe(entregado)}) : tr('Todavía no te han mandado nada.'), 'vence': vence, 'v3': porVenir > 0 ? tr(' Faltan {dinero} por venir.', {'dinero': moneda.escribe(porVenir)}) : ''});
}

/// F7: con la comisión que se descuenta al entregar («A mí, y yo entrego»): «Tu comisión: 5 % de cada entrega
/// (RD$300). La descuentas al entregar.»
String textoComisionAlEntregar({required int pct, required int porEntrega, required Moneda moneda}) =>
    tr('Tu comisión: {pct} % de cada entrega{v1}. La descuentas al entregar.', {'pct': pct, 'v1': porEntrega > 0 ? ' (${moneda.escribe(porEntrega)})' : ''});
