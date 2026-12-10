import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';
import 'sesion_real.dart';

/// Cómo cobro yo en un san que anda (`mis_formas_de_cobro`): el servidor guarda y valida; la app solo pregunta.
class FormaDeCobroReal {
  const FormaDeCobroReal({
    required this.sanId,
    required this.sanNombre,
    required this.miembroId,
    required this.forma,
    required this.cuentaCompleta,
    required this.proximoCobro,
    required this.puedoCambiar,
  });

  factory FormaDeCobroReal.deFila(Map<String, Object?> f) => FormaDeCobroReal(
        sanId: '${f['san_id']}',
        sanNombre: '${f['san_nombre'] ?? ''}',
        miembroId: '${f['miembro_id']}',
        forma: f['forma_de_cobro'] == null || '${f['forma_de_cobro']}'.isEmpty ? null : '${f['forma_de_cobro']}',
        cuentaCompleta: f['cuenta_completa'] == true,
        proximoCobro: f['proximo_cobro'] == null ? null : DateTime.tryParse('${f['proximo_cobro']}'),
        puedoCambiar: f['puedo_cambiar'] == true,
      );

  final String sanId;
  final String sanNombre;
  final String miembroId;

  /// `transferencia`, `efectivo` o nulo (todavía no lo ha dicho).
  final String? forma;

  /// Mi cuenta de cobro tiene todo lo que pide la transferencia.
  final bool cuentaCompleta;
  final DateTime? proximoCobro;
  final bool puedoCambiar;
}

class FormasDeCobro extends ChangeNotifier {
  /// Falso si el servidor todavía no tiene la función: la app no enseña nada de esto.
  bool? disponible;
  List<FormaDeCobroReal> lista = const <FormaDeCobroReal>[];

  FormaDeCobroReal? de(String sanId) {
    for (final FormaDeCobroReal f in lista) {
      if (f.sanId == sanId) return f;
    }
    return null;
  }

  /// En este san todavía no he dicho cómo voy a cobrar: hay que preguntarlo.
  bool pendiente(String sanId) {
    if (disponible != true) return false;
    final FormaDeCobroReal? f = de(sanId);
    return f != null && f.forma == null;
  }

  Future<void> cargar() async {
    try {
      final Object? r = await vigilarSesion(() => servidor.rpc('mis_formas_de_cobro'));
      lista = <FormaDeCobroReal>[
        if (r is List)
          for (final Object? x in r)
            if (x is Map) FormaDeCobroReal.deFila(Map<String, Object?>.from(x)),
      ];
      disponible = true;
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) disponible = false;
    }
    notifyListeners();
  }

  void limpiar() {
    disponible = null;
    lista = const <FormaDeCobroReal>[];
    notifyListeners();
  }
}

final FormasDeCobro formasDeCobro = FormasDeCobro();

/// Elige cómo cobro en [sanId]: `transferencia` o `efectivo`. El error del servidor sale tal cual; al terminar
/// (bien o mal) se vuelve a leer.
Future<void> elegirFormaDeCobroReal(String sanId, String forma) async {
  try {
    await vigilarSesion(
        () => servidor.rpc('elegir_forma_de_cobro', <String, Object?>{'p_san': sanId, 'p_forma': forma}));
  } finally {
    await formasDeCobro.cargar();
  }
}
