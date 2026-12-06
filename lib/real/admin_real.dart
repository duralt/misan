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
    );
  }
}

bool _verdadero(Object? r) {
  if (r is List) return r.isNotEmpty && _verdadero(r.first);
  if (r is Map) return r.values.isNotEmpty && _verdadero(r.values.first);
  return r == true;
}

/// Si la persona administra MiSan (se pregunta una vez por sesión) y cuántos reportes hay sin revisar.
class AdminReal extends ChangeNotifier {
  bool? esAdmin;
  int? sinRevisar;
  bool _preguntada = false;
  bool _vigilando = false;

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  void limpiar() {
    esAdmin = null;
    sinRevisar = null;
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

  /// Cuántos reportes hay sin revisar.
  Future<void> contar() async {
    try {
      sinRevisar = (await reportesParaRevisar('abierto')).length;
    } on ErrorDeServidor {
      // El número es de más: si no llega, la fila no lo dice.
    }
    notifyListeners();
  }
}

final AdminReal adminReal = AdminReal();

/// `reportes_para_revisar(p_estado, p_limite)`.
Future<List<ReporteReal>> reportesParaRevisar(String estado) async {
  final Object? r = await vigilarSesion(
      () => servidor.rpc('reportes_para_revisar', <String, Object?>{'p_estado': estado, 'p_limite': 100}));
  if (r is! List) return const <ReporteReal>[];
  return <ReporteReal?>[
    for (final Object? f in r)
      if (f is Map) ReporteReal.deFila(Map<String, Object?>.from(f)),
  ].whereType<ReporteReal>().toList();
}

/// `marcar_reporte(p_reporte, p_estado)`: `abierto`, `visto` o `resuelto`.
Future<void> marcarReporteReal(String id, String estado) async {
  await vigilarSesion(
      () => servidor.rpc('marcar_reporte', <String, Object?>{'p_reporte': id, 'p_estado': estado}));
}
