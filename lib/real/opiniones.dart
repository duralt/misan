import 'package:flutter/foundation.dart';

import '../almacen/almacen_base.dart';
import '../idioma.dart';
import '../servidor/servidor.dart';
import 'sesion_real.dart';

/// Las cinco notas, con palabra y no solo carita.
List<String> get palabrasDeNota => <String>[tr('Muy mal'), tr('Mal'), tr('Regular'), tr('Bien'), tr('Muy bien')];

/// «Muy mal» … «Muy bien» para una nota de 1 a 5.
String palabraDeNota(int n) => n >= 1 && n <= 5 ? palabrasDeNota[n - 1] : '$n';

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
