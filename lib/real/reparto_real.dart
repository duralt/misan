import '../servidor/servidor.dart';
import 'detalle_cobro.dart' show EstadoDeAporte, FilaDetalleCobro;
import 'sesion_real.dart';

/// Una fila de «¿Quién le paga a quién?»: lo que [deNombre] le paga a [cobraNombre] en una fecha.
/// Son los campos de `reparto_del_san`.
class FilaReparto {
  const FilaReparto({
    required this.fechaId,
    required this.n,
    required this.fecha,
    required this.cobraId,
    required this.cobraNombre,
    required this.cobraNumeros,
    required this.cobraNeto,
    required this.deMiembroId,
    required this.deNombre,
    required this.monto,
    this.via = 'directo', // idiomas: no
    this.estado = EstadoDeAporte.falta,
    this.cuando,
    this.sinApp = false,
    this.ord = 0,
  });

  final String fechaId;

  /// El número de la fecha en el san, desde 1.
  final int n;
  final DateTime fecha;
  final String cobraId;
  final String cobraNombre;

  /// Los números que cobra ese día, con medios (0.5, 1.5…).
  final num cobraNumeros;

  /// Lo que le tiene que llegar de los demás.
  final int cobraNeto;
  final String deMiembroId;
  final String deNombre;
  final int monto;

  /// «directo» u «organizadora».
  final String via;
  final EstadoDeAporte estado;
  final DateTime? cuando;
  final bool sinApp;
  final int ord;

  bool get porOrganizadora => via == 'organizadora';

  static num _numero(Object? v) => v is num ? v : (num.tryParse('$v') ?? 0);

  /// Nula si la fila no se entiende (sin fecha o con un estado desconocido).
  static FilaReparto? deFila(Map<String, Object?> f) {
    final EstadoDeAporte? estado = FilaDetalleCobro.estadoDe(f['estado']);
    final DateTime? fecha = DateTime.tryParse('${f['fecha']}');
    if (estado == null || fecha == null) return null;
    return FilaReparto(
      fechaId: '${f['fecha_id']}',
      n: _numero(f['n']).toInt(),
      fecha: fecha,
      cobraId: '${f['cobra_id']}',
      cobraNombre: '${f['cobra_nombre'] ?? ''}'.trim(),
      cobraNumeros: _numero(f['cobra_numeros']),
      cobraNeto: _numero(f['cobra_neto']).toInt(),
      deMiembroId: '${f['de_miembro_id']}',
      deNombre: '${f['de_nombre'] ?? ''}'.trim(),
      monto: _numero(f['monto']).toInt(),
      via: '${f['via'] ?? 'directo'}',
      estado: estado,
      cuando: f['cuando'] == null ? null : DateTime.tryParse('${f['cuando']}')?.toLocal(),
      sinApp: f['sin_app'] == true,
      ord: _numero(f['ord']).toInt(),
    );
  }
}

/// `reparto_del_san(p_san, p_fecha)`: quién le paga a quién, en todas las fechas de MiSan o solo en [fechaId].
/// Es solo para quien organiza. Nulo si el servidor todavía no tiene la función.
Future<List<FilaReparto>?> repartoDelSanReal(String sanId, {String? fechaId}) async {
  final Object? r;
  try {
    r = await vigilarSesion(() => servidor.rpc('reparto_del_san', <String, Object?>{
          'p_san': sanId,
          if (fechaId != null) 'p_fecha': fechaId,
        }));
  } on ErrorDeServidor catch (e) {
    if (e.funcionNoExiste) return null;
    rethrow;
  }
  if (r is! List) return const <FilaReparto>[];
  return <FilaReparto>[
    for (final Object? f in r)
      if (f is Map) ...<FilaReparto>[
        if (FilaReparto.deFila(Map<String, Object?>.from(f)) case final FilaReparto x) x,
      ],
  ];
}
