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
    required this.netoDeLaFecha,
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

  /// Lo que les tiene que llegar a todos los que cobran en la fecha (igual en todas sus filas).
  final int netoDeLaFecha;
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

  static num? _numero(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');

  static String? _texto(Object? v) {
    final String t = '${v ?? ''}'.trim();
    return t.isEmpty ? null : t;
  }

  /// Nula si a la fila le falta algo que se enseña o se suma: nunca se rellena con ceros ni con «null».
  static FilaReparto? deFila(Map<String, Object?> f) {
    final EstadoDeAporte? estado = FilaDetalleCobro.estadoDe(f['estado']);
    final DateTime? fecha = DateTime.tryParse('${f['fecha']}');
    final String? fechaId = _texto(f['fecha_id']);
    final String? cobraId = _texto(f['cobra_id']);
    final String? cobraNombre = _texto(f['cobra_nombre']);
    final String? deMiembroId = _texto(f['de_miembro_id']);
    final String? deNombre = _texto(f['de_nombre']);
    final num? n = _numero(f['n']);
    final num? cobraNumeros = _numero(f['cobra_numeros']);
    final num? cobraNeto = _numero(f['cobra_neto']);
    final num? netoDeLaFecha = _numero(f['neto_de_la_fecha']);
    final num? monto = _numero(f['monto']);
    if (estado == null || fecha == null || fechaId == null || cobraId == null || cobraNombre == null) return null;
    if (deMiembroId == null || deNombre == null || n == null || cobraNumeros == null) return null;
    if (cobraNeto == null || netoDeLaFecha == null || monto == null) return null;
    return FilaReparto(
      fechaId: fechaId,
      n: n.toInt(),
      fecha: fecha,
      cobraId: cobraId,
      cobraNombre: cobraNombre,
      cobraNumeros: cobraNumeros,
      cobraNeto: cobraNeto.toInt(),
      netoDeLaFecha: netoDeLaFecha.toInt(),
      deMiembroId: deMiembroId,
      deNombre: deNombre,
      monto: monto.toInt(),
      via: _texto(f['via']) ?? 'directo',
      estado: estado,
      cuando: f['cuando'] == null ? null : DateTime.tryParse('${f['cuando']}')?.toLocal(),
      sinApp: f['sin_app'] == true,
      ord: _numero(f['ord'])?.toInt() ?? 0,
    );
  }
}

/// `reparto_del_san(p_san, p_fecha)`: quién le paga a quién, en todas las fechas de MiSan o solo en [fechaId].
/// Es solo para quien organiza. Nulo si el servidor todavía no tiene la función. Una respuesta que no se entiende
/// es un error: una lista vacía es la única forma de decir que nadie le paga a nadie.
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
  ErrorDeServidor malo() => ErrorDeServidor('Algo salió mal. Inténtalo otra vez.', esRegla: false);
  if (r is! List) throw malo();
  return <FilaReparto>[
    for (final Object? f in r)
      (f is Map ? FilaReparto.deFila(Map<String, Object?>.from(f)) : null) ?? (throw malo()),
  ];
}
