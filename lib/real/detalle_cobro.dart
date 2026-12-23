import '../datos.dart' show montoPegado, Moneda, fechaCorta, fechaSinDia;
import '../idioma.dart';
import '../servidor/servidor.dart';
import 'pagos_reales.dart' show textoPagadoAntes;
import 'sanes_reales.dart' show sanesReales;
import 'sesion_real.dart';

/// Cómo está lo que una persona me debe en mi cobro.
enum EstadoDeAporte { falta, noLlego, porConfirmar, confirmado }

/// Una fila de «Quién te ha pagado».
class FilaDetalleCobro {
  const FilaDetalleCobro({
    required this.nombre,
    required this.monto,
    required this.estado,
    this.cuando,
    this.sinApp = false,
    this.miembroId,
    this.pagoId,
    this.capturaPath,
    this.repetido = false,
    this.repetidoDonde,
    this.puedoRevisar,
    this.enviado,
    this.puedeRecordar = false,
    this.porqueNo,
    this.ultimoRecordatorio,
    this.telefono,
  });

  final String nombre;
  final int monto;
  final EstadoDeAporte estado;
  final DateTime? cuando;

  /// Persona sin la app: quien cobra o quien organiza lleva su cuota.
  final bool sinApp;
  final String? miembroId;

  /// Lo que trae el servidor para poder actuar desde la hoja (nulo o falso si todavía no lo da).
  final String? pagoId;
  final String? capturaPath;
  final bool repetido;
  final String? repetidoDonde;

  /// Nulo si el servidor no lo dice; falso si lo confirma otra persona.
  final bool? puedoRevisar;
  final String? enviado;
  final bool puedeRecordar;

  /// Por qué no se puede recordar (el texto tal cual del servidor).
  final String? porqueNo;
  final DateTime? ultimoRecordatorio;
  final String? telefono;

  /// Lo que dice la fila. [propio]: quien mira es quien cobra.
  String texto({bool propio = true}) {
    // «el 10 dic, 2:46 a. m.»: con la hora cuando se sabe (a medianoche en punto se deja solo el día).
    String dia() {
      if (cuando == null) return '';
      final DateTime d = cuando!.toLocal();
      final String dia = tr(' el {fechaSinDia}', {'fechaSinDia': fechaSinDia(d)});
      if (d.hour == 0 && d.minute == 0) return dia;
      final int h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
      return '$dia, $h12:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? tr('a. m.') : tr('p. m.')}';
    }
    switch (estado) {
      case EstadoDeAporte.falta:
        return tr('Falta');
      case EstadoDeAporte.noLlego:
        return tr('No llegó');
      case EstadoDeAporte.porConfirmar:
        return propio ? tr('Te lo envió · falta que lo confirmes') : tr('Lo envió · falta que se confirme');
      case EstadoDeAporte.confirmado:
        // 0.40.0: lo que ya estaba pagado cuando el san se migró a MiSan no se dice «Confirmado» en una fecha que no fue.
        if (sanesReales.libro.esAntesDeMisan(pagoId)) return textoPagadoAntes;
        return sinApp ? tr('Anotado{dia}', {'dia': dia()}) : tr('Confirmado{dia}', {'dia': dia()});
    }
  }

  /// La segunda línea de una persona sin la app: quién lleva su cuota («Sin la app: lo anotas tú» para quien
  /// organiza; «Sin la app: lo anota Carmen L.» para los demás). Nula si sí usa la app.
  String? notaSinApp({required bool yoOrganizo, required String organiza}) {
    if (!sinApp) return null;
    return yoOrganizo ? tr('Sin la app: lo anotas tú') : tr('Sin la app: lo anota {organiza}', {'organiza': organiza});
  }

  static String? _t(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();

  static EstadoDeAporte? estadoDe(Object? e) => switch ('$e') {
        'confirmado' => EstadoDeAporte.confirmado,
        'por_confirmar' => EstadoDeAporte.porConfirmar,
        'falta' => EstadoDeAporte.falta,
        'no_llego' => EstadoDeAporte.noLlego,
        _ => null,
      };

  static FilaDetalleCobro? deFila(Map<String, Object?> f) {
    final EstadoDeAporte? e = estadoDe(f['estado']);
    if (e == null) return null;
    final Object? m = f['monto'];
    return FilaDetalleCobro(
      nombre: '${f['de_nombre'] ?? ''}'.trim(),
      monto: m is num ? m.toInt() : (int.tryParse('$m') ?? 0),
      estado: e,
      cuando: f['cuando'] == null ? null : DateTime.tryParse('${f['cuando']}')?.toLocal(),
      sinApp: f['sin_app'] == true,
      miembroId: f['de_miembro_id'] == null ? null : '${f['de_miembro_id']}',
      pagoId: _t(f['pago_id']),
      capturaPath: _t(f['captura_path']),
      repetido: f['repetido'] == true,
      repetidoDonde: _t(f['repetido_donde']),
      puedoRevisar: f['puedo_revisar'] is bool ? f['puedo_revisar'] as bool : null,
      enviado: _t(f['enviado']),
      puedeRecordar: f['puede_recordar'] == true,
      porqueNo: _t(f['porque_no']),
      ultimoRecordatorio: f['ultimo_recordatorio'] == null ? null : DateTime.tryParse('${f['ultimo_recordatorio']}')?.toLocal(),
      telefono: _t(f['telefono']),
    );
  }
}

/// Los que faltan primero (con «No llegó»), luego los por confirmar y al final los confirmados.
List<FilaDetalleCobro> ordenarDetalleCobro(List<FilaDetalleCobro> filas) {
  int peso(EstadoDeAporte e) => switch (e) {
        EstadoDeAporte.falta || EstadoDeAporte.noLlego => 0,
        EstadoDeAporte.porConfirmar => 1,
        EstadoDeAporte.confirmado => 2,
      };
  final List<FilaDetalleCobro> r = List<FilaDetalleCobro>.of(filas);
  // `sort` no es estable: se desempata por la posición original.
  final Map<FilaDetalleCobro, int> pos = <FilaDetalleCobro, int>{for (int i = 0; i < r.length; i++) r[i]: i};
  r.sort((FilaDetalleCobro a, FilaDetalleCobro b) {
    final int c = peso(a.estado).compareTo(peso(b.estado));
    return c != 0 ? c : pos[a]!.compareTo(pos[b]!);
  });
  return r;
}

/// La cuenta de la hoja: lo que ya llegó, lo que esperan que confirmes y lo que falta. La suma de los tres
/// es siempre el total.
class CuentaDeCobro {
  const CuentaDeCobro({required this.llego, required this.porConfirmar, required this.falta});

  factory CuentaDeCobro.deFilas(List<FilaDetalleCobro> filas) {
    int llego = 0, por = 0, falta = 0;
    for (final FilaDetalleCobro f in filas) {
      switch (f.estado) {
        case EstadoDeAporte.confirmado:
          llego += f.monto;
        case EstadoDeAporte.porConfirmar:
          por += f.monto;
        case EstadoDeAporte.falta || EstadoDeAporte.noLlego:
          falta += f.monto;
      }
    }
    return CuentaDeCobro(llego: llego, porConfirmar: por, falta: falta);
  }

  /// Sin la lista de personas: con lo que da `lo_que_te_llega` (neto, recibido y por confirmar).
  factory CuentaDeCobro.deTotales({required int neto, int? recibido, int? porConfirmar}) {
    final int r = (recibido ?? 0).clamp(0, neto).toInt();
    final int p = (porConfirmar ?? 0).clamp(0, neto - r).toInt();
    return CuentaDeCobro(llego: r, porConfirmar: p, falta: neto - r - p);
  }

  final int llego;
  final int porConfirmar;
  final int falta;

  int get total => llego + porConfirmar + falta;
  bool get todoLlego => total > 0 && llego >= total;
}

/// Una línea de la cuenta, con el monto pegado a su palabra.
String textoMontoDetalle(String etiqueta, int monto, {required Moneda moneda}) =>
    montoPegado('$etiqueta ${moneda.escribe(monto)}');

/// `detalle_de_cobro(p_fecha)`: quién ha pagado mi cobro de esa fecha. Nulo si el servidor todavía no tiene la función.
Future<List<FilaDetalleCobro>?> detalleDeCobroReal(String fechaId, {String? miembroId}) async {
  final Object? r;
  try {
    r = await vigilarSesion(() => servidor.rpc('detalle_de_cobro', <String, Object?>{
          'p_fecha': fechaId,
          if (miembroId != null) 'p_cobra': miembroId,
        }));
  } on ErrorDeServidor catch (e) {
    if (e.funcionNoExiste) return null;
    rethrow;
  }
  if (r is! List) return const <FilaDetalleCobro>[];
  return <FilaDetalleCobro>[
    for (final Object? f in r)
      if (f is Map) ...<FilaDetalleCobro>[
        if (FilaDetalleCobro.deFila(Map<String, Object?>.from(f)) case final FilaDetalleCobro x) x,
      ],
  ];
}

/// Renglón de estado de mi cobro en Cobros, contando personas (no dinero): «Te han pagado 1 de 3 personas»,
/// «Ya te pagaron las 3 personas», «Todavía no te ha pagado nadie». Con por confirmar, añade
/// « · 1 espera que lo confirmes». Nulo si todavía no hay nada que decir (fecha futura sin pagos).
String? textoPersonasQuePagaron(
    {required DateTime fecha,
    required DateTime hoy,
    required List<FilaDetalleCobro> filas,
    required Moneda moneda}) {
  final int n = filas.length;
  if (n == 0) return null;
  final int ok = filas.where((FilaDetalleCobro f) => f.estado == EstadoDeAporte.confirmado).length;
  final int por = filas.where((FilaDetalleCobro f) => f.estado == EstadoDeAporte.porConfirmar).length;
  final DateTime d = DateTime(fecha.year, fecha.month, fecha.day);
  final DateTime h = DateTime(hoy.year, hoy.month, hoy.day);
  if (d.isAfter(h) && ok == 0 && por == 0) return null;
  // 0.34.1 (J9): con las cifras de los pagos CONFIRMADOS de esa fecha: lo que ya llegó y el total.
  final int montoOk = filas.where((FilaDetalleCobro f) => f.estado == EstadoDeAporte.confirmado).fold(0, (int a, FilaDetalleCobro f) => a + f.monto);
  final int montoTotal = filas.fold(0, (int a, FilaDetalleCobro f) => a + f.monto);
  final String base = ok == n
      ? (n == 1 ? tr('Ya te pagó 1 persona: {dinero}', {'dinero': moneda.escribe(montoTotal)}) : tr('Ya te pagaron las {n} personas: {dinero}', {'n': n, 'dinero': moneda.escribe(montoTotal)}))
      : (ok > 0
          ? tr('Te han pagado {ok} de {n} {v1} · {dinero} de {dinero2}', {'ok': ok, 'n': n, 'v1': n == 1 ? tr('persona') : tr('personas'), 'dinero': moneda.escribe(montoOk), 'dinero2': moneda.escribe(montoTotal)})
          : tr('0 de {n} {v1}', {'n': n, 'v1': n == 1 ? tr('confirmado') : tr('confirmados')}));
  if (por == 0) return base;
  return ok == 0 ? tr('{base} · {por} por confirmar', {'base': base, 'por': por}) : tr('{base} · {v1} que lo confirmes', {'base': base, 'v1': por == 1 ? tr('1 espera') : tr('{por} esperan', {'por': por})});
}

/// `recordar_pago(p_fecha, p_de_miembro)`: `aviso` (se le mandó un aviso en la app) o `sin_app` (hay que
/// escribirle por fuera). Los errores del servidor van en español y se enseñan tal cual.
Future<String> recordarPagoReal(String fechaId, String deMiembroId) async {
  final Object? r = await vigilarSesion(() =>
      servidor.rpc('recordar_pago', <String, Object?>{'p_fecha': fechaId, 'p_de_miembro': deMiembroId}));
  final Object? v = r is List ? (r.isEmpty ? null : r.first) : r;
  final Object? t = v is Map ? (v.values.isEmpty ? null : v.values.first) : v;
  return '$t' == 'sin_app' ? 'sin_app' : 'aviso';
}
