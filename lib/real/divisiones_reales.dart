import 'package:flutter/foundation.dart';

import '../moneda.dart';
import '../servidor/servidor.dart';
import '../servidor/modo.dart' show misanApp;
import 'pagos_reales.dart' show subirComprobante;
import 'sanes_reales.dart';
import 'sesion_real.dart';

/// Una división de número tal como la da `mis_divisiones` o `ver_division`: el servidor decide los estados, los
/// montos y qué botones tocan (la app no calcula nada).
class DivisionReal {
  const DivisionReal({
    required this.id,
    required this.sanId,
    required this.sanNombre,
    required this.sanEmpezado,
    required this.estado,
    required this.deMiembro,
    required this.deNombre,
    required this.paraNombre,
    required this.paraTelefono,
    required this.numeros,
    required this.numerosQuedan,
    required this.cuotaA,
    required this.cuotaB,
    required this.llegaA,
    required this.llegaB,
    required this.fechaCobro,
    required this.monto,
    required this.devuelto,
    required this.falta,
    required this.aceptaPersona,
    required this.aceptaOrganiza,
    required this.miPapel,
    required this.puedoResponder,
    required this.puedoAprobar,
    required this.puedoCancelar,
    required this.puedoPagar,
    required this.clave,
    required this.resuelta,
    required this.moneda,
  });

  factory DivisionReal.deFila(Map<String, Object?> f) {
    int? entero(Object? v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
    double? real(Object? v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
    bool? booleano(Object? v) => v is bool ? v : null;
    return DivisionReal(
      id: '${f['id']}',
      sanId: '${f['san_id']}',
      sanNombre: '${f['san_nombre'] ?? ''}',
      sanEmpezado: f['san_empezado'] == true,
      estado: '${f['estado'] ?? ''}',
      deMiembro: '${f['de_miembro_id']}',
      deNombre: '${f['de_nombre'] ?? ''}',
      paraNombre: '${f['para_nombre'] ?? ''}',
      paraTelefono: f['para_telefono'] == null ? null : '${f['para_telefono']}',
      numeros: real(f['numeros']) ?? 0,
      numerosQuedan: real(f['numeros_quedan']) ?? 0,
      cuotaA: entero(f['cuota_a']),
      cuotaB: entero(f['cuota_b']),
      llegaA: entero(f['llega_a']),
      llegaB: entero(f['llega_b']),
      fechaCobro: f['fecha_cobro'] == null ? null : DateTime.tryParse('${f['fecha_cobro']}'),
      monto: entero(f['monto']),
      devuelto: entero(f['devuelto']),
      falta: entero(f['falta']),
      aceptaPersona: booleano(f['acepta_persona']),
      aceptaOrganiza: booleano(f['acepta_organiza']),
      miPapel: '${f['mi_papel'] ?? ''}',
      puedoResponder: f['puedo_responder'] == true,
      puedoAprobar: f['puedo_aprobar'] == true,
      puedoCancelar: f['puedo_cancelar'] == true,
      puedoPagar: f['puedo_pagar'] == true,
      clave: f['clave'] == null || '${f['clave']}'.isEmpty ? null : '${f['clave']}',
      resuelta: f['resuelta'] != null,
      moneda: Moneda.deCodigo(f['moneda'] as String?),
    );
  }

  final String id;
  final String sanId;
  final String sanNombre;
  final bool sanEmpezado;

  /// esperando, aceptada_por_persona, por_devolver, aceptada, rechazada, no_aceptada, cancelada.
  final String estado;
  final String deMiembro;
  final String deNombre;
  final String paraNombre;
  final String? paraTelefono;

  /// La parte de B y lo que le queda a A, en números (0.5, 1, 2…).
  final double numeros;
  final double numerosQuedan;
  final int? cuotaA;
  final int? cuotaB;
  final int? llegaA;
  final int? llegaB;
  final DateTime? fechaCobro;
  final int? monto;
  final int? devuelto;
  final int? falta;
  final bool? aceptaPersona;
  final bool? aceptaOrganiza;
  final String miPapel;
  final bool puedoResponder;
  final bool puedoAprobar;
  final bool puedoCancelar;
  final bool puedoPagar;
  final String? clave;
  final bool resuelta;

  /// La moneda del san que se divide.
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);

  bool get abierta => estado == 'esperando' || estado == 'aceptada_por_persona' || estado == 'por_devolver';

  /// Unidades de medio número (1 = medio número).
  int get mitadesPasa => (numeros * 2).round();
  int get mitadesQuedan => (numerosQuedan * 2).round();
}

/// «Mis divisiones» de `mis_divisiones`. Si el servidor todavía no tiene la función ([disponible] falso), la app no
/// enseña ninguna entrada.
class DivisionesReales extends ChangeNotifier {
  bool? disponible;
  final Map<String, List<DivisionReal>> porSan = <String, List<DivisionReal>>{};
  List<DivisionReal> todos = const <DivisionReal>[];

  List<DivisionReal> de(String sanId) => porSan[sanId] ?? const <DivisionReal>[];

  DivisionReal? porId(String id) {
    for (final DivisionReal d in todos) {
      if (d.id == id) return d;
    }
    for (final List<DivisionReal> l in porSan.values) {
      for (final DivisionReal d in l) {
        if (d.id == id) return d;
      }
    }
    return null;
  }

  void limpiar() {
    disponible = null;
    porSan.clear();
    todos = const <DivisionReal>[];
    notifyListeners();
  }

  Future<List<DivisionReal>?> _leer(String? sanId) async {
    try {
      final Object? r = await vigilarSesion(
          () => servidor.rpc('mis_divisiones', <String, Object?>{if (sanId != null) 'p_san': sanId}));
      disponible = true;
      return <DivisionReal>[
        if (r is List)
          for (final Object? x in r)
            if (x is Map) DivisionReal.deFila(Map<String, Object?>.from(x)),
      ];
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) {
        disponible = false;
        notifyListeners();
      }
      return null;
    }
  }

  Future<void> cargarSan(String sanId) async {
    final List<DivisionReal>? l = await _leer(sanId);
    if (l != null) porSan[sanId] = l;
    notifyListeners();
  }

  Future<void> cargarTodos() async {
    final List<DivisionReal>? l = await _leer(null);
    if (l != null) todos = l;
    notifyListeners();
  }
}

final DivisionesReales divisionesReales = DivisionesReales();

/// El enlace que le toca abrir a quien recibe la división.
String enlaceDeDivision(String clave) =>
    '$misanApp/#/d/${clave.replaceAll('-', '').toUpperCase()}';

/// Una clave de división en el enlace (con o sin guiones, mayúsculas o minúsculas) y sin sesión: se recuerda para
/// abrirla al entrar.
String? divisionPendiente;

Future<void> _recargar(String sanId) async {
  await recargarTrasGuardar();
  await divisionesReales.cargarSan(sanId);
  await divisionesReales.cargarTodos();
}

/// Lo que ve la persona invitada (`ver_division`); nulo si la clave no existe.
Future<DivisionReal?> verDivisionReal(String clave) async {
  final Object? r = await vigilarSesion(() => servidor.rpc('ver_division', <String, Object?>{'p_clave': clave}));
  final Object? f = r is List ? (r.isEmpty ? null : r.first) : r;
  if (f is! Map) return null;
  return DivisionReal.deFila(Map<String, Object?>.from(f));
}

/// La persona invitada acepta o no con su clave: devuelve el estado resultante.
Future<String?> responderDivisionConClaveReal(String clave, bool acepta) async {
  try {
    final Object? r = await vigilarSesion(
        () => servidor.rpc('responder_division_con_clave', <String, Object?>{'p_clave': clave, 'p_acepta': acepta}));
    return r is String ? r : null;
  } finally {
    await recargarTrasGuardar();
    await divisionesReales.cargarTodos();
  }
}

/// Pide dividir el número: devuelve el id de la división (ya releída, con su clave).
Future<String> pedirDivisionReal(String sanId, String nombre, String telefono, double numeros) async {
  final Object? r = await vigilarSesion(() => servidor.rpc('pedir_division', <String, Object?>{
        'p_san': sanId,
        'p_nombre': nombre,
        'p_telefono': telefono,
        'p_numeros': numeros,
      }));
  await _recargar(sanId);
  return '$r';
}

/// Quien organiza aprueba o no (`responder_division`). Con error, la división sigue abierta y se relee.
Future<void> responderDivisionReal(DivisionReal d, bool acepta) async {
  try {
    await vigilarSesion(
        () => servidor.rpc('responder_division', <String, Object?>{'p_division': d.id, 'p_acepta': acepta}));
  } finally {
    await _recargar(d.sanId);
  }
}

Future<void> cancelarDivisionReal(DivisionReal d) async {
  try {
    await vigilarSesion(() => servidor.rpc('cancelar_division', <String, Object?>{'p_division': d.id}));
  } finally {
    await _recargar(d.sanId);
  }
}

/// Quien entra le paga a quien divide su parte de lo ya pagado (con comprobante si lo hay).
Future<void> pagarDevolucionDivisionReal(DivisionReal d, int monto, Uint8List? comprobante) async {
  try {
    final String? ruta = await subirComprobante(comprobante);
    await vigilarSesion(() => servidor.rpc('pagar_devolucion_division', <String, Object?>{
          'p_division': d.id,
          'p_monto': monto,
          'p_captura_path': ruta,
        }));
  } finally {
    await _recargar(d.sanId);
  }
}
