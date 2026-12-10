import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';
import 'sanes_reales.dart';
import 'sesion_real.dart';

/// Un cambio de turno entre dos personas, tal como lo da `mis_cambios` (el servidor decide todo:
/// estado, papel y qué botones tocan).
class CambioReal {
  const CambioReal({
    required this.id,
    required this.sanId,
    required this.sanNombre,
    required this.estado,
    required this.deMiembro,
    required this.deNombre,
    required this.conMiembro,
    required this.conNombre,
    required this.fechaDe,
    required this.fechaCon,
    required this.miPapel,
    required this.puedoResponder,
    required this.puedoAprobar,
    required this.puedoCancelar,
  });

  factory CambioReal.deFila(Map<String, Object?> f) => CambioReal(
        id: '${f['id']}',
        sanId: '${f['san_id']}',
        sanNombre: '${f['san_nombre'] ?? ''}',
        estado: '${f['estado'] ?? ''}',
        deMiembro: '${f['de_miembro_id']}',
        deNombre: '${f['de_nombre'] ?? ''}',
        conMiembro: '${f['con_miembro_id']}',
        conNombre: '${f['con_nombre'] ?? ''}',
        fechaDe: DateTime.tryParse('${f['fecha_de']}'),
        fechaCon: DateTime.tryParse('${f['fecha_con']}'),
        miPapel: '${f['mi_papel'] ?? ''}',
        puedoResponder: f['puedo_responder'] == true,
        puedoAprobar: f['puedo_aprobar'] == true,
        puedoCancelar: f['puedo_cancelar'] == true,
      );

  final String id;
  final String sanId;
  final String sanNombre;

  /// pedido, por_aprobar, aceptado, rechazado o cancelado.
  final String estado;
  final String deMiembro;
  final String deNombre;
  final String conMiembro;
  final String conNombre;
  final DateTime? fechaDe;
  final DateTime? fechaCon;

  /// pido, me_piden u organizo.
  final String miPapel;
  final bool puedoResponder;
  final bool puedoAprobar;
  final bool puedoCancelar;

  bool get abierto => estado == 'pedido' || estado == 'por_aprobar';
}

/// Un turno con el que se puede cambiar (ya filtrado por el servidor con `turnos_para_cambiar`).
class TurnoParaCambiar {
  const TurnoParaCambiar({required this.miembroId, required this.nombre, required this.fechaId, required this.fecha});

  final String miembroId;
  final String nombre;
  final String fechaId;
  final DateTime? fecha;
}

/// Los cambios de turno que me tocan, leídos de `mis_cambios`. Si el servidor todavía no tiene la función
/// ([disponible] falso), la app no enseña ninguna entrada.
class CambiosReales extends ChangeNotifier {
  /// Nulo mientras no se sabe; falso si el servidor no tiene las funciones.
  bool? disponible;
  final Map<String, List<CambioReal>> porSan = <String, List<CambioReal>>{};
  List<CambioReal> todos = const <CambioReal>[];

  List<CambioReal> de(String sanId) => porSan[sanId] ?? const <CambioReal>[];

  void limpiar() {
    disponible = null;
    porSan.clear();
    todos = const <CambioReal>[];
    notifyListeners();
  }

  Future<List<CambioReal>?> _leer(String? sanId) async {
    try {
      final Object? r = await vigilarSesion(
          () => servidor.rpc('mis_cambios', <String, Object?>{if (sanId != null) 'p_san': sanId}));
      disponible = true;
      return <CambioReal>[
        if (r is List)
          for (final Object? x in r)
            if (x is Map<String, Object?>) CambioReal.deFila(x),
      ];
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) {
        disponible = false;
        notifyListeners();
      }
      // Otro fallo: se queda lo que había, sin ruido.
      return null;
    }
  }

  Future<void> cargarSan(String sanId) async {
    final List<CambioReal>? l = await _leer(sanId);
    if (l != null) porSan[sanId] = l;
    notifyListeners();
  }

  Future<void> cargarTodos() async {
    final List<CambioReal>? l = await _leer(null);
    if (l != null) todos = l;
    notifyListeners();
  }
}

final CambiosReales cambiosReales = CambiosReales();

/// Los turnos con los que puedo cambiar el mío (`fechaMiaId`).
Future<List<TurnoParaCambiar>> turnosParaCambiarReal(String fechaMiaId) async {
  final Object? r = await vigilarSesion(
      () => servidor.rpc('turnos_para_cambiar', <String, Object?>{'p_fecha_mia': fechaMiaId}));
  return <TurnoParaCambiar>[
    if (r is List)
      for (final Object? x in r)
        if (x is Map)
          TurnoParaCambiar(
            miembroId: '${x['miembro_id']}',
            nombre: '${x['nombre'] ?? ''}',
            fechaId: '${x['fecha_id']}',
            fecha: DateTime.tryParse('${x['fecha']}'),
          ),
  ];
}

Future<void> _recargar(String sanId) async {
  await recargarTrasGuardar();
  await cambiosReales.cargarSan(sanId);
  await cambiosReales.cargarTodos();
}

Future<void> pedirCambioReal(String sanId, String fechaMiaId, String conMiembro, String fechaSuyaId) async {
  await vigilarSesion(() => servidor.rpc('pedir_cambio', <String, Object?>{
        'p_fecha_mia': fechaMiaId,
        'p_con_miembro': conMiembro,
        'p_fecha_suya': fechaSuyaId,
      }));
  await _recargar(sanId);
}

/// Devuelve el estado resultante que da el servidor («rechazado», «por_aprobar» o «aceptado»).
Future<String?> responderCambioReal(CambioReal c, bool acepta) async {
  try {
    final Object? r = await vigilarSesion(
        () => servidor.rpc('responder_cambio', <String, Object?>{'p_cambio': c.id, 'p_acepta': acepta}));
    return r is String ? r : null;
  } finally {
    // Aunque se niegue, se relee: el cambio sigue abierto y la tarjeta tiene que decirlo.
    await _recargar(c.sanId);
  }
}

Future<void> resolverCambioReal(CambioReal c, bool aprueba) async {
  try {
    await vigilarSesion(
        () => servidor.rpc('resolver_cambio', <String, Object?>{'p_cambio': c.id, 'p_acepta': aprueba}));
  } finally {
    await _recargar(c.sanId);
  }
}

Future<void> cancelarCambioReal(CambioReal c) async {
  try {
    await vigilarSesion(() => servidor.rpc('cancelar_cambio', <String, Object?>{'p_cambio': c.id}));
  } finally {
    await _recargar(c.sanId);
  }
}
