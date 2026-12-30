import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

import 'almacen/almacen_base.dart';
import 'datos/armar_tipos.dart';
import 'datos/avisos_registro.dart';
import 'datos/divisiones.dart';
import 'datos/fechas.dart';
import 'datos/reparto.dart';
import 'datos/san_nuevo.dart';
import 'datos/textos.dart';
import 'excel.dart' show miembroImportado;
import 'idioma.dart';
import 'moneda.dart';
import 'libro.dart'
    show
        EntregaDelSan,
        EstadoMovimiento,
        RegistroPago,
        deudasDe,
        entregasDe,
        fechaActualDe,
        semillaDelLibro,
        transferenciasDeEntrega;
import 'paises.dart';
import 'servidor/modo.dart' show modoReal;
import 'salidas.dart';
import 'sin_terminar.dart' show armadoAJson, armadoDeJson, miembroAJson, miembroDeJson, sinTerminar;

export 'datos/armar_tipos.dart';
export 'datos/avisos_registro.dart';
export 'datos/divisiones.dart';
export 'datos/fechas.dart';
export 'datos/reparto.dart';
export 'datos/san_nuevo.dart';
export 'datos/textos.dart';
export 'moneda.dart';

part 'datos/armado.dart';
part 'datos/armar_san.dart';
part 'datos/cobros.dart';
part 'datos/estado/armado_y_plantillas.dart';
part 'datos/estado/cuotas_y_revision.dart';
part 'datos/estado/divisiones.dart';
part 'datos/estado/historial.dart';
part 'datos/estado/libro.dart';
part 'datos/estado/pagos_y_bandeja.dart';
part 'datos/estado/rifas.dart';
part 'datos/estado/salidas_y_cubiertas.dart';
part 'datos/estado_app.dart';
part 'datos/muestra.dart';
part 'datos/rifa_y_sorteo.dart';
part 'datos/san.dart';

enum Rol { administras, participas }

enum EstadoTurno { recibio, proximo, futuro }

enum EstadoCuota { confirmado, porConfirmar, pendiente, atrasado, noLlego, propia }

enum OrdenSan { sorteo, papelitos, acuerdo, rifaCadaEntrega }

/// Cuándo se rifa en «se rifa en cada entrega»: al reunir el dinero (todos le pagan a la
/// organizadora) o unos días antes (cada quien le paga directo al que salió).
enum CuandoRifa { alReunir, diasAntes }

enum PagoFamiliar { pendiente, enviado, confirmado }

enum TipoDocumento { cedula, pasaporte }

/// Cómo se reparten los turnos: una cuota igual para todos, o por números.
enum ModalidadSan { igual, porNumeros }

/// En «por números»: quién decide cuántos números lleva cada quien.
enum AsignaNumeros { organizadora, cadaQuien }

/// A quién se le paga: directo a quien cobra o a la organizadora, que recoge y reparte.
enum PagoVia { directo, organizadora }

enum EstadoCambio { pendiente, aprobado, rechazado }

// ---------- La costura entre la maqueta y el modo real ----------

/// En el modo real: si [m] no usa la app en el san [sanId] (lo pone `lib/real/sanes_reales.dart`).
bool Function(String sanId, Miembro m)? sinAppDelServidor;

/// Si [m] no usa la app en [san] («La llevo yo»): en el modo real lo dice el servidor.
/// Mientras [estado] se crea (los sanes de muestra se arman ahí) solo vale la muestra: mirar
/// [estado] en ese momento se llamaría a sí mismo.
bool esSinApp(San san, Miembro m) {
  if (modoReal) return sinAppDelServidor?.call(san.id, m) ?? false;
  if (!_estadoCreado) return EstadoApp._sinAppDeMuestra.contains('${san.id}|${m.clave}');
  return estado.esSinApp(san.id, m);
}

/// La persona de la sesión en el modo real (la pone `lib/real/sanes_reales.dart`).
Miembro? yoDelServidor;

/// Los sanes leídos del servidor, ya armados con el modelo de la maqueta (modo real).
List<San> sanesDelServidor = const <San>[];

/// Mientras no se sabe quién es (antes de leer la persona) en el modo real.
const Miembro _nadie = Miembro('', '', '',
    cuenta: CuentaCobro(banco: '', tipo: '', numero: '', titular: '', documento: ''));

/// Una cuenta vacía: en el modo real las cuentas de cobro no se leen todavía.
const CuentaCobro cuentaVacia = CuentaCobro(banco: '', tipo: '', numero: '', titular: '', documento: '');

/// La persona de la sesión: Yokasta en la maqueta; en el modo real, mi persona.
Miembro get yo => modoReal ? (yoDelServidor ?? _nadie) : Gente.yokasta;

/// Solo para pruebas: reemplaza la lista de sanes de la persona (p. ej. quien no organiza ninguno).
/// Solo se lee en modo de depuración: en una app publicada no tiene ningún efecto.
@visibleForTesting
List<San>? sanesDePrueba;

/// El San de Contabilidad y el del barrio, ya con las divisiones aceptadas. Es la única puerta:
/// ninguna pantalla lee la constante cruda de la demostración.
San get contabilidad => sanPorId('contabilidad')!;
San get barrio => sanPorId('barrio')!;

/// Los sanes de la persona, en el orden de Sanes, con las divisiones de número ya aceptadas.
List<San> get sanesTodos => modoReal
    ? sanesDelServidor
    : <San>[
      for (final San s in (kDebugMode ? sanesDePrueba : null) ?? <San>[oficina, familiar, _contabilidadBase, _barrioBase])
        sanConSalidas(sanConDivisiones(s)),
    ];

/// El san de una división (por su id), o nulo. Incluye el san de la cooperativa, que no sale en
/// Sanes pero sí se arma.
San? sanDeDivision(String? id) {
  if (id == null) return null;
  if (modoReal) return sanPorId(id);
  for (final San s in sanesTodos) {
    if (s.id == id) return s;
  }
  if (id == cooperativa.id) return sanConSalidas(sanConDivisiones(cooperativa));
  // Una invitación todavía en formación: el san es de quien la hizo.
  final SanNuevo? n = sanDeInvitacion(id);
  return n == null ? null : sanEnFormacion(n);
}

/// [base] con las divisiones de número que ya aceptaron la otra persona y quien organiza:
/// quien dividió baja a su parte, la persona nueva entra con la suya y cobra en la MISMA
/// fecha. Lo que pagan y cobran entre las dos es igual a lo de antes de dividir. Sin
/// divisiones aceptadas devuelve [base] tal cual.
San sanConDivisiones(San base) {
  if (!base.porNumeros && !base.seRifa) return base;
  if (!_estadoCreado) return base;
  final List<DivisionDeNumero> hechas = estado.divisionesAceptadas(base.id);
  if (hechas.isEmpty) return base;
  final List<Participacion> gente = List<Participacion>.of(base.participaciones);
  List<List<Cobro>>? cobros = base.porNumeros ? base.cobros : null;
  for (final DivisionDeNumero d in hechas) {
    final int unidades = d.mitadesPasa * base.escala ~/ 2;
    if (unidades <= 0) continue; // nunca un miembro con 0 números
    final Miembro nuevo = estado.miembroDeDivision(d);
    final int i = gente.indexWhere((Participacion p) => p.miembro == d.contexto.de);
    if (i < 0 || gente[i].numeros < unidades) continue;
    final Participacion de = gente[i];
    if (de.numeros == unidades) {
      gente.removeAt(i);
    } else {
      gente[i] = Participacion(de.miembro, de.numeros - unidades, recibeVia: de.recibeVia);
    }
    gente.add(Participacion(nuevo, unidades, recibeVia: de.recibeVia));
    if (cobros != null) {
      cobros = <List<Cobro>>[
        for (final List<Cobro> fecha in cobros)
          <Cobro>[
            for (final Cobro c in fecha)
              if (c.miembro == d.contexto.de) ...<Cobro>[
                if (c.numeros - unidades > 0) Cobro(c.miembro, c.numeros - unidades),
                Cobro(nuevo, unidades),
              ] else
                c,
          ],
      ];
    }
  }
  return San(
    id: base.id,
    nombre: base.nombre,
    rol: base.rol,
    cuota: base.cuota,
    frecuencia: base.frecuencia,
    numeros: base.numeros,
    ganancia: base.ganancia,
    gananciaPct: base.gananciaPct,
    entrega: base.entrega,
    fechaCuota: base.fechaCuota,
    proximo: base.proximo,
    tuNumero: base.tuNumero,
    administradora: base.administradora,
    turnos: base.turnos,
    cuotas: base.cuotas,
    gracia: base.gracia,
    orden: base.orden,
    ordenFecha: base.ordenFecha,
    ordenPor: base.ordenPor,
    clave: base.clave,
    modalidad: base.modalidad,
    pagoVia: base.pagoVia,
    asignaNumeros: base.asignaNumeros,
    valorNumero: base.valorNumero,
    topeNumeros: base.topeNumeros,
    numerosPorFecha: base.numerosPorFecha,
    participaciones: gente,
    calendario: base.calendario,
    primerPago: base.primerPago,
    cuandoRifa: base.cuandoRifa,
    diasAntesRifa: base.diasAntesRifa,
    pedidos: base.pedidos,
    fechasFijas: base.fechasFijas ?? (cobros == null ? null : base.fechasCobro),
    cobrosFijos: cobros ?? base.cobrosFijos,
    escala: base.escala,
    moneda: base.moneda,
  );
}

/// [base] con las salidas ya hechas: el número y su fecha pasan a quien los tomó (en los turnos,
/// en los cobros y en lo que lleva cada quien), y quien salió ya no está. Lo que pasó antes lo
/// sigue contando el libro con [Traspaso]: quien salió pagó hasta donde pagó. Sin salidas hechas
/// devuelve [base] tal cual.
San sanConSalidas(San base) {
  if (!_estadoCreado) return base;
  final List<SalidaDeSan> hechas = estado.salidasCompletas(base.id);
  if (hechas.isEmpty) return base;
  List<Turno> turnos = base.turnos;
  List<CuotaMiembro> cuotas = base.cuotas;
  final List<Participacion> gente = List<Participacion>.of(base.participaciones);
  List<List<Cobro>>? cobros = base.porNumeros ? base.cobros : null;
  for (final SalidaDeSan s in hechas) {
    final Miembro de = s.quien;
    final Miembro a = s.tomador!;
    turnos = <Turno>[
      for (final Turno t in turnos) t.miembro == de ? Turno(t.numero, a, t.fecha) : t,
    ];
    final bool aYaEstaba = cuotas.any((CuotaMiembro c) => c.miembro == a);
    cuotas = <CuotaMiembro>[
      for (final CuotaMiembro c in cuotas)
        if (c.miembro != de)
          c
        else if (!aYaEstaba)
          CuotaMiembro(a, c.estado, c.detalle, capturaRepetida: c.capturaRepetida),
    ];
    final int i = gente.indexWhere((Participacion p) => p.miembro == de);
    if (i >= 0) {
      final Participacion quien = gente.removeAt(i);
      final int j = gente.indexWhere((Participacion p) => p.miembro == a);
      if (j >= 0) {
        gente[j] = Participacion(a, gente[j].numeros + quien.numeros, recibeVia: gente[j].recibeVia);
      } else {
        gente.add(Participacion(a, quien.numeros, recibeVia: quien.recibeVia));
      }
    }
    if (cobros != null) {
      cobros = <List<Cobro>>[
        for (final List<Cobro> fecha in cobros)
          <Cobro>[
            for (final Cobro c in fecha)
              if (c.miembro == de)
                Cobro(
                  a,
                  c.numeros + fecha.where((Cobro x) => x.miembro == a).fold(0, (int n, Cobro x) => n + x.numeros),
                )
              else if (c.miembro != a || !fecha.any((Cobro x) => x.miembro == de))
                c,
          ],
      ];
    }
  }
  return San(
    id: base.id,
    nombre: base.nombre,
    rol: base.rol,
    cuota: base.cuota,
    frecuencia: base.frecuencia,
    numeros: base.numeros,
    ganancia: base.ganancia,
    gananciaPct: base.gananciaPct,
    entrega: base.entrega,
    fechaCuota: base.fechaCuota,
    proximo: base.proximo,
    tuNumero: base.tuNumero,
    administradora: base.administradora,
    turnos: turnos,
    cuotas: cuotas,
    gracia: base.gracia,
    orden: base.orden,
    ordenFecha: base.ordenFecha,
    ordenPor: base.ordenPor,
    clave: base.clave,
    modalidad: base.modalidad,
    pagoVia: base.pagoVia,
    asignaNumeros: base.asignaNumeros,
    valorNumero: base.valorNumero,
    topeNumeros: base.topeNumeros,
    numerosPorFecha: base.numerosPorFecha,
    participaciones: gente,
    calendario: base.calendario,
    primerPago: base.primerPago,
    cuandoRifa: base.cuandoRifa,
    diasAntesRifa: base.diasAntesRifa,
    pedidos: base.pedidos,
    fechasFijas: base.fechasFijas ?? (cobros == null ? null : base.fechasCobro),
    cobrosFijos: cobros ?? base.cobrosFijos,
    escala: base.escala,
    moneda: base.moneda,
  );
}

/// Un san de demostración aparte (no sale en Sanes): siete personas a RD$1,000, ya cobró Ramón P. y
/// debe las cuotas del 15 y del 30 de noviembre. Sirve para ver la deuda en el cuadre y probar
/// «La cubro yo» sin tocar las cifras de los demás sanes.
// idiomas: fuera
const San sanDemoDeuda = San(
  id: 'demo-deuda',
  nombre: 'San de la cuadra',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'quincenal',
  numeros: 7,
  ganancia: 0,
  entrega: 7000,
  fechaCuota: '15 dic',
  proximo: 7,
  tuNumero: 7,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '1 sep',
  ordenPor: 'Yokasta R.',
  clave: 'CUAD-2026',
  turnos: <Turno>[
    Turno(1, Gente.ana, '15 sep'),
    Turno(2, Gente.ramon, '30 sep'),
    Turno(3, Gente.massiel, '15 oct'),
    Turno(4, Gente.pedro, '30 oct'),
    Turno(5, Gente.wanda, '15 nov'),
    Turno(6, Gente.junior, '30 nov'),
    Turno(7, Gente.yokasta, '15 dic'),
  ],
  cuotas: <CuotaMiembro>[
    CuotaMiembro(Gente.yokasta, EstadoCuota.propia, 'Tu propia cuota · cuenta como pagada'),
    CuotaMiembro(Gente.ana, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.ramon, EstadoCuota.atrasado, 'Debe la del 15 nov y la del 30 nov'),
    CuotaMiembro(Gente.massiel, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.pedro, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.wanda, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.junior, EstadoCuota.pendiente, 'Vence el 15 dic'),
  ],
);

// idiomas: dentro

/// Una sola regla para todo lo que es de quien organiza: el rol va por san.
bool puedeOrganizar(San san) {
  final Map<String, Rol>? deLaPrueba = kDebugMode ? rolesDePrueba : null;
  return (deLaPrueba?[san.id] ?? san.rol) == Rol.administras;
}

/// Solo para pruebas: el rol de la persona en cada san (por id), en vez del que trae el san.
/// Solo se lee en modo de depuración: en una app publicada no tiene ningún efecto.
@visibleForTesting
Map<String, Rol>? rolesDePrueba;

/// Los que administra: de aquí salen «administras N», Recordatorios y Plus.
List<San> get sanesQueAdministras => sanesTodos.where(puedeOrganizar).toList();

/// La ruta de la pantalla propia de cada san.
String rutaDeSan(San san) {
  if (modoReal) return '/san/${san.id}';
  switch (san.id) {
    case 'familiar':
      return '/san/familiar';
    case 'contabilidad':
      return '/san/contabilidad';
    case 'barrio':
      return '/san/barrio';
    default:
      return '/san/oficina';
  }
}

List<String> get idsSanesAdministrados =>
    sanesQueAdministras.map((San s) => s.id).toList();

/// «4 sanes · administras 3»: la línea de la banda de Sanes y de Perfil.
String get resumenSanes => tr('{sanesTodos} sanes · administras {sanesQueAdministras}', {'sanesTodos': sanesTodos.length, 'sanesQueAdministras': sanesQueAdministras.length});

/// Cómo se nombran los cuatro canales en una frase: «notificación y correo».
String textoCanales(List<bool> marcados) {
  final List<String> nombres = <String>[tr('notificación'), tr('correo'), 'WhatsApp', 'SMS'];
  final List<String> activos = <String>[
    for (int i = 0; i < nombres.length; i++)
      if (marcados[i]) nombres[i],
  ];
  if (activos.isEmpty) return '';
  if (activos.length == 1) return activos.first;
  return tr('{activos} y {activos2}', {'activos': activos.sublist(0, activos.length - 1).join(', '), 'activos2': activos.last});
}

/// Vista previa del recordatorio de cada san que administras.
String vistaPreviaRecordatorio(String id) {
  switch (id) {
    case 'contabilidad':
      return tr('Hola, Eddy. Te recordamos que tus 4 números del San de Contabilidad ({dinero}) vencen el dom 27 dic. Esa fecha cobran Junior M. y Ana Lucía F. — MiSan', {'dinero': contabilidad.dinero(4000)});
    case 'barrio':
      return tr('Hola, Ramón. Te recordamos que la cuota del San del barrio ({dinero}) vence el sáb 5 dic. Ese día se rifa quién recibe los {dinero2}. — MiSan', {'dinero': barrio.dinero(1000), 'dinero2': barrio.dinero(8000)});
    default:
      return tr('Hola, Darío. Te recordamos que la cuota del San de la oficina ({dinero}) vence el 15 dic. Este turno recibe Yokasta Rodríguez. — MiSan', {'dinero': oficina.dinero(2000)});
  }
}

/// La moneda del san [sanId], para las filas del servidor que solo traen el id del san (cuotas, pagos). Nula si ese
/// san no está entre los de la persona: nunca se da por hecho que es en pesos.
Moneda? monedaDe(String? sanId) => sanId == null ? null : sanPorId(sanId)?.moneda;

/// Un importe del san [sanId], con su moneda; de un san desconocido, el número solo («1,500»).
String dineroDe(String? sanId, int n) => escribirDinero(n, monedaDe(sanId));

/// La única puerta para leer un san por su id, con las divisiones aceptadas. Nulo si ese san no
/// existe (nunca se cae a otro).
San? sanPorId(String id) {
  if (modoReal) {
    for (final San s in sanesDelServidor) {
      if (s.id == id) return s;
    }
    return null;
  }
  final San? base = switch (id) {
    'oficina' => oficina,
    'familiar' => familiar,
    'contabilidad' => _contabilidadBase,
    'barrio' => _barrioBase,
    'cooperativa' => cooperativa,
    'demo-deuda' => sanDemoDeuda,
    _ => null,
  };
  return base == null ? null : sanConSalidas(sanConDivisiones(base));
}

final EstadoApp estado = _crearEstado();

/// Verdadero cuando [estado] ya existe: mientras se crea, [sanesTodos] no puede mirar las
/// divisiones (se llamaría a sí mismo).
bool _estadoCreado = false;

EstadoApp _crearEstado() {
  final EstadoApp e = EstadoApp();
  _estadoCreado = true;
  return e;
}
