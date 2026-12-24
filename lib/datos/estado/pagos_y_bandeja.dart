part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Lo que paga la persona de la sesión y los avisos de su bandeja.
extension _BandejaDelEstado on EstadoApp {
  /// Lo que hace [EstadoApp.pagosDeYokasta].
  List<PagoDeYokasta> _pagosDeYokasta() {
    final List<PagoDeYokasta> r = <PagoDeYokasta>[
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe(familiar.fechaCuota),
        monto: familiar.cuota,
        para: familiar.turnoProximo.miembro.corto,
        estado: switch (pagoFamiliar) {
          PagoFamiliar.pendiente => EstadoPagoYo.porPagar,
          PagoFamiliar.enviado => EstadoPagoYo.enviado,
          PagoFamiliar.confirmado => EstadoPagoYo.confirmado,
        },
      ),
    ];
    final DateTime? entrega = proximaEntrega(barrio);
    if (entrega != null) {
      r.add(PagoDeYokasta(
        san: barrio,
        fecha: entrega,
        monto: barrio.cuotaDe(yo),
        para: '',
        estado: EstadoPagoYo.propiaLaRecoges,
      ));
    }
    r.add(PagoDeYokasta(
      san: oficina,
      fecha: fechaDe(oficina.fechaCuota),
      monto: oficina.cuota,
      para: '',
      estado: EstadoPagoYo.propiaCuentaPagada,
    ));
    final List<Transferencia> deConta = pagosDeLaSesion(contabilidad);
    if (deConta.isNotEmpty) {
      r.add(PagoDeYokasta(
        san: contabilidad,
        fecha: contabilidad.fechasCobro[contabilidad.proximaFecha],
        monto: deConta.fold(0, (int a, Transferencia x) => a + x.monto),
        para: deConta.length == 1
            ? deConta.first.para.corto
            : deConta.map((Transferencia x) => '${x.para.corto} ${contabilidad.dinero(x.monto)}').join(tr(' y a ')),
        // Cómo va tu pago: lo que diga el libro.
        estado: switch (pagoEn(contabilidad, contabilidad.proximaFecha, yo, deConta.first.para)
            ?.estado) {
          EstadoMovimiento.confirmado => EstadoPagoYo.confirmado,
          EstadoMovimiento.enviado => EstadoPagoYo.enviado,
          _ => EstadoPagoYo.porPagar,
        },
      ));
    }
    // Solo los sanes que la persona tiene.
    r.removeWhere((PagoDeYokasta p) => !sanesTodos.contains(p.san));
    r.sort((PagoDeYokasta a, PagoDeYokasta b) => a.fecha.compareTo(b.fecha));
    return r;
  }

  /// Lo que hace [EstadoApp.pagosHechosDeYokasta].
  List<PagoDeYokasta> _pagosHechosDeYokasta() {
    final List<PagoDeYokasta> r = <PagoDeYokasta>[
      PagoDeYokasta(
        san: oficina,
        fecha: fechaDe('30 nov'),
        monto: oficina.cuota,
        para: Gente.wanda.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '25 nov',
      ),
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe('28 nov'),
        monto: familiar.cuota,
        para: Gente.rafael.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '27 nov',
      ),
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe('21 nov'),
        monto: familiar.cuota,
        para: Gente.altagracia.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '20 nov',
      ),
    ];
    // Contabilidad, primera fecha (27 nov): a quién le tocó pagar según el plan de ese día.
    final List<Transferencia> primera = <Transferencia>[
      for (final Transferencia t in planDePagos(
          san: contabilidad, cobranEsaFecha: contabilidad.cobros[0], todosVia: PagoVia.directo))
        if (t.de == yo) t,
    ];
    if (primera.isNotEmpty) {
      r.add(PagoDeYokasta(
        san: contabilidad,
        fecha: contabilidad.fechasCobro[0],
        monto: primera.fold(0, (int a, Transferencia x) => a + x.monto),
        para: primera.map((Transferencia x) => x.para.corto).join(tr(' y ')),
        estado: EstadoPagoYo.confirmado,
        pagoEl: '27 nov',
      ));
    }
    // Solo los sanes que la persona tiene.
    r.removeWhere((PagoDeYokasta p) => !sanesTodos.contains(p.san));
    r.sort((PagoDeYokasta a, PagoDeYokasta b) => b.fecha.compareTo(a.fecha));
    return r;
  }

  /// Lo que hace [EstadoApp.bandeja].
  List<Aviso> get _bandeja {
    final String quien = familiar.turnoProximo.miembro.corto;
    final bool wandaPorConfirmar = cuotasOficina.any((CuotaMiembro c) =>
        c.miembro == Gente.wanda && c.estado == EstadoCuota.porConfirmar);
    final List<Aviso> lista = <Aviso>[
      ..._avisosDeRifa,
      ..._avisosDeRevision,
      if (invitacionParaTi case final DivisionDeNumero d)
        Aviso(
          id: 'division-${d.id}',
          tipo: TipoAviso.invitacion,
          grupo: GrupoAviso.hoy,
          texto: d.lineaInvitacion,
          hora: '10:15 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 15),
          ruta: '/division/invitada',
        ),
      if (wandaPorConfirmar)
        Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.captura,
          grupo: GrupoAviso.hoy,
          texto: tr('Wanda E. te envió la cuota del {fechaCuota}. Falta que la confirmes.', {'fechaCuota': oficina.fechaCuota}),
          hora: '9:40 a. m.',
          cuando: DateTime(2026, 12, 3, 9, 40),
          ruta: '/validar',
        )
      else
        Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('Confirmaste la cuota del {fechaCuota} de Wanda E.', {'fechaCuota': oficina.fechaCuota}),
          hora: '9:40 a. m.',
          cuando: DateTime(2026, 12, 3, 9, 40),
          ruta: '/cuotas',
        ),
      if (pagoFamiliar == PagoFamiliar.enviado)
        Aviso(
          id: 'familiar-enviado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('Enviaste tu cuota a {quien} · falta que confirme', {'quien': quien}),
          hora: '10:02 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 2),
          ruta: '/pagos',
        ),
      if (pagoFamiliar == PagoFamiliar.confirmado)
        Aviso(
          id: 'familiar-confirmado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('{quien} confirmó tu cuota', {'quien': quien}),
          hora: '10:20 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 20),
          ruta: '/pagos',
        ),
      Aviso(
        id: 'familiar-recordatorio',
        tipo: TipoAviso.recordatorio,
        grupo: GrupoAviso.semana,
        texto: tr('Tu cuota de {dinero} del San familiar vence el {fechaConDia}', {'dinero': familiar.dinero(familiar.cuota), 'fechaConDia': fechaConDia(familiar.fechaCuota)}),
        hora: fechaCorta(DateTime(2026, 12, 1)),
          cuando: DateTime(2026, 12, 1, 9, 0),
        ruta: '/pagar',
      ),
      Aviso(
        id: 'almacen-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: tr('{corto} te invitó a «{nombre}»', {'corto': sanAlmacen.organiza.corto, 'nombre': sanAlmacen.nombre}),
        hora: '7:50 a. m.',
        cuando: DateTime(2026, 12, 3, 7, 50),
        ruta: '/u/R9T4ALMC',
      ),
      Aviso(
        id: 'primas-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: tr('{corto} te invitó a «{nombre}»', {'corto': sanPrimas.organiza.corto, 'nombre': sanPrimas.nombre}),
        hora: '8:15 a. m.',
          cuando: DateTime(2026, 12, 3, 8, 15),
        ruta: '/invitacion',
      ),
      Aviso(
        id: 'primas-acepto',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.semana,
        texto: tr('Massiel U. aceptó entrar a San del equipo (2 de 8)'),
        hora: 'mar 1 dic', // idiomas: no
          cuando: DateTime(2026, 12, 1, 12, 0),
        ruta: '/invitar',
      ),
      Aviso(
        id: 'primas-no-quiso',
        tipo: TipoAviso.cancelado,
        grupo: GrupoAviso.semana,
        texto: tr('Pedro A. no quiso entrar a San del equipo'),
        hora: 'lun 30 nov', // idiomas: no
          cuando: DateTime(2026, 11, 30, 12, 0),
        ruta: '/invitar',
      ),
      Aviso(
        id: 'cambio-turno',
        tipo: TipoAviso.cambio,
        grupo: GrupoAviso.semana,
        texto: tr('Franklin T. pidió cambiar su turno con Yudelka B.'),
        hora: tr('ayer'),
          cuando: DateTime(2026, 12, 2, 17, 0),
        ruta: '/cambio',
      ),
      Aviso(
        id: 'turno-15dic',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.antes,
        texto: tr('Te toca cobrar el 15 dic: te llegan {dinero} (tu turno de {dinero2} menos tu cuota).', {'dinero': oficina.dinero(18000), 'dinero2': oficina.dinero(20000)}),
        hora: 'sáb 28 nov', // idiomas: no
          cuando: DateTime(2026, 11, 28, 9, 0),
        ruta: '/san/oficina',
      ),
      Aviso(
        id: 'rafael-recibio',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.antes,
        alguienRecibio: true,
        texto: tr('Rafael R. recibió {dinero} del San familiar', {'dinero': familiar.dinero(4000)}),
        hora: 'sáb 28 nov', // idiomas: no
          cuando: DateTime(2026, 11, 28, 15, 0),
        ruta: '/familiar',
      ),
    ];
    // Cada grupo va de lo más reciente a lo más viejo, por la fecha real del aviso.
    lista.sort((Aviso a, Aviso b) {
      final int g = a.grupo.index.compareTo(b.grupo.index);
      return g != 0 ? g : b.cuando.compareTo(a.cuando);
    });
    return lista;
  }
}
