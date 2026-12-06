import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';
import 'sesion_real.dart';

/// Un reporte de problema (`reportes_para_revisar`).
class ReporteReal {
  const ReporteReal({
    required this.id,
    required this.texto,
    required this.estado,
    required this.creado,
    this.pantalla,
    this.version,
    this.deNombre,
    this.origen,
    this.detalle,
    this.dePrueba = false,
  });

  final String id;
  final String texto;
  final String estado;
  final DateTime? creado;
  final String? pantalla;
  final String? version;
  final String? deNombre;

  /// `error` si lo armó la app tras un fallo; nulo o `persona` si lo escribió la persona.
  final String? origen;

  /// Pantalla, función, código y mensaje del fallo (solo en los reportes de la app).
  final String? detalle;

  bool get esDeLaApp => origen == 'error';

  /// La escribió una cuenta de prueba.
  final bool dePrueba;

  static ReporteReal? deFila(Map<String, Object?> f) {
    final Object? id = f['id'];
    if (id == null || '$id'.isEmpty) return null;
    String? ver(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    return ReporteReal(
      id: '$id',
      texto: '${f['texto'] ?? ''}',
      estado: '${f['estado'] ?? 'abierto'}',
      creado: DateTime.tryParse('${f['creado']}')?.toLocal(),
      pantalla: ver(f['pantalla']),
      version: ver(f['version']),
      deNombre: ver(f['de_nombre']),
      origen: ver(f['origen']),
      detalle: ver(f['detalle']),
      dePrueba: f['de_prueba'] == true,
    );
  }
}

/// `resumen_admin()`: lo pendiente para quien administra (sin cuentas de prueba).
class ResumenAdmin {
  const ResumenAdmin({required this.reportesPersonas, required this.erroresApp, required this.opiniones7Dias});

  final int reportesPersonas;
  final int erroresApp;
  final int opiniones7Dias;

  /// «2 reportes de personas · 5 errores de la app · 1 opinión esta semana»; «Nada pendiente» si todo es cero.
  String get texto {
    if (reportesPersonas == 0 && erroresApp == 0 && opiniones7Dias == 0) return 'Nada pendiente';
    return <String>[
      reportesPersonas == 1 ? '1 reporte de personas' : '$reportesPersonas reportes de personas',
      erroresApp == 1 ? '1 error de la app' : '$erroresApp errores de la app',
      opiniones7Dias == 1 ? '1 opinión esta semana' : '$opiniones7Dias opiniones esta semana',
    ].join(' · ');
  }
}

int _entero(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

bool _verdadero(Object? r) {
  if (r is List) return r.isNotEmpty && _verdadero(r.first);
  if (r is Map) return r.values.isNotEmpty && _verdadero(r.values.first);
  return r == true;
}

/// Si la persona administra MiSan (se pregunta una vez por sesión) y cuántos reportes hay sin revisar.
class AdminReal extends ChangeNotifier {
  bool? esAdmin;
  int? sinRevisar;
  ResumenAdmin? resumen;
  bool _preguntada = false;
  bool _vigilando = false;

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  void limpiar() {
    esAdmin = null;
    sinRevisar = null;
    resumen = null;
    _preguntada = false;
    notifyListeners();
  }

  /// `soy_admin()`, una sola vez por sesión. Sin la función o con error: no es admin y no se enseña nada.
  Future<void> preguntar() async {
    if (!_vigilando) {
      _vigilando = true;
      sesionReal.addListener(_alCambiarSesion);
    }
    if (_preguntada) return;
    _preguntada = true;
    try {
      final Object? r = await vigilarSesion(() => servidor.rpc('soy_admin'));
      esAdmin = _verdadero(r);
    } on ErrorDeServidor {
      esAdmin = false;
    }
    notifyListeners();
    if (esAdmin == true) await contar();
  }

  /// El resumen de lo pendiente (`resumen_admin`). Si el servidor aún no tiene la función, se cuenta con
  /// `reportes_para_revisar` como antes.
  Future<void> contar() async {
    try {
      final Object? r = await vigilarSesion(() => servidor.rpc('resumen_admin'));
      final Object? f = r is List ? (r.isEmpty ? null : r.first) : r;
      if (f is Map) {
        resumen = ResumenAdmin(
          reportesPersonas: _entero(f['reportes_personas']),
          erroresApp: _entero(f['errores_app']),
          opiniones7Dias: _entero(f['opiniones_7_dias']),
        );
      }
    } on ErrorDeServidor catch (e) {
      if (e.sesionVencida) {
        notifyListeners();
        return;
      }
      try {
        final List<ReporteReal> l = await reportesParaRevisar('abierto');
        sinRevisar = l.length;
        resumen = ResumenAdmin(
          reportesPersonas: l.where((ReporteReal x) => !x.esDeLaApp).length,
          erroresApp: l.where((ReporteReal x) => x.esDeLaApp).length,
          opiniones7Dias: 0,
        );
      } on ErrorDeServidor {
        // El número es de más: si no llega, la fila no lo dice.
      }
    }
    notifyListeners();
  }
}

final AdminReal adminReal = AdminReal();

/// `reportes_para_revisar(p_estado, p_limite, p_origen, p_con_prueba)`. [origen]: `persona` o `error`.
/// Si el servidor aún no tiene los parámetros nuevos, usa la forma anterior y filtra aquí.
Future<List<ReporteReal>> reportesParaRevisar(String estado, {String? origen, bool conPrueba = false}) async {
  Object? r;
  bool filtrarAqui = false;
  try {
    r = await vigilarSesion(() => servidor.rpc('reportes_para_revisar', <String, Object?>{
          'p_estado': estado,
          'p_limite': 100,
          if (origen != null) 'p_origen': origen,
          if (conPrueba) 'p_con_prueba': true,
        }));
  } on ErrorDeServidor catch (e) {
    if (!e.funcionNoExiste || (origen == null && !conPrueba)) rethrow;
    r = await vigilarSesion(
        () => servidor.rpc('reportes_para_revisar', <String, Object?>{'p_estado': estado, 'p_limite': 100}));
    filtrarAqui = true;
  }
  if (r is! List) return const <ReporteReal>[];
  final List<ReporteReal> todos = <ReporteReal?>[
    for (final Object? f in r)
      if (f is Map) ReporteReal.deFila(Map<String, Object?>.from(f)),
  ].whereType<ReporteReal>().toList();
  if (!filtrarAqui || origen == null) return todos;
  return todos.where((ReporteReal x) => origen == 'error' ? x.esDeLaApp : !x.esDeLaApp).toList();
}

/// `marcar_reporte(p_reporte, p_estado)`: `abierto`, `visto` o `resuelto`.
Future<void> marcarReporteReal(String id, String estado) async {
  await vigilarSesion(
      () => servidor.rpc('marcar_reporte', <String, Object?>{'p_reporte': id, 'p_estado': estado}));
}
