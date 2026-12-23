import 'package:flutter/foundation.dart';

import '../idioma.dart';
import '../servidor/servidor.dart';
import 'sesion_real.dart';

// Los avisos del modo real: la base los guarda en `notificaciones` y aquí solo se leen
// (`mis_avisos`) y se marcan como leídos (`marcar_leidas`). Sin reglas de negocio.

/// Un aviso del servidor.
class AvisoReal {
  const AvisoReal({
    required this.id,
    required this.tipo,
    required this.texto,
    required this.sanId,
    required this.leida,
    required this.creada,
    this.fechaId,
    this.pagoId,
    this.divisionId,
    this.pendiente = false,
  });

  final String id;
  final String tipo;
  final String texto;

  /// El san al que se refiere el aviso (de `datos.san_id`), si lo trae.
  final String? sanId;
  final bool leida;
  final DateTime creada;

  /// La fecha y el pago a los que se refiere (`datos.fecha_id`, `datos.pago_id`); los avisos viejos no los traen.
  final String? fechaId;
  final String? pagoId;

  /// La división a la que se refiere (`datos.division_id`), si la trae.
  final String? divisionId;

  /// Pide algo que todavía no se hizo (DB40). Sin ese dato del servidor, siempre falso.
  final bool pendiente;

  /// Lee una fila de `mis_avisos`. Nulo si no trae `id` o `texto` (no se puede enseñar).
  static AvisoReal? deFila(Map<String, Object?> fila) {
    final Object? id = fila['id'];
    final Object? texto = fila['texto'];
    if (id == null || '$id'.isEmpty || texto == null || '$texto'.trim().isEmpty) return null;
    final Object? datos = fila['datos'];
    final Object? san = datos is Map ? datos['san_id'] : null;
    final Object? fechaId = datos is Map ? datos['fecha_id'] : null;
    final Object? pagoId = datos is Map ? datos['pago_id'] : null;
    final Object? divisionId = datos is Map ? datos['division_id'] : null;
    return AvisoReal(
      id: '$id',
      tipo: '${fila['tipo'] ?? ''}',
      texto: '$texto',
      sanId: san == null || '$san'.isEmpty ? null : '$san',
      fechaId: fechaId == null || '$fechaId'.isEmpty ? null : '$fechaId',
      pagoId: pagoId == null || '$pagoId'.isEmpty ? null : '$pagoId',
      divisionId: divisionId == null || '$divisionId'.isEmpty ? null : '$divisionId',
      leida: fila['leida'] == true,
      pendiente: fila['pendiente'] == true,
      creada: DateTime.tryParse('${fila['creada']}')?.toLocal() ?? DateTime.now(),
    );
  }
}

/// Palabras que la base mete dentro de un aviso y que la app no escribe en ningún otro sitio: aquí quedan como
/// claves para que `trServidor` las encuentre en los catálogos.
const List<String> palabrasDeAviso = <String>[
  // idiomas: claves
  'comisión', 'ganancia', 'sin comprobante', 'cambió el día de pago',
  // Sin san o sin nombre: «otro san», «lo envió otra persona», «Alguien».
  'otro san', 'lo envió otra persona', 'Alguien',
  '{concepto} del {fecha}',
  'el {fecha}', // idiomas: clave (rifa)
  // idiomas: dentro
];

const List<String> _mesesCortos = <String>[
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic', // idiomas: clave
];

/// Cuánto hace que pasó: «ahora», «hace 5 min», «hace 3 h», «ayer», «6 dic» (con el año si es otro).
String cuandoTexto(DateTime creada, DateTime ahora) {
  final Duration d = ahora.difference(creada);
  if (d.inMinutes < 1) return tr('ahora');
  if (d.inMinutes < 60) return tr('hace {inMinutes} min', {'inMinutes': d.inMinutes});
  if (d.inHours < 24) return tr('hace {inHours} h', {'inHours': d.inHours});
  final int dias = diasEntre(creada, ahora);
  if (dias == 1) return tr('ayer');
  final String dia = '${creada.day} ${tr(_mesesCortos[creada.month - 1])}';
  return creada.year == ahora.year ? dia : '$dia ${creada.year}';
}

/// Días de calendario entre [antes] y [despues] (0 = el mismo día).
int diasEntre(DateTime antes, DateTime despues) => DateTime.utc(despues.year, despues.month, despues.day)
    .difference(DateTime.utc(antes.year, antes.month, antes.day))
    .inDays;

/// Los avisos de la persona: carga, error y la lista. Las pantallas lo escuchan.
class AvisosReales extends ChangeNotifier {
  List<AvisoReal> lista = const <AvisoReal>[];
  bool cargando = false;
  String? error;

  Future<void>? _enCurso;
  bool _vigilando = false;

  /// Lo que cuenta la campanita: los pendientes (aunque ya estén leídos) y los demás sin leer.
  int get sinLeer => lista.where((AvisoReal a) => a.pendiente || !a.leida).length;

  bool get hayPorMarcar => lista.any((AvisoReal a) => !a.leida);

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  /// Lee los avisos. Si ya hay una lectura en curso, espera esa (sin llamadas dobles).
  Future<void> cargar() => _enCurso ??= _leer().whenComplete(() => _enCurso = null);

  Future<void> _leer() async {
    if (!_vigilando) {
      _vigilando = true;
      sesionReal.addListener(_alCambiarSesion);
    }
    cargando = true;
    error = null;
    notifyListeners();
    try {
      final Object? r = await vigilarSesion(() => servidor.rpc('mis_avisos', <String, Object?>{'p_limite': 50}));
      final List<AvisoReal> nueva = <AvisoReal>[];
      if (r is List) {
        for (final Object? f in r) {
          if (f is! Map) continue;
          final AvisoReal? a = AvisoReal.deFila(Map<String, Object?>.from(f));
          // Los reportes ya no son avisos (se ven en el panel de administración): si queda alguno viejo, no se enseña ni
          // cuenta.
          if (a != null && a.tipo != 'reporte') nueva.add(a);
        }
      }
      lista = nueva;
    } on ErrorDeServidor catch (e) {
      if (e.funcionNoExiste) {
        // El servidor todavía no tiene la función: como si no hubiera avisos.
        lista = const <AvisoReal>[];
      } else if (!e.sesionVencida) {
        error = e.mensaje;
      }
    }
    cargando = false;
    notifyListeners();
  }

  /// Marca todos como leídos. Si falla no cambia nada y no enseña error.
  Future<void> marcarLeidos() async {
    if (!hayPorMarcar) return;
    try {
      await vigilarSesion(() => servidor.rpc('marcar_leidas'));
    } on ErrorDeServidor {
      return;
    }
    lista = <AvisoReal>[
      for (final AvisoReal a in lista)
        AvisoReal(
          id: a.id, tipo: a.tipo, texto: a.texto, sanId: a.sanId, leida: true, creada: a.creada,
          fechaId: a.fechaId, pagoId: a.pagoId, divisionId: a.divisionId, pendiente: a.pendiente),
    ];
    notifyListeners();
  }

  /// El servidor tiene `ocultar_aviso`/`ocultar_avisos` (DB38). Mientras no se sepa lo contrario se
  /// supone que sí; si responde «no existe», la pantalla queda como antes (sin deslizar ni «Borrar los avisos»).
  bool puedeOcultar = true;

  /// Quita el aviso de la lista al momento y lo oculta en el servidor. Si falla, el aviso vuelve a su
  /// lugar. Devuelve el texto del error de red, o nulo si salió bien (o si el servidor no tiene la función).
  Future<String?> ocultar(String id) async {
    final int i = lista.indexWhere((AvisoReal a) => a.id == id);
    if (i < 0) return null;
    final AvisoReal quitado = lista[i];
    lista = <AvisoReal>[...lista]..removeAt(i);
    notifyListeners();
    try {
      await vigilarSesion(() => servidor.rpc('ocultar_aviso', <String, Object?>{'p_id': id}));
      return null;
    } on ErrorDeServidor catch (e) {
      final List<AvisoReal> vuelta = <AvisoReal>[...lista];
      vuelta.insert(i.clamp(0, vuelta.length), quitado);
      lista = vuelta;
      if (e.funcionNoExiste) puedeOcultar = false;
      notifyListeners();
      return e.funcionNoExiste || e.sesionVencida ? null : e.mensaje;
    }
  }

  /// Oculta los avisos que no son pendientes, uno por uno (`ocultar_aviso`); los pendientes se quedan.
  /// Devuelve el texto del error si falló a medias; si no, nulo.
  Future<String?> ocultarLosNoPendientes() async {
    for (final String id in <String>[
      for (final AvisoReal a in lista)
        if (!a.pendiente) a.id,
    ]) {
      try {
        await vigilarSesion(() => servidor.rpc('ocultar_aviso', <String, Object?>{'p_id': id}));
      } on ErrorDeServidor catch (e) {
        if (e.funcionNoExiste) {
          puedeOcultar = false;
          notifyListeners();
          return null;
        }
        return e.sesionVencida ? null : e.mensaje;
      }
      lista = <AvisoReal>[
        for (final AvisoReal a in lista)
          if (a.id != id) a,
      ];
      notifyListeners();
    }
    return null;
  }

  /// Olvida todo (al cerrar o vencer la sesión).
  void limpiar() {
    lista = const <AvisoReal>[];
    cargando = false;
    error = null;
    puedeOcultar = true;
    notifyListeners();
  }
}

/// Los avisos del modo real (global, como `sanesReales`).
final AvisosReales avisosReales = AvisosReales();
