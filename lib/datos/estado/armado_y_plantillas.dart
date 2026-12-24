part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Personas sin la app, sorteos guardados, plantillas, renovación y recordatorios.
extension _ArmadoDelEstado on EstadoApp {
  Map<String, bool> get _sinAppLeido {
    final Map<String, bool>? ya = _sinApp;
    if (ya != null) return ya;
    final Map<String, bool> m = <String, bool>{};
    try {
      final Object? j = jsonDecode(_almacen.leer(EstadoApp.claveSinApp) ?? 'null');
      if (j is Map) {
        for (final MapEntry<Object?, Object?> e in j.entries) {
          if (e.key is String && e.value is bool) m[e.key! as String] = e.value! as bool;
        }
      }
    } on FormatException {
      // Un guardado que no se entiende se ignora.
    }
    return _sinApp = m;
  }

  /// Lo que hace [EstadoApp.esSinApp].
  bool _esSinApp(String sanId, Miembro m) {
    final bool? aMano = _sinAppLeido['$sanId|${m.clave}'];
    if (aMano != null) return aMano;
    final Armado? a = _armados[sanId];
    if (a != null) {
      for (final PersonaArmada p in a.personas) {
        if (p.miembro.clave == m.clave) return p.sinApp;
      }
    }
    return EstadoApp._sinAppDeMuestra.contains('$sanId|${m.clave}');
  }

  /// Lo que hace [EstadoApp.anotarPagoPor].
  void _anotarPagoPor(San san, Miembro m) {
    final int k = _fechaActual(san);
    final RegistroPago r = RegistroPago(
      sanId: san.id,
      entrega: k,
      de: m.clave,
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: _soloDia(sinTerminar.hoy),
      anotadoPor: yo.clave,
    );
    _libro[r.clave] = r;
    _conocer(m);
    _guardarLibro();
    _avisarCambio();
  }

  /// Lo que hace [EstadoApp.anotadoPorEnCurso].
  String? _anotadoPorEnCurso(San san, Miembro m) {
    final int k = _fechaActual(san);
    for (final RegistroPago r in _libro.values) {
      if (r.sanId == san.id && r.entrega == k && r.de == m.clave && r.anotadoPor.isNotEmpty) {
        if (r.anotadoPor == yo.clave) return yo.corto;
        return miembroDelLibro(san, r.anotadoPor)?.corto ?? '';
      }
    }
    return null;
  }

  /// Lo que se sorteó (clave y lista que entró) sobrevive a recargar la página.
  void _guardarSorteos() {
    _almacen.guardar(
      EstadoApp.claveSorteos,
      jsonEncode(<String, Object?>{
        'v': 1,
        'sorteos': <String, Object?>{
          for (final MapEntry<String, SorteoGuardado> e in _sorteos.entries)
            e.key: <String, Object?>{'clave': e.value.clave, 'antes': armadoAJson(e.value.antes)},
        },
      }),
    );
  }

  void _leerSorteos() {
    final String? texto = _almacen.leer(EstadoApp.claveSorteos);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['sorteos'] is! Map) return;
      final Map<String, SorteoGuardado> leidos = <String, SorteoGuardado>{};
      (crudo['sorteos'] as Map<Object?, Object?>).forEach((Object? k, Object? v) {
        if (k is String && v is Map) {
          final Map<String, Object?> m = Map<String, Object?>.from(v);
          leidos[k] = SorteoGuardado(m['clave']! as String,
              armadoDeJson(Map<String, Object?>.from(m['antes']! as Map<Object?, Object?>)));
        }
      });
      _sorteos
        ..clear()
        ..addAll(leidos);
    } catch (_) {
      // Guardado dañado: se ignora.
    }
  }

  /// Lo que hace [EstadoApp.sanDesdePlantilla].
  San _sanDesdePlantilla(
    PlantillaSan p, {
    DateTime? primeraFecha,
    String? nombre,
    List<Participacion>? gente,
  }) {
    _seqPlantilla++;
    final DateTime primera = primeraFecha ?? fechaSiguiente(p.calendario, p.ultimaFecha);
    return San(
      id: 'plantilla-$_seqPlantilla',
      nombre: nombre ?? p.nombre,
      rol: Rol.administras,
      cuota: p.valor,
      frecuencia: p.calendario.frecuencia.name,
      numeros: p.cupo,
      ganancia: 0,
      entrega: p.valor * p.cupo ~/ p.escala,
      fechaCuota: fechaSinDia(primera),
      proximo: 0,
      tuNumero: 0,
      administradora: yo.corto,
      gracia: 2,
      orden: p.orden,
      ordenFecha: '',
      ordenPor: yo.corto,
      clave: generarClave(),
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      modalidad: ModalidadSan.porNumeros,
      pagoVia: p.pagoVia,
      asignaNumeros: AsignaNumeros.organizadora,
      valorNumero: p.valor,
      topeNumeros: p.tope,
      numerosPorFecha: p.porFecha,
      escala: p.escala,
      moneda: p.moneda,
      participaciones: gente ??
          <Participacion>[
            for (final IntegrantePlantilla i in p.integrantes)
              Participacion(i.miembro, i.numeros, recibeVia: i.recibeVia),
          ],
      calendario: p.calendario,
      primerPago: primera,
    );
  }

  /// Lo que hace [EstadoApp.invitacionDesdePlantilla].
  SanNuevo _invitacionDesdePlantilla(PlantillaSan p, {DateTime? primeraFecha}) => SanNuevo(
        nombre: p.nombre,
        cuota: p.valor,
        participantes: p.fechas,
        calendario: p.calendario,
        primerPago: primeraFecha ?? fechaSiguiente(p.calendario, p.ultimaFecha),
        organiza: yo,
        orden: p.orden,
        codigo: generarClave(),
        modalidad: p.modalidad,
        pagoVia: p.pagoVia,
        topeNumeros: p.tope,
        numerosPorFecha: p.porFecha,
        asignaNumeros: p.asigna,
        medios: p.escala == 2,
        gananciaPct: p.gananciaPct,
        moneda: p.moneda,
      );

  /// Lo que hace [EstadoApp.simularRespuestas].
  void _simularRespuestas(San san) {
    final Map<Miembro, RespuestaRenovacion> r = <Miembro, RespuestaRenovacion>{};
    for (final Participacion p in san.participaciones) {
      final Miembro m = p.miembro;
      if (m == Gente.junior) {
        r[m] = const RespuestaRenovacion.otraCantidad(4);
      } else if (m == Gente.nena) {
        r[m] = const RespuestaRenovacion.otraCantidad(8);
      } else if (m == Gente.dario || m == Gente.wanda || m == Gente.kelvin) {
        r[m] = RespuestaRenovacion.no;
      } else if (m == Gente.altagracia || m == Gente.luis) {
        r[m] = RespuestaRenovacion.sinResponder;
      } else {
        r[m] = RespuestaRenovacion.si;
      }
    }
    _respuestas[san.id] = r;
    _avisarCambio();
  }

  bool _recordatoriosActivos(String id) =>
      _canalesRec[id]!.contains(true) && _avisosRec[id]!.contains(true);
}
