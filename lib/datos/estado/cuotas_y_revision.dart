part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Las cuotas de cada san y «Confirmar pagos», vistas del libro.
extension _CuotasDelEstado on EstadoApp {
  /// Lo que hace [EstadoApp.cuotasDe].
  List<CuotaMiembro> _cuotasDe(San san) {
    if (san.porNumeros || san.seRifa) return <CuotaMiembro>[];
    final List<EntregaDelSan> entregas = entregasDe(san);
    final int k = _fechaActual(san);
    if (k < 0 || k >= entregas.length) return <CuotaMiembro>[];
    final EntregaDelSan e = entregas[k];
    final Miembro recibe = _recibeEnCurso(san);
    final List<Miembro> gente = <Miembro>[];
    void sumar(Miembro m) {
      if (!gente.any((Miembro x) => x.clave == m.clave)) gente.add(m);
    }

    for (final CuotaMiembro c in san.cuotas) {
      sumar(c.miembro);
    }
    for (final Participacion p in san.participaciones) {
      if (p.numeros > 0) sumar(p.miembro);
    }
    // Quien ya salió no está: sus cuotas viejas siguen en el cuadre, no en Cuotas.
    final Set<String> estan = <String>{
      for (final Participacion p in san.participaciones)
        if (p.numeros > 0) p.miembro.clave,
    };
    gente.removeWhere((Miembro m) => !estan.contains(m.clave));
    return <CuotaMiembro>[
      for (final Miembro m in gente) _cuotaDe(san, k, e, m, recibe),
    ];
  }

  CuotaMiembro _cuotaDe(San san, int k, EntregaDelSan e, Miembro m, Miembro recibe) {
    if (m.clave == recibe.clave) {
      return CuotaMiembro(
          m,
          EstadoCuota.propia,
          m == yo
              ? tr('Tu propia cuota · cuenta como pagada')
              : tr('Cobra en esta fecha · su cuota se descuenta de lo que cobra'));
    }
    // Cubierta en esta entrega: a quien cobra ya le llegó; la persona le debe a quien la cubrió.
    final RegistroPago? cubierta = _cubiertaEn(san, k, m);
    if (cubierta != null) {
      final Miembro? quien = miembroDelLibro(san, cubierta.cubrio);
      return CuotaMiembro(m, EstadoCuota.confirmado, tr('La cubrió {v1}', {'v1': quien?.corto ?? tr('quien organiza')}));
    }
    final RegistroPago? p = pagoEn(san, k, m, recibe, fecha: e.fecha);
    if (p != null && !p.cubierta) {
      switch (p.estado) {
        case EstadoMovimiento.confirmado:
          return CuotaMiembro(
              m, EstadoCuota.confirmado, p.nota.isNotEmpty ? p.nota : tr('Confirmado {horaConfirmacion}', {'horaConfirmacion': _horaConfirmacion}));
        case EstadoMovimiento.enviado:
          return CuotaMiembro(
            m,
            EstadoCuota.porConfirmar,
            p.nota.isNotEmpty ? p.nota : tr('Envió el {fechaSinDia}', {'fechaSinDia': fechaSinDia(p.cuando)}),
            capturaRepetida: p.repetido,
          );
        case EstadoMovimiento.noLlego:
          return CuotaMiembro(m, EstadoCuota.noLlego, tr('Marcado {horaConfirmacion}', {'horaConfirmacion': _horaConfirmacion}));
        case EstadoMovimiento.pideOtro:
          return CuotaMiembro(m, EstadoCuota.pendiente, tr('Le pediste otro comprobante'));
      }
    }
    final List<DeudaDeCuota> deudas = deudasDe(san, m);
    if (p != null && p.cubierta && p.devuelta && deudas.isEmpty) {
      return CuotaMiembro(m, EstadoCuota.confirmado, tr('Le pagó a quien cubrió su cuota'));
    }
    final String esta = tr('la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(e.fecha)});
    if (deudas.isEmpty) return CuotaMiembro(m, EstadoCuota.pendiente, tr('Vence el {fechaSinDia}', {'fechaSinDia': fechaSinDia(e.fecha)}));
    final List<String> partes = <String>[
      for (final DeudaDeCuota d in deudas)
        if (d.cubiertaPor == null)
          tr('la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(d.fecha)})
        else
          tr('la del {fechaSinDia} (la cubrió {corto})', {'fechaSinDia': fechaSinDia(d.fecha), 'corto': d.cubiertaPor!.corto}),
      if (!deudas.any((DeudaDeCuota d) => d.entrega == k)) esta,
    ];
    final String lista = partes.length == 1
        ? partes.first
        : tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
    return CuotaMiembro(m, EstadoCuota.atrasado, tr('Debe {lista}', {'lista': lista}));
  }

  /// El San de la oficina como está hoy (con las salidas ya hechas).
  San get _oficina => sanPorId(oficina.id) ?? oficina;

  int _contarEn(San san, bool Function(EstadoCuota e) f) =>
      cuotasDe(san).where((CuotaMiembro c) => f(c.estado)).length;

  /// Lo que hace [EstadoApp.pagosParaRevisar].
  List<PagoRevisable> _pagosParaRevisar(San san) {
    // Solo los pagos que le llegan a la persona de la sesión; nunca la lista de todos.
    if (!puedeConfirmar(san)) return <PagoRevisable>[];
    final int k = _fechaActual(san);
    final Miembro recibe = _recibeEnCurso(san);
    if (san.seRifa) {
      return <PagoRevisable>[
        for (final Participacion p in san.participaciones)
          if (p.miembro == san.organizadora)
            PagoRevisable(de: p.miembro, monto: san.cuotaDe(p.miembro), estado: EstadoRevision.propia)
          else
            _revisable(p.miembro, san.cuotaDe(p.miembro), pagoEn(san, k, p.miembro, recibe)),
      ];
    }
    if (san.porNumeros) {
      return <PagoRevisable>[
        for (final Transferencia t in transferenciasQueRecibe(san))
          _revisable(t.de, t.monto, pagoEn(san, k, t.de, recibe)),
      ];
    }
    // San de turnos: los pagos que le mandaron a quien cobra (lo confirmado de la historia no se
    // revisa otra vez).
    final List<EntregaDelSan> entregas = entregasDe(san);
    if (k < 0 || k >= entregas.length) return <PagoRevisable>[];
    final List<PagoRevisable> r = <PagoRevisable>[];
    for (final CuotaMiembro c in cuotasDe(san)) {
      if (c.estado == EstadoCuota.propia) continue;
      final RegistroPago? p = pagoEn(san, k, c.miembro, recibe, fecha: entregas[k].fecha);
      if (p == null || p.cubierta || (p.semilla && p.estado == EstadoMovimiento.confirmado)) continue;
      final PagoRevisable x = _revisable(c.miembro, san.cuotaDe(c.miembro), p);
      r.add(PagoRevisable(
        de: x.de,
        monto: x.monto,
        estado: x.estado,
        tieneComprobante: x.tieneComprobante,
        cuando: x.cuando,
        referencia: x.referencia,
        repetido: p.repetido,
        usadaEn: p.repetido ? EstadoApp._fechaAnterior(san) : '',
        pidioOtro: x.pidioOtro,
      ));
    }
    return r;
  }

  PagoRevisable _revisable(Miembro m, int monto, RegistroPago? p) => PagoRevisable(
        de: m,
        monto: monto,
        estado: switch (p?.estado) {
          EstadoMovimiento.confirmado => EstadoRevision.confirmado,
          EstadoMovimiento.noLlego => EstadoRevision.noLlego,
          _ => EstadoRevision.porRevisar,
        },
        tieneComprobante: p?.comprobante ?? false,
        cuando: p?.hora ?? '',
        referencia: p?.referencia ?? '',
        pidioOtro: p?.estado == EstadoMovimiento.pideOtro,
      );

  /// Lo que hace [EstadoApp.confirmarRevision].
  bool _confirmarRevision(San san,
      {required Iterable<Miembro> llegaron, required Iterable<Miembro> noLlegaron, int? entrega}) {
    bool todo = true;
    for (final Miembro m in llegaron) {
      todo = _confirmarSiToca(san, m, EstadoMovimiento.confirmado, entrega: entrega) && todo;
    }
    for (final Miembro m in noLlegaron) {
      todo = _confirmarSiToca(san, m, EstadoMovimiento.noLlego, entrega: entrega) && todo;
    }
    _guardarLibro();
    _avisarCambio();
    return todo;
  }

  /// Lo que hace [EstadoApp.pagarCuotaAtrasada].
  bool _pagarCuotaAtrasada(San san, int k,
      {Miembro? de, bool comoQuienPaga = false, bool comprobante = true}) {
    de ??= yo;
    if (de != yo && !comoQuienPaga) return false;
    if (_cubiertaEn(san, k, de) != null) return false;
    final List<DeudaDeCuota> deudas = <DeudaDeCuota>[
      for (final DeudaDeCuota d in deudasDe(san, de))
        if (d.entrega == k && d.cubierta == null) d,
    ];
    if (deudas.isEmpty) return false;
    for (final DeudaDeCuota d in deudas) {
      _anotar(san, k, de, d.para, EstadoMovimiento.enviado, comprobante: comprobante);
    }
    _guardarLibro();
    _avisarCambio();
    return true;
  }

  /// Lo que hace [EstadoApp.pagosAtrasadosParaRevisar].
  List<PagoRevisable> _pagosAtrasadosParaRevisar(San san) {
    final List<EntregaDelSan> es = entregasDe(san);
    final int actual = _fechaActual(san);
    final List<PagoRevisable> r = <PagoRevisable>[];
    for (final EntregaDelSan e in es) {
      if (e.indice >= actual) break;
      for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasosDe(san))) {
        if (!_leTocaConfirmar(san, e.indice, t.$1)) continue;
        final RegistroPago? p = pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
        if (p == null || p.semilla || p.cubierta) continue;
        if (p.estado == EstadoMovimiento.confirmado) continue;
        final PagoRevisable x = _revisable(t.$1, t.$3, p);
        r.add(PagoRevisable(
          de: x.de,
          monto: x.monto,
          estado: x.estado,
          tieneComprobante: x.tieneComprobante,
          cuando: x.cuando,
          referencia: x.referencia,
          pidioOtro: x.pidioOtro,
          entrega: e.indice,
          etiqueta: tr('Cuota del {fechaSinDia} · atrasada', {'fechaSinDia': fechaSinDia(e.fecha)}),
        ));
      }
    }
    return r;
  }

  /// Lo que hace [EstadoApp.cuotasAtrasadasDeYokasta].
  List<CuotaAtrasadaYo> _cuotasAtrasadasDeYokasta({Iterable<San>? sanes}) {
    final List<CuotaAtrasadaYo> r = <CuotaAtrasadaYo>[];
    for (final San san in sanes ?? sanesTodos) {
      final int actual = _fechaActual(san);
      for (final DeudaDeCuota d in deudasDe(san, yo)) {
        if (d.cubierta != null || d.entrega >= actual) continue;
        r.add(CuotaAtrasadaYo(
            san: san, entrega: d.entrega, fecha: d.fecha, para: d.para, monto: d.monto, enviada: false));
      }
      for (final EntregaDelSan e in entregasDe(san)) {
        if (e.indice >= actual) break;
        for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasosDe(san))) {
          if (t.$1 != yo) continue;
          final RegistroPago? p = pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
          if (p == null || p.semilla || p.cubierta || p.estado != EstadoMovimiento.enviado) continue;
          r.add(CuotaAtrasadaYo(
              san: san, entrega: e.indice, fecha: e.fecha, para: t.$2, monto: t.$3, enviada: true));
        }
      }
    }
    return r;
  }

  /// Lo que hace [EstadoApp.revisionDe].
  EstadoRevision? _revisionDe(San san, Miembro m) {
    final RegistroPago? p = _pagoEnCurso(san, m);
    if (p == null || p.semilla || p.cubierta) return null;
    return switch (p.estado) {
      EstadoMovimiento.confirmado => EstadoRevision.confirmado,
      EstadoMovimiento.noLlego => EstadoRevision.noLlego,
      _ => null,
    };
  }

  /// Lo que paga [m] en la próxima fecha de [san], para los avisos.
  int _montoDe(San san, Miembro m) {
    if (san.porNumeros) {
      return planDePagos(san: san, cobranEsaFecha: san.cobros[san.proximaFecha])
          .where((Transferencia t) => t.de == m && t.para == yo)
          .fold(0, (int a, Transferencia t) => a + t.monto);
    }
    return san.cuotaDe(m);
  }

  /// Lo que hace [EstadoApp.avanceDe].
  AvanceDeCobro? _avanceDe(San san) {
    if (!puedeConfirmar(san)) return null;
    if (san.seRifa || san.porNumeros) {
      final List<PagoRevisable> pagos =
          pagosParaRevisar(san).where((PagoRevisable p) => !p.propia).toList();
      if (pagos.isEmpty) return null;
      // Con ganancia, lo que te llega es lo que pagan los demás menos lo que le pasas a quien organiza.
      final int ganancia = san.porNumeros
          ? (desgloseDeCobro(san, yo, san.proximaFecha)?.ganancia ?? 0)
          : 0;
      int sinGanancia(int v) => v > ganancia ? v - ganancia : 0;
      return AvanceDeCobro(
        moneda: san.moneda,
        total: sinGanancia(pagos.fold(0, (int a, PagoRevisable p) => a + p.monto)),
        confirmado: sinGanancia(pagos
            .where((PagoRevisable p) => p.estado == EstadoRevision.confirmado)
            .fold(0, (int a, PagoRevisable p) => a + p.monto)),
      );
    }
    final DesgloseCobro? d = desgloseTuyo(san);
    if (d == null) return null;
    return AvanceDeCobro(
        total: d.neto, confirmado: cuentaDeFecha(san, cuotasDe(san)).confirmadoNeto, moneda: san.moneda);
  }

  /// Los avisos que recibiría cada persona cuando confirmas o marcas sus pagos (demostración).
  List<Aviso> get _avisosDeRevision {
    final DateTime h = sinTerminar.hoy;
    final List<Aviso> r = <Aviso>[];
    final Map<String, San> sanes = <String, San>{
      for (final San s in <San>[oficina, barrio, ...sanesTodos]) s.id: sanPorId(s.id) ?? s,
    };
    for (final San san in sanes.values) {
      final int k = _fechaActual(san);
      final Set<String> vistos = <String>{};
      for (final RegistroPago x in _libro.values) {
        if (x.sanId != san.id || x.entrega != k || x.tramite.isNotEmpty || x.cubierta) continue;
        if (!vistos.add(x.de)) continue;
        final Miembro? m = miembroDelLibro(san, x.de);
        if (m == null) continue;
        final String quien = m.corto;
        final String pago = tr('su pago de {dinero} en «{nombre}»', {'dinero': san.dinero(_montoDe(san, m)), 'nombre': san.nombre});
        final String texto;
        final TipoAviso tipo;
        if (x.estado == EstadoMovimiento.confirmado) {
          texto = tr('Le avisamos a {quien}: {pago} fue confirmado.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.confirmado;
        } else if (x.estado == EstadoMovimiento.noLlego) {
          texto = tr('Le avisamos a {quien}: {pago} no llegó. Puede volver a mandar el comprobante.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.captura;
        } else if (x.estado == EstadoMovimiento.pideOtro) {
          texto = tr('Le avisamos a {quien}: falta otro comprobante de {pago}.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.captura;
        } else {
          continue;
        }
        r.add(Aviso(
          id: 'revision-${san.id}-${m.clave}',
          tipo: tipo,
          grupo: GrupoAviso.hoy,
          texto: texto,
          hora: tr('ahora'),
          cuando: DateTime(h.year, h.month, h.day, 23, 58),
          ruta: rutaDeSan(san),
        ));
      }
    }
    return r;
  }

  /// La fila del historial de [m] en [san] para la fecha [fecha] si «Confirmar pagos» la tocó.
  CuotaHistorial? _filaDeRevision(San san, Miembro m, String fecha) {
    switch (revisionDe(san, m)) {
      case EstadoRevision.confirmado:
        return CuotaHistorial(
          fecha: fecha,
          estado: EstadoCuota.confirmado,
          confirmo: 'tú', // idiomas: no
          confirmadoEn: _diaConfirmado(san, m),
          conCaptura: true,
          deRevision: true,
        );
      case EstadoRevision.noLlego:
        return CuotaHistorial(fecha: fecha, estado: EstadoCuota.noLlego, conCaptura: true);
      default:
        return null;
    }
  }

  /// El San familiar como está hoy.
  San get _familiar => sanPorId(familiar.id) ?? familiar;

  /// Lo que hace [EstadoApp.pagoFamiliar].
  PagoFamiliar get _pagoFamiliar {
    final RegistroPago? p = _pagoEnCurso(_familiar, yo);
    if (p == null || p.cubierta) return PagoFamiliar.pendiente;
    return switch (p.estado) {
      EstadoMovimiento.confirmado => PagoFamiliar.confirmado,
      EstadoMovimiento.enviado => PagoFamiliar.enviado,
      _ => PagoFamiliar.pendiente,
    };
  }
}
