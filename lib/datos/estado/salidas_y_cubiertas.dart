part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Salir de un san andando, los traspasos y las cuotas que cubre quien organiza.
extension _SalidasDelEstado on EstadoApp {
  List<SalidaDeSan> get _vistasSalidas =>
      <SalidaDeSan>[for (final SalidaDeSan s in _salidas) _salidaConPago(s)];

  /// [s] con su pago leído del libro (el pago de una salida vive solo ahí): enviado es «dice que
  /// pagó», y el comprobante es el del pago. Sin renglón, el comprobante es solo el adjuntado.
  SalidaDeSan _salidaConPago(SalidaDeSan s) {
    final RegistroPago? p = _libro[RegistroPago.claveDeTramite(s.sanId, s.id)];
    if (p == null) return s;
    if (s.estado == EstadoSalida.aceptada && p.estado == EstadoMovimiento.enviado) {
      return s.copia(estado: EstadoSalida.pagoEnviado, comprobante: p.comprobante);
    }
    if (s.estado == EstadoSalida.completada) return s.copia(comprobante: p.comprobante);
    return s;
  }

  /// Escribe en el libro el pago de quien toma el número a quien sale.
  void _anotarPagoSalida(SalidaDeSan s, EstadoMovimiento e, {required bool comprobante}) {
    final RegistroPago r = RegistroPago(
      sanId: s.sanId,
      entrega: -1,
      de: s.tomador!.clave,
      para: s.quien.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante,
      tramite: s.id,
      monto: s.monto,
    );
    _libro[r.clave] = r;
    _conocer(s.tomador!);
    _conocer(s.quien);
    _guardarLibro();
  }

  bool _laOrganizaYokastaSan(String sanId) {
    final San? san = sanPorId(sanId);
    return san != null && puedeOrganizar(san);
  }

  /// Lo que hace [EstadoApp.pedirSalir].
  SalidaDeSan? _pedirSalir(San san, Miembro quien, {Miembro? inicia}) {
    if (salidaAbiertaDe(san.id, quien) != null) return null;
    if (san.numerosDe(quien) <= 0) return null;
    if (!cuentaDeSalida(san, quien).puedeSalir) return null;
    final SalidaDeSan s = SalidaDeSan(
      id: 'salida-${++_seqSalida}',
      sanId: san.id,
      sanNombre: san.nombre,
      quien: quien,
      inicia: inicia ?? quien,
    );
    _salidas.add(s);
    _guardarSalidas();
    _avisarCambio();
    return s;
  }

  void _cambiarSalida(String id, SalidaDeSan Function(SalidaDeSan) cambio) {
    final int i = _salidas.indexWhere((SalidaDeSan s) => s.id == id);
    if (i < 0) return;
    _salidas[i] = cambio(_salidas[i]);
    _guardarSalidas();
    _avisarCambio();
  }

  /// Lo que hace [EstadoApp.cancelarSalida].
  bool _cancelarSalida(String id, {Miembro? como}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || (s.estado != EstadoSalida.pedida && s.estado != EstadoSalida.aceptada)) {
      return false;
    }
    if (s.inicia != (como ?? yo)) return false;
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(estado: EstadoSalida.cancelada));
    return true;
  }

  /// Lo que hace [EstadoApp.aceptarSalida].
  bool _aceptarSalida(String id, {required Miembro tomador}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pedida || !_laOrganizaYokastaSan(s.sanId)) return false;
    final San? san = sanPorId(s.sanId);
    if (san == null || tomador == s.quien) return false;
    if (noPuedeTomarElNumero(san, tomador, s.quien) != null) return false;
    final CuentaDeSalida c = cuentaDeSalida(san, s.quien);
    if (!c.puedeSalir) return false;
    _cambiarSalida(
      id,
      (SalidaDeSan x) => x.copia(
        estado: EstadoSalida.aceptada,
        tomador: tomador,
        monto: c.pagado,
        cuotas: c.cuotas,
        unidades: c.unidades,
        desdeEntrega: c.desdeEntrega,
      ),
    );
    return true;
  }

  /// Lo que hace [EstadoApp.confirmarSalida].
  bool _confirmarSalida(String id, {bool comoQuienSale = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pagoEnviado) return false;
    if (s.quien != yo && !comoQuienSale) return false;
    final San? san = sanPorId(s.sanId);
    if (san == null) return false;
    final ({int desde, int monto, int cuotas}) c = cierreDeSalida(san, s.quien, sinTerminar.hoy);
    final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
    if (c.monto != s.monto) {
      _libro.remove(clave);
      _guardarLibro();
      _cambiarSalida(
        id,
        (SalidaDeSan x) => x.copia(
          estado: EstadoSalida.aceptada,
          monto: c.monto,
          cuotas: c.cuotas,
          comprobante: false,
        ),
      );
      return false;
    }
    _anotarPagoSalida(s, EstadoMovimiento.confirmado,
        comprobante: _libro[clave]?.comprobante ?? s.comprobante);
    _cambiarSalida(
      id,
      (SalidaDeSan x) => x.copia(
        estado: EstadoSalida.completada,
        desdeEntrega: c.desde,
        cuandoSalio: _soloDia(sinTerminar.hoy),
      ),
    );
    return true;
  }

  /// Lo que hace [EstadoApp.noLlegoSalida].
  bool _noLlegoSalida(String id, {bool comoQuienSale = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pagoEnviado) return false;
    if (s.quien != yo && !comoQuienSale) return false;
    final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
    _anotarPagoSalida(s, EstadoMovimiento.noLlego,
        comprobante: _libro[clave]?.comprobante ?? s.comprobante);
    _avisarCambio();
    return true;
  }

  /// Lo que hace [EstadoApp.traspasosDe].
  List<Traspaso> _traspasosDe(San san) => <Traspaso>[
        for (final DivisionDeNumero d in divisionesAceptadas(san.id))
          if (d.contexto.empezo)
            Traspaso(
              id: d.id,
              de: d.contexto.de,
              a: miembroDeDivision(d),
              unidades: d.mitadesPasa * san.escala ~/ 2,
              desde: d.desdeEntrega,
              monto: d.pagoMonto,
              cuando: d.cuandoConfirmo ?? _soloDia(sinTerminar.hoy),
              comprobante: d.pagoComprobante,
            ),
        for (final SalidaDeSan s in salidasCompletas(san.id))
          Traspaso(
            id: s.id,
            de: s.quien,
            a: s.tomador!,
            unidades: s.unidades,
            desde: s.desdeEntrega,
            monto: s.monto,
            cuando: s.cuandoSalio ?? _soloDia(sinTerminar.hoy),
            nota: s.notaDeSalida,
            comprobante: s.comprobante,
          ),
      ];

  /// Lo que hace [EstadoApp.cubiertasDe].
  List<Cubierta> _cubiertasDe(String sanId, {San? san}) {
    final San? s = san ?? sanPorId(sanId);
    final List<Cubierta> r = <Cubierta>[];
    for (final RegistroPago x in _libro.values) {
      if (x.sanId != sanId || !x.cubierta) continue;
      final Miembro? deudor = s == null ? _personasDelLibro[x.de] : miembroDelLibro(s, x.de);
      final Miembro? cubrio = s == null ? _personasDelLibro[x.cubrio] : miembroDelLibro(s, x.cubrio);
      if (deudor == null || cubrio == null) continue;
      r.add(Cubierta(
        id: x.clave,
        sanId: sanId,
        entrega: x.entrega,
        deudor: deudor,
        cubrio: cubrio,
        cuando: x.cuando,
        pagada: x.devuelta,
        enviada: x.devueltaEnviada,
      ));
    }
    return r;
  }

  /// Lo que hace [EstadoApp.cubrirCuota].
  Cubierta? _cubrirCuota(San san, int entrega, Miembro deudor) {
    if (!puedeOrganizar(san) || deudor == san.organizadora) return null;
    // Solo se cubre una cuota que de verdad está sin pagar: vencida y sin pago, o la de la
    // entrega en curso sin nada enviado ni confirmado.
    final bool vencidaSinPagar =
        deudasDe(san, deudor).any((DeudaDeCuota d) => d.entrega == entrega && d.cubierta == null);
    bool enCursoSinPagar = false;
    if (!vencidaSinPagar && entrega == _fechaActual(san)) {
      final List<EntregaDelSan> es = entregasDe(san);
      if (entrega >= 0 && entrega < es.length) {
        final List<(Miembro, Miembro, int)> suyas = <(Miembro, Miembro, int)>[
          for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[entrega], traspasosDe(san)))
            if (t.$1 == deudor) t,
        ];
        enCursoSinPagar = suyas.isNotEmpty &&
            suyas.every(((Miembro, Miembro, int) t) {
              final EstadoMovimiento? e = pagoEn(san, entrega, deudor, t.$2)?.estado;
              return e != EstadoMovimiento.confirmado && e != EstadoMovimiento.enviado;
            });
      }
    }
    if (!vencidaSinPagar && !enCursoSinPagar) return null;
    final String clave = RegistroPago.claveDe(san.id, entrega, deudor.clave, RegistroPago.todos);
    if (_libro[clave]?.cubierta ?? false) return null;
    // Lo que hubiera de esa cuota (un «No me llegó») queda dentro de la cubierta.
    _libro.removeWhere((String k, RegistroPago x) =>
        x.sanId == san.id && x.entrega == entrega && x.de == deudor.clave && x.tramite.isEmpty);
    _libro[clave] = RegistroPago(
      sanId: san.id,
      entrega: entrega,
      de: deudor.clave,
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: _soloDia(sinTerminar.hoy),
      cubrio: san.organizadora.clave,
    );
    _conocer(deudor);
    _conocer(san.organizadora);
    _guardarLibro();
    _avisarCambio();
    for (final Cubierta c in cubiertasDe(san.id, san: san)) {
      if (c.id == clave) return c;
    }
    return null;
  }

  /// Lo que hace [EstadoApp.cubiertaPagada].
  bool _cubiertaPagada(String id, {bool comoQuienCubrio = false}) {
    final RegistroPago? x = _libro[id];
    if (x == null || !x.cubierta || x.devuelta) return false;
    if (x.cubrio != yo.clave && !comoQuienCubrio) return false;
    _libro[id] = x.copia(devuelta: true, devueltaCuando: _soloDia(sinTerminar.hoy));
    _guardarLibro();
    _avisarCambio();
    return true;
  }

  /// Lo que hace [EstadoApp.marcarDevolucionEnviada].
  bool _marcarDevolucionEnviada(String id, {bool comoQuienPaga = false}) {
    final RegistroPago? x = _libro[id];
    if (x == null || !x.cubierta || x.devuelta || x.devueltaEnviada) return false;
    if (x.de != yo.clave && !comoQuienPaga) return false;
    _libro[id] = x.copia(devueltaEnviada: true);
    _guardarLibro();
    _avisarCambio();
    return true;
  }

  void _guardarSalidas() {
    _almacen.guardar(
      EstadoApp.claveSalidas,
      jsonEncode(<String, Object?>{
        'v': 1,
        'salidas': <Object?>[for (final SalidaDeSan s in _salidas) salidaAJson(s)],
      }),
    );
  }

  void _leerSalidas() {
    _salidas.clear();
    final String? texto = _almacen.leer(EstadoApp.claveSalidas);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1) return;
      for (final Object? o in (crudo['salidas'] as List<Object?>? ?? <Object?>[])) {
        _salidas.add(salidaDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>)));
      }
      _seqSalida = _salidas.length;
    } catch (_) {
      _salidas.clear();
    }
  }
}
