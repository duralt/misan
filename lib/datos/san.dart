part of '../datos.dart';

/* tr() llega por las importaciones de ../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../idioma.dart';
*/

class Miembro {
  const Miembro(
    this.nombre,
    this.corto,
    this.iniciales, {
    this.aceptoWhatsApp = true,
    this.avatar,
    this.telefono = '',
    required this.cuenta,
    this.id = '',
  });

  /// El identificador propio de la persona en MiSan: no cambia con el nombre ni con el celular.
  /// Vacío solo en personas de antes de 0.16.4, que se reconocen como antes (véase [clave]).
  final String id;
  final String nombre;
  final String corto;
  final String iniciales;
  final bool aceptoWhatsApp;

  /// Internacional, «+18095550141». Los de muestra llevan uno ficticio.
  final String telefono;

  /// Índice (0 a 7) del avatar elegido; null si usa iniciales.
  final int? avatar;
  final CuentaCobro cuenta;

  /// Con qué se reconoce a la persona en el libro: su identificador. Una persona de antes sin
  /// identificador se reconoce por su celular y, si no tiene, por su nombre.
  String get clave => id.isNotEmpty ? id : (telefono.isNotEmpty ? telefono : nombre);
}

class Turno {
  const Turno(this.numero, this.miembro, this.fecha);
  final int numero;
  final Miembro miembro;
  final String fecha;
}

class CuotaMiembro {
  const CuotaMiembro(this.miembro, this.estado, this.detalle, {this.capturaRepetida = false});
  final Miembro miembro;
  final EstadoCuota estado;
  final String detalle;

  /// La captura que envió ya se había usado en otro pago.
  final bool capturaRepetida;
}

class San {
  const San({
    required this.id,
    required this.nombre,
    required this.rol,
    required this.cuota,
    required this.frecuencia,
    required this.numeros,
    required this.ganancia,
    this.gananciaPct = 0,
    required this.entrega,
    required this.fechaCuota,
    required this.proximo,
    required this.tuNumero,
    required this.administradora,
    required this.turnos,
    required this.cuotas,
    required this.gracia,
    required this.orden,
    required this.ordenFecha,
    required this.ordenPor,
    this.clave,
    this.modalidad = ModalidadSan.igual,
    this.pagoVia = PagoVia.directo,
    this.asignaNumeros = AsignaNumeros.organizadora,
    int? valorNumero,
    int? topeNumeros,
    int? numerosPorFecha,
    List<Participacion>? participaciones,
    this.calendario,
    this.primerPago,
    this.cuandoRifa = CuandoRifa.alReunir,
    this.diasAntesRifa = 2,
    this.fechasFijas,
    this.cobrosFijos,
    this.pedidos = const <int, int>{},
    this.escala = 1,
    this.quienOrganiza,
    this.entregadas,
    this.migracion,
    this.migradoHasta,
    this.topePersonas,
    this.sabePersonas = false,
    this.pideFecha = false,
    this.moneda = Moneda.dop,
  })  : _valorNumero = valorNumero,
        _topeNumeros = topeNumeros,
        _numerosPorFecha = numerosPorFecha,
        _participaciones = participaciones;

  /// Dos sanes son el mismo si tienen el mismo id: tras una división aceptada el san cambia de
  /// cifras pero sigue siendo ese san.
  @override
  bool operator ==(Object other) => other is San && other.id == id;

  @override
  int get hashCode => id.hashCode;

  final String id;
  final String nombre;
  final Rol rol;
  final int cuota;

  /// La moneda del san (una sola).
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);
  final String frecuencia;
  final int numeros;

  /// 0 = sin ganancia.
  final int ganancia;

  /// Porcentaje de cada entrega que gana quien organiza (0 a 10). Es lo que vale; [ganancia] ya no
  /// se usa.
  final int gananciaPct;

  /// Tope de personas del san (opcional; solo modo real). Nulo = sin tope.
  final int? topePersonas;

  /// Verdadero si el servidor ya manda `tope_personas` (si no, la app no enseña nada de personas).
  final bool sabePersonas;

  /// Modo real: cada quien puede decir cuándo prefiere cobrar (`sanes.pide_fecha`).
  final bool pideFecha;

  /// La ganancia de quien organiza sobre una entrega de [cobro] pesos (hacia abajo).
  int gananciaDe(int cobro) => cobro * gananciaPct ~/ 100;
  final int entrega;
  final String fechaCuota;
  final int proximo;
  final int tuNumero;
  final String administradora;
  final List<Turno> turnos;
  final List<CuotaMiembro> cuotas;

  /// Días de gracia antes de marcar un atraso.
  final int gracia;
  final OrdenSan orden;
  final String ordenFecha;
  final String ordenPor;

  /// Clave del sorteo en la app (solo si [orden] es sorteo).
  final String? clave;

  // ---------- Modalidad «por números» ----------

  final ModalidadSan modalidad;
  final PagoVia pagoVia;

  /// Quién decidió cuántos números lleva cada quien (no aplica en «igual»).
  final AsignaNumeros asignaNumeros;
  final int? _valorNumero;
  final int? _topeNumeros;
  final int? _numerosPorFecha;
  final List<Participacion>? _participaciones;

  /// Calendario y primer pago (solo «por números»; en «igual» salen de [turnos]).
  final Calendario? calendario;
  final DateTime? primerPago;

  /// Solo si [orden] es `rifaCadaEntrega`.
  final CuandoRifa cuandoRifa;
  final int diasAntesRifa;

  /// Un san traído de Excel con fechas ya puestas: esas fechas y quién cobra en cada una
  /// (sin sorteo). Nulos en los demás.
  final List<DateTime>? fechasFijas;
  final List<List<Cobro>>? cobrosFijos;

  /// Quien pidió «el primero» (0) o «el último» (-1) al traer la lista, por la posición de la
  /// persona en [participaciones] (dos personas con el mismo nombre no se confunden).
  final Map<int, int> pedidos;

  /// Cuántas unidades tiene un número: 1 normalmente; 2 si el san admite medio número (entonces
  /// `numeros`, `numerosPorFecha`, `topeNumeros` y los números de cada quien van en medios).
  final int escala;

  /// Modo real: quién organiza (la misma persona que sale en [participaciones]).
  final Miembro? quienOrganiza;

  /// Modo real: si cada fecha de [fechasFijas] ya se entregó (lo dice el servidor).
  final List<bool>? entregadas;

  /// 0.40.0 (modo real): «pendiente» si el san viene de «Migrar un san» y todavía no empezó; «hecha» si ya se migró; nulo si es un san normal.
  final String? migracion;

  /// 0.41.0 (modo real): hasta qué fecha (n, desde 1) ya se había entregado fuera de MiSan cuando se pasó el san; nulo si no se pasó.
  final int? migradoHasta;

  /// Si es un san por migrar (se empieza con «Migrar san», no con «Empezar el san» de siempre).
  bool get porMigrar => migracion == 'pendiente';

  bool get medios => escala == 2;

  /// Lo que cobran [unidades] en total (exacto: con medios, el valor es par).
  int cobroDeUnidades(int unidades) => unidades * cobroPorNumero ~/ escala;

  /// Lo que le llega a [quien] por un cobro de [cobro]: menos su cuota y, si no organiza, la ganancia.
  int netoDeCobro(int cobro, Miembro quien) =>
      cobro - cuotaDe(quien) - (quien == organizadora ? 0 : gananciaDe(cobro));

  /// Lo que pagan [unidades] por fecha.
  int cuotaDeUnidades(int unidades) => unidades * valorNumero ~/ escala;

  bool get seRifa => orden == OrdenSan.rifaCadaEntrega;

  /// Clave de una rifa: `{CODIGO}-{AAAA-MM-DD}-{cuántos quedaban}-{XXXX}`, p. ej.
  /// BARRIO-2026-12-05-5-Q7KM. El sufijo se saca al azar al rifar: nadie puede adivinar antes quién sale,
  /// pero con la clave completa cualquiera puede comprobar la rifa después.
  String claveDeRifa(DateTime fecha, int quedaban, String sufijo) =>
      '$clave-${fecha.year}-${_dos(fecha.month)}-${_dos(fecha.day)}-$quedaban-$sufijo';

  bool get porNumeros => modalidad == ModalidadSan.porNumeros;

  /// 0.34.0: el san tiene las fechas a la medida (las de [fechasCobro], sin calendario parejo).
  bool get aMedida => frecuencia == frecuenciaAMedida;

  /// En «igual» es la cuota.
  int get valorNumero => _valorNumero ?? cuota;

  /// En «igual» vale 1.
  int get topeNumeros => _topeNumeros ?? 1;

  /// En «igual» vale 1.
  int get numerosPorFecha => _numerosPorFecha ?? 1;

  /// En «igual», cada persona de los turnos vale 1.
  List<Participacion> get participaciones =>
      _participaciones ??
      <Participacion>[for (final Turno t in turnos) Participacion(t.miembro, 1)];

  /// Quienes aparecen cobrando en más de una fecha (un san guardado antes de 0.15.8). Hoy cada
  /// persona cobra en una sola fecha; al abrirlo en /armar pasan a «Sin turno todavía».
  List<Miembro> get personasEnDosFechas {
    final Map<Miembro, int> veces = <Miembro, int>{};
    for (final List<Cobro> f in cobros) {
      for (final Miembro m in <Miembro>{for (final Cobro c in f) c.miembro}) {
        veces[m] = (veces[m] ?? 0) + 1;
      }
    }
    return <Miembro>[
      for (final MapEntry<Miembro, int> e in veces.entries)
        if (e.value > 1) e.key,
    ];
  }

  /// Quienes llevan una cantidad que no es medio ni entera (1½…): se marcan para corregir.
  List<Miembro> get personasConCantidadMala => <Miembro>[
        for (final Participacion p in participaciones)
          if (!cantidadValida(p.numeros, escala)) p.miembro,
      ];

  /// Suma de los números de todos.
  int get totalNumeros => participaciones.fold(0, (int a, Participacion p) => a + p.numeros);

  /// Total de números ÷ números por fecha. Debe dar exacto ([errorDeNumeros]); con error, 0.
  int get nFechas => errorDeNumeros != null ? 0 : totalNumeros ~/ numerosPorFecha;

  /// Null si las cuentas cuadran; si no, el motivo.
  String? get errorDeNumeros => errorDeCupo(totalNumeros, numerosPorFecha);

  /// Lo que cobra un número: valor × fechas.
  int get cobroPorNumero => valorNumero * nFechas;

  /// Lo que paga [m] en cada fecha: sus números × valor.
  int cuotaDe(Miembro m) => cuotaDeUnidades(numerosDe(m));

  /// Lo que cobra [m] en total: sus números × lo que cobra cada número.
  int cobroDe(Miembro m) => cobroDeUnidades(numerosDe(m));

  int numerosDe(Miembro m) {
    for (final Participacion p in participaciones) {
      if (p.miembro == m) return p.numeros;
    }
    return 0;
  }

  /// Cómo cobra [m]: lo suyo, o la forma por defecto del san.
  PagoVia recibeViaDe(Miembro m) {
    for (final Participacion p in participaciones) {
      if (p.miembro == m) return p.recibeVia ?? pagoVia;
    }
    return pagoVia;
  }

  /// Quién organiza este san: tú si lo administras; si no, la persona que dice [administradora].
  Miembro get organizadora {
    if (quienOrganiza != null) return quienOrganiza!;
    if (rol == Rol.administras) return yo;
    for (final Participacion p in participaciones) {
      if (p.miembro.corto == administradora) return p.miembro;
    }
    for (final Turno t in turnos) {
      if (t.miembro.corto == administradora) return t.miembro;
    }
    return yo;
  }

  /// Las fechas de cobro (solo «por números»).
  List<DateTime> get fechasCobro => fechasFijas != null
      ? (nFechas == 0 ? <DateTime>[] : fechasFijas!)
      : (nFechas == 0 ? <DateTime>[] : fechasDePago(calendario!, primerPago!, nFechas));

  /// Lo que gana quien organiza en todo el san y lo que ya lleva (las entregas que ya pasaron).
  /// Nulo si el san no tiene ganancia o no tiene entregas fijas (el que se rifa).
  ({int total, int llevas})? get gananciaDeQuienOrganiza {
    if (gananciaPct == 0 || seRifa) return null;
    int total = 0;
    int llevas = 0;
    if (porNumeros) {
      final List<List<Cobro>> f = cobros;
      for (int i = 0; i < f.length; i++) {
        for (final Cobro c in f[i]) {
          if (c.miembro == organizadora) continue;
          final int g = gananciaDe(cobroDeUnidades(c.numeros));
          total += g;
          if (i < proximaFecha) llevas += g;
        }
      }
    } else {
      for (final Turno t in turnos) {
        if (t.miembro == organizadora) continue;
        final int g = gananciaDe(entrega);
        total += g;
        if (t.numero < proximo) llevas += g;
      }
    }
    return (total: total, llevas: llevas);
  }

  /// «Tu ganancia: RD$9,000 en todo el san · llevas RD$4,000»; nulo si no hay.
  String? get lineaTuGanancia {
    final ({int total, int llevas})? g = gananciaDeQuienOrganiza;
    if (g == null || organizadora != yo || !puedeOrganizar(this)) return null;
    return tr('Tu comisión: {dinero} en todo el san · llevas {dinero2}', {'dinero': dinero(g.total), 'dinero2': dinero(g.llevas)});
  }

  /// Posición de la próxima fecha de cobro (la primera que no pasó), o la última.
  int get proximaFecha {
    final List<DateTime> f = fechasCobro;
    if (f.isEmpty) return 0;
    final DateTime h = hoy;
    for (int i = 0; i < f.length; i++) {
      if (!f[i].isBefore(h)) return i;
    }
    return f.length - 1;
  }

  /// Quién cobra en cada fecha (solo «por números»): sale de [repartirCobros] con la clave.
  /// Con un error de cupo ([errorDeNumeros]), una lista vacía.
  List<List<Cobro>> get cobros => errorDeNumeros != null
      ? <List<Cobro>>[]
      : (cobrosFijos ?? _cobrosDe(this));

  Turno get turnoProximo => turnos.firstWhere((Turno t) => t.numero == proximo);
  Turno get tuTurno => turnos.firstWhere((Turno t) => t.numero == tuNumero);

  String get resumen {
    final String g = gananciaPct == 0 ? tr('sin comisión') : tr('comisión {comisionPct} %', {'comisionPct': gananciaPct});
    return tr('{dinero} {tr} · {numeros} números · {g}', {'dinero': dinero(cuota), 'tr': tr(frecuencia), 'numeros': numeros, 'g': g});
  }

  /// «Próximo: tú recibes el 15 dic» o «Próximo: Carolina M. recibe el sáb 5 dic».
  String get proximoTexto {
    final Turno t = turnoProximo;
    final String f = frecuencia == 'semanal' ? tr('el {fechaConDia}', {'fechaConDia': fechaConDia(t.fecha)}) : tr('el {fecha}', {'fecha': t.fecha});
    return proximo == tuNumero
        ? tr('Próximo: tú recibes {f}', {'f': f})
        : tr('Próximo: {corto} recibe {f}', {'corto': t.miembro.corto, 'f': f});
  }

  EstadoTurno estadoDe(Turno t) {
    if (t.numero < proximo) return EstadoTurno.recibio;
    if (t.numero == proximo) return EstadoTurno.proximo;
    return EstadoTurno.futuro;
  }
}
