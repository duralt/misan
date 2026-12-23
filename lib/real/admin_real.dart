import 'package:flutter/foundation.dart';

import '../archivos/archivos.dart' show abrirPagina;
import '../idioma.dart';
import '../servidor/modo.dart' show misanUrl;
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

/// `resumen_admin()`: lo pendiente para quien administra (sin cuentas de prueba). Los reportes de personas sin revisar
/// encienden el punto de la pestaña Perfil.
class ResumenAdmin {
  const ResumenAdmin({required this.reportesPersonas, required this.erroresApp, required this.opiniones7Dias});

  final int reportesPersonas;
  final int erroresApp;
  final int opiniones7Dias;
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

/// La dirección del servidor (`MISAN_URL`) con la que se arma la del panel. Las pruebas la cambian.
@visibleForTesting
String servidorDelPanel = misanUrl;

/// La dirección del panel completo de administración: `{MISAN_URL}/admin/` ([enServidor], si se da, en vez de
/// `MISAN_URL`).
String direccionDelPanel([String? enServidor]) {
  String base = (enServidor ?? servidorDelPanel).trim();
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  return '$base/admin/';
}

/// El subtítulo de «Administración de MiSan». Con reportes de personas sin revisar (los mismos del punto de Perfil):
/// «1 reporte sin revisar. Abre el panel completo; …»; sin ninguno, solo lo que hace la fila.
String subtituloDelPanel(int sinRevisar) {
  if (sinRevisar <= 0) return tr('Panel completo. Te pide tu código de verificación.');
  final String cuantos = sinRevisar == 1 ? tr('1 reporte sin revisar') : tr('{sinRevisar} reportes sin revisar', {'sinRevisar': sinRevisar});
  return tr('{cuantos}. Abre el panel completo; te pide tu código de verificación.', {'cuantos': cuantos});
}

/// «Administración de MiSan» (y el aviso de un reporte) abre el panel completo (reportes, errores de la app y opiniones; pide el código de
/// verificación): en la web, en una pestaña nueva; en Android, dentro de la app con la vista de navegador del sistema
/// y, si no se puede, en el navegador.
void abrirPanelDeAdministracion() => abrirPagina(direccionDelPanel());
