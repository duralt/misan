part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Dividir un número con otra persona.
extension _DivisionesDelEstado on EstadoApp {
  List<DivisionDeNumero> get _vistasDivisiones =>
      <DivisionDeNumero>[for (final DivisionDeNumero d in _divisiones) _divisionConPago(d)];

  /// [d] con su pago leído del libro (el pago de una división vive solo ahí). Sin renglón en el
  /// libro, el pago está por hacer (o no hace falta) y el comprobante es solo el que se adjuntó.
  DivisionDeNumero _divisionConPago(DivisionDeNumero d) {
    final RegistroPago? p = _libro[RegistroPago.claveDeTramite(d.contexto.clave, d.id)];
    if (p == null) return d;
    if (p.estado == EstadoMovimiento.confirmado) {
      return d.copia(
          pagoEstado: EstadoPagoDivision.confirmado,
          pagoComprobante: p.comprobante,
          cuandoConfirmo: p.cuando);
    }
    if (p.estado == EstadoMovimiento.enviado) {
      return d.copia(pagoEstado: EstadoPagoDivision.enviado, pagoComprobante: p.comprobante);
    }
    return d;
  }

  /// Escribe en el libro el pago de la persona nueva a quien divide.
  void _anotarPagoDivision(DivisionDeNumero d, EstadoMovimiento e, {required bool comprobante}) {
    final Miembro nueva = miembroDeDivision(d);
    final RegistroPago r = RegistroPago(
      sanId: d.contexto.clave,
      entrega: -1,
      de: nueva.clave,
      para: d.contexto.de.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante,
      tramite: d.id,
      monto: d.pagoMonto,
    );
    _libro[r.clave] = r;
    _conocer(nueva);
    _conocer(d.contexto.de);
    _guardarLibro();
  }

  void _guardarDivisiones() {
    _almacen.guardar(
      EstadoApp.claveDivisiones,
      jsonEncode(<String, Object?>{
        'v': 1,
        'divisiones': <Object?>[for (final DivisionDeNumero d in _divisiones) divisionAJson(d)],
      }),
    );
  }

  void _leerDivisiones() {
    _divisiones.clear();
    _miembrosDeDivision.clear();
    final String? texto = _almacen.leer(EstadoApp.claveDivisiones);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['divisiones'] is! List) return;
      for (final Object? o in crudo['divisiones']! as List<Object?>) {
        _divisiones.add(divisionDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>)));
      }
      _seqDivision = _divisiones.length;
    } catch (_) {
      // Guardado dañado: se empieza sin divisiones.
      _divisiones.clear();
    }
  }

  /// Lo que hace [EstadoApp.mitadesCedidas].
  int _mitadesCedidas(String clave) {
    int n = 0;
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.contexto.clave == clave &&
          d.contexto.de == yo &&
          d.fase == EstadoDivision.aceptada) {
        n += d.mitadesPasa;
      }
    }
    return n;
  }

  /// Yokasta puede aceptar [d]: el san es de los que organiza y no es ella quien divide.
  bool _laOrganizaYokasta(DivisionDeNumero d) {
    if (d.contexto.de == yo) return false;
    final San? san = sanDeDivision(d.contexto.sanId);
    return san != null && puedeOrganizar(san);
  }

  /// Lo que hace [EstadoApp.sembrarDivisionPorOrganizar].
  DivisionDeNumero? _sembrarDivisionPorOrganizar() {
    for (final DivisionDeNumero d in divisionesPorOrganizar) {
      return d;
    }
    for (final San san in <San>[...sanesQueAdministras, sanDeDivision('cooperativa')!]) {
      if (san.proximo > 0) continue;
      for (final Participacion p in san.participaciones) {
        final ContextoDivision? c = contextoDeSan(san, de: p.miembro);
        if (p.miembro == yo || c == null || !c.puedeDividir) continue;
        if (_vistasDivisiones.any((DivisionDeNumero d) =>
            d.abierta && d.contexto.clave == c.clave && d.contexto.de == p.miembro)) {
          continue;
        }
        final DivisionDeNumero d = crearDivision(c,
            nombre: 'Nena Rosario', celular: '+18095550166', mitadesPasa: c.mitades > 2 ? 2 : 1); // idiomas: no
        _cambiarDivision(d.id, (DivisionDeNumero x) => x.copia(otraAcepto: true));
        return divisionPorId(d.id);
      }
    }
    return null;
  }

  /// Lo que hace [EstadoApp.sembrarSalidaPorOrganizar].
  SalidaDeSan? _sembrarSalidaPorOrganizar() {
    for (final SalidaDeSan s in salidasPorOrganizar) {
      return s;
    }
    final List<(San, Miembro)> opciones = <(San, Miembro)>[];
    for (final San san in sanesQueAdministras) {
      final ContextoDivision? c = contextoDeSan(san);
      if (c == null || !c.empezo) continue;
      for (final Participacion p in san.participaciones) {
        if (p.miembro == yo) continue;
        if (salidaAbiertaDe(san.id, p.miembro) != null) continue;
        if (!cuentaDeSalida(san, p.miembro).puedeSalir) continue;
        opciones.add((san, p.miembro));
      }
    }
    if (opciones.isEmpty) return null;
    final (San, Miembro) elegida = opciones.firstWhere(
      ((San, Miembro) o) => o.$2 == Gente.rafael,
      orElse: () => opciones.first,
    );
    return pedirSalir(elegida.$1, elegida.$2);
  }

  /// Lo que hace [EstadoApp.sembrarInvitacionParaTi].
  DivisionDeNumero _sembrarInvitacionParaTi() {
    final DivisionDeNumero? ya = invitacionParaTi;
    if (ya != null) return ya;
    final DivisionDeNumero d = crearDivision(
      const ContextoDivision(
        clave: 'invitacion-rafael',
        sanNombre: 'San de la cuadra', // idiomas: no
        mitades: 2,
        cuotaNumero: 1000,
        cobroNumero: 10000,
        empezo: false,
        organiza: Gente.ana,
        enlace: 'misan.do/u/CUADRA2026',
        de: Gente.rafael,
      ),
      nombre: yo.nombre,
      celular: yo.telefono,
      mitadesPasa: 1,
    );
    _cambiarDivision(d.id, (DivisionDeNumero x) => DivisionDeNumero(
          id: x.id,
          contexto: x.contexto,
          nombre: x.nombre,
          celular: x.celular,
          mitadesPasa: x.mitadesPasa,
          paraTi: true,
        ));
    return divisionPorId(d.id)!;
  }

  /// Lo que hace [EstadoApp.crearDivision].
  DivisionDeNumero _crearDivision(
    ContextoDivision contexto, {
    required String nombre,
    required String celular,
    required int mitadesPasa,
  }) {
    // Validación de verdad: nadie queda con 0, con menos de ½ ni con 1½.
    if (!contexto.parteValida(mitadesPasa)) {
      throw ArgumentError('Esa división dejaría a alguien con una cantidad que no se puede.');
    }
    _seqDivision++;
    final DivisionDeNumero d = DivisionDeNumero(
      id: 'division-$_seqDivision',
      contexto: contexto,
      nombre: nombre,
      celular: leerCelular(celular) ?? celular,
      mitadesPasa: mitadesPasa,
    );
    _divisiones.add(d);
    _guardarDivisiones();
    _avisarCambio();
    return d;
  }

  /// Cambia lo guardado de una división (su pago se escribe en el libro, no aquí). [cambio]
  /// recibe la división como está, con su pago.
  void _cambiarDivision(String id, DivisionDeNumero Function(DivisionDeNumero) cambio) {
    final int i = _divisiones.indexWhere((DivisionDeNumero d) => d.id == id);
    if (i < 0) return;
    final DivisionDeNumero antes = _divisiones[i];
    final DivisionDeNumero vista = _divisionConPago(antes);
    final DivisionDeNumero nueva = cambio(vista);
    // Lo que viene del libro no se copia a la división: se queda lo que ella tenía.
    _divisiones[i] = identical(vista, antes)
        ? nueva
        : nueva.copia(
            pagoEstado: nueva.pagoEstado == vista.pagoEstado ? antes.pagoEstado : nueva.pagoEstado,
            pagoComprobante:
                nueva.pagoComprobante == vista.pagoComprobante ? antes.pagoComprobante : nueva.pagoComprobante,
          );
    _guardarDivisiones();
    _avisarCambio();
  }

  bool _responde(DivisionDeNumero d, {required bool acepta}) {
    final String id = d.id;
    if (!acepta) {
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgRechazo: true));
      return false;
    }
    if (d.contexto.empezo) return _aceptarAndando(d);
    // Si quien divide ya no lleva esos números, no se calla: queda «No se pudo aplicar…».
    // (Una invitación todavía en formación no es un san de la persona: ahí no se comprueba.)
    final San? san = sanPorId(d.contexto.clave);
    final int unidades = san == null ? 1 : d.mitadesPasa * san.escala ~/ 2;
    if (san != null && (unidades <= 0 || san.numerosDe(d.contexto.de) < unidades)) {
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgAcepto: true, sinAplicar: true));
      return false;
    }
    _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgAcepto: true));
    return true;
  }

  /// Con el san ya andando: quien divide no puede haber cobrado, y la persona nueva le paga su
  /// parte de lo ya pagado. Hasta que le llegue ese pago, la división no se aplica.
  bool _aceptarAndando(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    if (san == null) return false;
    final int unidades = d.mitadesPasa * san.escala ~/ 2;
    if (unidades <= 0 || san.numerosDe(d.contexto.de) < unidades) {
      _cambiarDivision(d.id, (DivisionDeNumero x) => x.copia(orgAcepto: true, sinAplicar: true));
      return false;
    }
    final CuentaDeSalida c = cuentaDeSalida(san, d.contexto.de);
    if (c.yaCobro) return false;
    _cambiarDivision(
      d.id,
      (DivisionDeNumero x) => x.copia(
        orgAcepto: true,
        pagoMonto: c.pagado * d.mitadesPasa ~/ d.contexto.mitades,
        pagoCuotas: c.cuotas,
        desdeEntrega: cierreDeSalida(san, d.contexto.de, sinTerminar.hoy).desde,
        pagoEstado: EstadoPagoDivision.esperando,
      ),
    );
    // Si quien divide no ha pagado nada, no hay nada que devolver: queda confirmado en el libro.
    if (c.pagado == 0) {
      _anotarPagoDivision(divisionPorId(d.id)!, EstadoMovimiento.confirmado, comprobante: false);
      _avisarCambio();
    }
    return true;
  }

  /// Lo que hace [EstadoApp.confirmarPagoDivision].
  bool _confirmarPagoDivision(String id, {required bool llego, bool comoQuienDivide = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.enviado) return false;
    if (d.contexto.de != yo && !comoQuienDivide) return false;
    final San? san = sanPorId(d.contexto.clave);
    final String clave = RegistroPago.claveDeTramite(d.contexto.clave, d.id);
    if (llego && san != null) {
      final ({int desde, int monto, int cuotas}) c = cierreDeSalida(san, d.contexto.de, sinTerminar.hoy);
      final int monto = c.monto * d.mitadesPasa ~/ d.contexto.mitades;
      if (monto != d.pagoMonto) {
        _libro.remove(clave);
        _guardarLibro();
        _cambiarDivision(
          id,
          (DivisionDeNumero x) => x.copia(
            pagoMonto: monto,
            pagoCuotas: c.cuotas,
            pagoComprobante: false,
            pagoEstado: EstadoPagoDivision.esperando,
          ),
        );
        return false;
      }
      _anotarPagoDivision(d, EstadoMovimiento.confirmado,
          comprobante: _libro[clave]?.comprobante ?? d.pagoComprobante);
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(desdeEntrega: c.desde));
      return true;
    }
    _anotarPagoDivision(d, llego ? EstadoMovimiento.confirmado : EstadoMovimiento.noLlego,
        comprobante: _libro[clave]?.comprobante ?? d.pagoComprobante);
    // Si no llegó, hay que mandar otro comprobante.
    _cambiarDivision(
        id,
        (DivisionDeNumero x) => llego
            ? x
            : x.copia(pagoEstado: EstadoPagoDivision.esperando, pagoComprobante: false));
    return llego;
  }
}
