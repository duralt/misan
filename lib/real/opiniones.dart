import 'package:flutter/foundation.dart';

import '../almacen/almacen_base.dart';
import '../servidor/servidor.dart';
import 'sesion_real.dart';

/// Las cinco notas, con palabra y no solo carita.
const List<String> palabrasDeNota = <String>['Muy mal', 'Mal', 'Regular', 'Bien', 'Muy bien'];

/// «Muy mal» … «Muy bien» para una nota de 1 a 5.
String palabraDeNota(int n) => n >= 1 && n <= 5 ? palabrasDeNota[n - 1] : '$n';

/// Cómo se dice el momento en que se opinó: «tras pagar una cuota».
String? textoDeMomento(String? m) => switch (m) {
      'pago_confirmado' => 'tras confirmar un pago',
      'cuota_pagada' => 'tras pagar una cuota',
      'san_empezado' => 'tras empezar un san',
      _ => null,
    };

/// Una opinión (`opiniones_para_revisar`).
class OpinionDePersona {
  const OpinionDePersona({
    required this.puntaje,
    required this.creado,
    this.comentario,
    this.momento,
    this.version,
    this.deNombre,
    this.dePrueba = false,
  });

  final int puntaje;
  final DateTime? creado;
  final String? comentario;
  final String? momento;
  final String? version;
  final String? deNombre;
  final bool dePrueba;

  static OpinionDePersona? deFila(Map<String, Object?> f) {
    final int? p = f['puntaje'] is num ? (f['puntaje']! as num).toInt() : int.tryParse('${f['puntaje']}');
    if (p == null) return null;
    String? ver(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    return OpinionDePersona(
      puntaje: p,
      creado: DateTime.tryParse('${f['creado']}')?.toLocal(),
      comentario: ver(f['comentario']),
      momento: ver(f['momento']),
      version: ver(f['version']),
      deNombre: ver(f['de_nombre']),
      dePrueba: f['de_prueba'] == true,
    );
  }
}

/// `resumen_opiniones()`: cuántas, el promedio y la cuenta por nota.
class ResumenOpiniones {
  const ResumenOpiniones({required this.cuantas, required this.promedio, required this.porNota});

  final int cuantas;
  final double promedio;

  /// Índice 0 = nota 1 … índice 4 = nota 5.
  final List<int> porNota;

  /// «Promedio 4.3 de 5 · 12 opiniones» (con 1 decimal).
  String get linea =>
      'Promedio ${promedio.toStringAsFixed(1)} de 5 · ${cuantas == 1 ? '1 opinión' : '$cuantas opiniones'}';
}

int _n(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

/// Llama a [funcion] con [datos]; si el servidor aún no tiene el parámetro nuevo (`p_con_prueba`), repite sin él.
Future<Object?> _rpcConPrueba(String funcion, Map<String, Object?> datos, bool conPrueba) async {
  if (!conPrueba) return vigilarSesion(() => servidor.rpc(funcion, datos));
  try {
    return await vigilarSesion(() => servidor.rpc(funcion, <String, Object?>{...datos, 'p_con_prueba': true}));
  } on ErrorDeServidor catch (e) {
    if (!e.funcionNoExiste) rethrow;
    return vigilarSesion(() => servidor.rpc(funcion, datos));
  }
}

Future<ResumenOpiniones?> resumenOpinionesReal({bool conPrueba = false}) async {
  final Object? r = await _rpcConPrueba('resumen_opiniones', const <String, Object?>{}, conPrueba);
  final Object? f = r is List ? (r.isEmpty ? null : r.first) : r;
  if (f is! Map) return null;
  return ResumenOpiniones(
    cuantas: _n(f['cuantas']),
    promedio: f['promedio'] is num ? (f['promedio']! as num).toDouble() : (double.tryParse('${f['promedio']}') ?? 0),
    porNota: <int>[for (int i = 1; i <= 5; i++) _n(f['con_$i'])],
  );
}

Future<List<OpinionDePersona>> opinionesParaRevisarReal({bool conPrueba = false}) async {
  final Object? r = await _rpcConPrueba('opiniones_para_revisar', <String, Object?>{'p_limite': 200}, conPrueba);
  if (r is! List) return const <OpinionDePersona>[];
  return <OpinionDePersona?>[
    for (final Object? f in r)
      if (f is Map) OpinionDePersona.deFila(Map<String, Object?>.from(f)),
  ].whereType<OpinionDePersona>().toList();
}

/// `opinar(p_puntaje, p_comentario, p_momento, p_version)`.
Future<void> opinarReal(int puntaje, String? comentario, String? momento, String version) async {
  final String c = (comentario ?? '').trim();
  await vigilarSesion(() => servidor.rpc('opinar', <String, Object?>{
        'p_puntaje': puntaje,
        if (c.isNotEmpty) 'p_comentario': c,
        if (momento != null) 'p_momento': momento,
        'p_version': version,
      }));
}

/// `mi_ultima_opinion()`: cuándo opiné por última vez, o nulo. Si la función no existe: se toma como
/// «no se puede preguntar» (se devuelve [noDisponible]).
Future<({bool disponible, DateTime? cuando})> miUltimaOpinionReal() async {
  try {
    final Object? r = await vigilarSesion(() => servidor.rpc('mi_ultima_opinion'));
    final Object? v = r is List ? (r.isEmpty ? null : r.first) : r;
    return (disponible: true, cuando: v == null ? null : DateTime.tryParse('$v')?.toLocal());
  } on ErrorDeServidor catch (e) {
    if (e.sesionVencida) rethrow;
    return (disponible: false, cuando: null);
  }
}

/// ¿Toca preguntarle ahora? La cuenta tiene al menos 3 días, no opinó ni dijo «Ahora no» en los últimos 30
/// días y no acaba de ver la franja de un fallo.
bool opinionToca({
  required DateTime? cuentaCreada,
  required DateTime? ultimaOpinion,
  required DateTime? ultimoAhoraNo,
  required DateTime ahora,
  bool franjaReciente = false,
}) {
  if (franjaReciente || cuentaCreada == null) return false;
  if (ahora.difference(cuentaCreada) < const Duration(days: 3)) return false;
  const Duration treinta = Duration(days: 30);
  if (ultimaOpinion != null && ahora.difference(ultimaOpinion) < treinta) return false;
  if (ultimoAhoraNo != null && ahora.difference(ultimoAhoraNo) < treinta) return false;
  return true;
}

/// Los momentos buenos y la marca local de «Ahora no».
class Opiniones extends ChangeNotifier {
  /// El último momento bueno que pasó y todavía no se aprovechó: `pago_confirmado`, `cuota_pagada` o `san_empezado`.
  String? momentoPendiente;

  /// Ya se le preguntó en esta sesión (una sola vez por sesión).
  bool preguntadaEnSesion = false;

  AlmacenLocal _almacen = const AlmacenNulo();
  static const String _claveAhoraNo = 'misan.real.opinion.ahora_no';

  void usarAlmacen(AlmacenLocal a) => _almacen = a;

  DateTime? get ultimoAhoraNo => DateTime.tryParse(_almacen.leer(_claveAhoraNo) ?? '');

  void guardarAhoraNo(DateTime t) => _almacen.guardar(_claveAhoraNo, t.toIso8601String());

  /// Pasó algo bueno: en cuanto la persona vuelva a una pantalla principal se puede preguntar.
  void momentoBueno(String momento) {
    if (preguntadaEnSesion) return;
    momentoPendiente = momento;
    notifyListeners();
  }

  /// Se tomó el momento (se preguntó o se descartó).
  String? tomarMomento() {
    final String? m = momentoPendiente;
    momentoPendiente = null;
    return m;
  }

  void limpiar() {
    momentoPendiente = null;
    preguntadaEnSesion = false;
  }
}

final Opiniones opiniones = Opiniones();
