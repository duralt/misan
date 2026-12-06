import '../datos.dart';
import '../servidor/servidor.dart';
import 'sanes_reales.dart';
import 'sesion_real.dart';

// Las acciones del modo real: cada una es UNA llamada a una función del servidor y después se
// vuelven a leer los sanes. Aquí no se decide nada del dinero: si el servidor se niega, su
// mensaje (ya en español) es lo que se enseña.

String fechaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// [unidades] del modelo en números del servidor: 1, 2… o 0.5, 1.5…
num numerosDelServidor(int unidades, int escala) =>
    unidades % escala == 0 ? unidades ~/ escala : unidades / escala;

String ordenDelServidor(OrdenSan o) {
  switch (o) {
    case OrdenSan.sorteo:
      return 'sorteo_app';
    case OrdenSan.rifaCadaEntrega:
      return 'rifa_cada_entrega';
    case OrdenSan.papelitos:
    case OrdenSan.acuerdo:
      return 'a_mano';
  }
}

/// Lo que se le manda a `crear_san` por un san de «Nuevo san».
Map<String, Object?> datosDeCrear(SanNuevo n) {
  final bool porNumeros = n.porNumeros;
  final int escala = n.escala;
  final int porFecha = porNumeros ? n.numerosPorFecha : 1;
  // Mis números al crear: uno (o ½ si el tope es de medio); en /armar se ponen los de verdad.
  final int misUnidades = porNumeros && n.topeNumeros < escala ? n.topeNumeros : escala;
  return <String, Object?>{
    'nombre': n.nombre.trim(),
    'modalidad': porNumeros ? 'por_numeros' : 'igual',
    'frecuencia': n.calendario.frecuencia.name,
    'dias': List<int>.of(n.calendario.dias),
    'cuota': n.cuota,
    'cupo': porNumeros ? n.participantes * porFecha ~/ escala : n.participantes,
    'numeros_por_fecha': porNumeros ? porFecha ~/ escala : 1,
    if (porNumeros && n.topeNumeros % escala == 0) 'tope_por_persona': n.topeNumeros ~/ escala,
    'pago_via': n.pagoVia == PagoVia.organizadora ? 'organizadora' : 'directo',
    'gracia_dias': n.gracia,
    'orden': ordenDelServidor(n.orden),
    'primer_pago': fechaIso(n.primerPago),
    'mis_numeros': numerosDelServidor(misUnidades, escala),
    'medios': n.medios,
    'ganancia_pct': n.gananciaPct,
  };
}

/// Lo que se le manda a `armar_san` por lo armado en /armar. Con [soloPedidos] (san que se sortea
/// en la app) solo van los turnos que quien organiza puso a mano; el resto lo sortea el servidor.
({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) datosDeArmar(
    Armado a, {required bool soloPedidos}) {
  final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
    for (int i = 0; i < a.fechas.length; i++) <String, Object?>{'n': i + 1, 'fecha': fechaIso(a.fechas[i])},
  ];
  final List<Map<String, Object?>> gente = <Map<String, Object?>>[];
  for (final PersonaArmada p in a.personas) {
    final int suyos = a.numerosDe(p.id);
    if (suyos <= 0) continue;
    final bool esQuienOrganiza = p.id == a.organizaId;
    gente.add(<String, Object?>{
      'nombre': p.nombre,
      'numeros': numerosDelServidor(suyos, a.escala),
      if (esQuienOrganiza) 'yo': true else 'telefono': p.telefono,
      'cobros': <Map<String, Object?>>[
        for (final Puesto x in a.puestos)
          if (x.personaId == p.id && x.fecha != null && (!soloPedidos || x.pedido))
            <String, Object?>{
              'n': x.fecha! + 1,
              'numeros': numerosDelServidor(x.numeros, a.escala),
              'pedido': soloPedidos || x.pedido,
            },
      ],
    });
  }
  return (fechas: fechas, gente: gente);
}

/// Llama a [funcion] una sola vez y vuelve a leer los sanes.
Future<Object?> _llamarYLeer(String funcion, Map<String, Object?> datos) async {
  final Object? r = await vigilarSesion(() => servidor.rpc(funcion, datos));
  await sanesReales.cargar();
  return r;
}

/// Crea el san y devuelve su id.
Future<String> crearSanReal(SanNuevo n) async {
  final Object? id = await _llamarYLeer('crear_san', <String, Object?>{'p': datosDeCrear(n)});
  return '$id';
}

Future<void> armarSanReal(String sanId, Armado a, {required bool soloPedidos}) async {
  final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) d =
      datosDeArmar(a, soloPedidos: soloPedidos);
  await _llamarYLeer('armar_san', <String, Object?>{'p_san': sanId, 'p_fechas': d.fechas, 'p_gente': d.gente});
}

/// El sorteo del servidor. Devuelve la clave; si no hubo reparto, lanza el mensaje del servidor.
Future<String> sortearReal(String sanId) async {
  final Object? r = await _llamarYLeer('sortear_reparto', <String, Object?>{'p_san': sanId});
  final Map<String, Object?> m = r is Map ? Map<String, Object?>.from(r) : <String, Object?>{};
  if (m['ok'] != true) {
    throw ErrorDeServidor('${m['mensaje'] ?? 'No se pudo sortear. Vuelve a intentarlo.'}');
  }
  return '${m['clave'] ?? ''}';
}

Future<void> activarSanReal(String sanId) async {
  await _llamarYLeer('activar_san', <String, Object?>{'p_san': sanId});
}

/// «Cómo se comprueba» con lo que guarda el servidor: la clave, cuántos entraron y qué sale al
/// repetirlo (sin cambiar nada).
Future<({String clave, int entraron, int fuera, RepeticionSorteo repeticion})> comprobarSorteoReal(
    String sanId) async {
  final Object? v = await vigilarSesion(() => servidor.rpc('ver_sorteo', <String, Object?>{'p_san': sanId}));
  final Object? r = await vigilarSesion(() => servidor.rpc('repetir_sorteo', <String, Object?>{'p_san': sanId}));
  final Map<String, Object?> ver = v is Map ? Map<String, Object?>.from(v) : <String, Object?>{};
  final Map<String, Object?> rep = r is Map ? Map<String, Object?>.from(r) : <String, Object?>{};
  final Object? entrada = ver['entrada'];
  final List<Object?> entran =
      entrada is Map && entrada['entran'] is List ? List<Object?>.from(entrada['entran'] as List) : const <Object?>[];
  final List<Object?> fuera = ver['fuera'] is List ? List<Object?>.from(ver['fuera'] as List) : const <Object?>[];
  final List<String> movidos = <String>[];
  final bool igual = rep['igual'] == true;
  if (!igual) {
    final Object? cambios = rep['diferencias'];
    if (cambios is List) {
      for (final Object? c in cambios) {
        final String n = c is Map ? '${c['nombre'] ?? ''}' : '';
        if (n.isNotEmpty && !movidos.contains(n)) movidos.add(n);
      }
    }
    if (movidos.isEmpty) movidos.add('la lista cambió');
  }
  final int total = entran.length;
  return (
    clave: '${ver['clave'] ?? ''}',
    entraron: total,
    fuera: fuera.length,
    repeticion: RepeticionSorteo(total, igual ? total : (total > movidos.length ? total - movidos.length : 0), movidos),
  );
}
