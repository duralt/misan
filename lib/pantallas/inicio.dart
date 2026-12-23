import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../salidas.dart' show EstadoSalida, SalidaDeSan;
import '../sin_terminar.dart';
import 'sanes.dart' show seguirSinTerminar;
import '../tema.dart';
import '../widgets/banda.dart';
import '../widgets/boton_demo.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/marca.dart';
import '../widgets/resumen_san.dart';
import '../widgets/ronda.dart';
import 'cambio.dart';

/// El turno que ya cobró justo antes del próximo.
Turno _turnoAnterior(San san) => san.turnos.firstWhere((Turno t) => t.numero == san.proximo - 1);

class PantallaInicio extends StatefulWidget {
  const PantallaInicio({super.key, required this.alPerfil});

  /// Abre la pestaña Perfil.
  final VoidCallback alPerfil;

  @override
  State<PantallaInicio> createState() => _EstadoPantallaInicio();
}

class _EstadoPantallaInicio extends State<PantallaInicio> {
  @override
  void initState() {
    super.initState();
    sinTerminar.revisar();
  }

  /// «Ver N más» abre las tareas de organizar que no caben en las 3 primeras.
  bool _verMas = false;

  static const int _maximoTareas = 3;

  Widget _acciones(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          icon: Icon(Icons.add_rounded, color: context.col.sobreBanda),
          tooltip: tr('Nuevo san'),
          onPressed: () => Navigator.of(context).pushNamed('/nuevo'),
        ),
        IconButton(
          icon: Icon(Icons.calculate_outlined, color: context.col.sobreBanda),
          tooltip: tr('Calculadora'),
          onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
        ),
        ListenableBuilder(
          listenable: estado,
          builder: (BuildContext context, Widget? _) {
            final int sinLeer = estado.sinLeer;
            return Semantics(
              label: sinLeer == 0
                  ? tr('Avisos')
                  : (sinLeer == 1 ? tr('Avisos, 1 sin leer') : tr('Avisos, {sinLeer} sin leer', {'sinLeer': sinLeer})),
              button: true,
              excludeSemantics: true,
              child: Tooltip(
                message: tr('Avisos'),
                child: InkWell(
                  onTap: () => Navigator.of(context).pushNamed('/avisos'),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        IconoMS(IconoMiSan.campana, tam: 24, color: context.col.sobreBanda),
                        if (sinLeer > 0)
                          Positioned(
                            top: 10,
                            right: 11,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: context.col.acento,
                                shape: BoxShape.circle,
                                border: Border.all(color: context.col.bandaDe, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  /// «Te toca»: solo lo de Yokasta (pagar y recibir), por fecha. Sale de la misma lista que Pagos.
  List<Widget> _teToca(BuildContext context) {
    final List<(DateTime, Widget)> filas = <(DateTime, Widget)>[];
    // Los sanes sin terminar van primero.
    final List<Widget> sinTerminarFilas = <Widget>[
      for (final SinTerminar s in sinTerminar.lista)
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.libreta),
          titulo: s.enArmar ? tr('Terminar de armar') : tr('Terminar de crear'),
          subtitulo: '${s.titulo} · ${s.faltaCorto}',
          flecha: true,
          alTocar: () => seguirSinTerminar(context, s),
        ),
    ];
    for (final PagoDeYokasta p in estado.pagosDeYokasta()) {
      if (p.san.id == 'familiar') {
        switch (p.estado) {
          case EstadoPagoYo.porPagar:
            filas.add((
              p.fecha,
              Fila(
                inicio: const CuadritoIcono(IconoMiSan.cuota),
                titulo: tr('Pagar {dinero}', {'dinero': p.san.dinero(p.monto)}),
                subtitulo:
                    tr('{nombre} · a {para} · vence {fechaCorta}', {'nombre': p.san.nombre, 'para': p.para, 'fechaCorta': fechaCorta(p.fecha)}),
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/pagar'),
              ),
            ));
            break;
          case EstadoPagoYo.enviado:
            filas.add((
              p.fecha,
              Fila(
                inicio: const CuadritoIcono(IconoMiSan.candado),
                titulo: tr('Esperando que {para} confirme tu pago', {'para': p.para}),
                subtitulo: tr('San familiar · cuota del {fechaCorta}', {'fechaCorta': fechaCorta(p.fecha)}),
                pie: DemoDePantalla(
                  id: 'confirmacion-familiar',
                  titulo: tr('Simular confirmación del San familiar'),
                  detalle: tr('Hace como si quien cobra hubiera confirmado tu pago.'),
                  alTocar: estado.simularConfirmacionFamiliar,
                ),
              ),
            ));
            break;
          default:
            break;
        }
      } else if (p.san.id == 'contabilidad') {
        filas.add((
          p.fecha,
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.cuota),
            titulo: tr('Pagar {dinero}', {'dinero': p.san.dinero(p.monto)}),
            subtitulo: tr('{nombre} · a {para} · vence {fechaCorta}', {'nombre': p.san.nombre, 'para': p.para, 'fechaCorta': fechaCorta(p.fecha)}),
            flecha: true,
            alTocar: () => Navigator.of(context).pushNamed('/pagar', arguments: contabilidad),
          ),
        ));
      }
    }
    // San de la oficina: lo que Yokasta recibe en su turno.
    final int porConfirmar = estado.porConfirmarOficina;
    final DesgloseCobro? tuyo = desgloseTuyo(oficina);
    final String sub = porConfirmar > 0
        ? tr('San de la oficina · {fechaConDia} · {porConfirmar} por confirmar', {'fechaConDia': fechaConDia(oficina.fechaCuota), 'porConfirmar': porConfirmar})
        : tr('San de la oficina · {fechaConDia}', {'fechaConDia': fechaConDia(oficina.fechaCuota)});
    if (sanesTodos.contains(oficina)) {
    filas.add((
      fechaDe(oficina.fechaCuota),
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuenta),
        titulo: tr('Te llegan {dinero}', {'dinero': oficina.dinero(tuyo!.neto)}),
        subtitulo: sub,
        flecha: true,
        alTocar: () => porConfirmar > 0
            ? Navigator.of(context).pushNamed('/validar')
            : Navigator.of(context).pushNamed('/san'),
      ),
    ));
    }
    // Sanes por números y que se rifan: lo que ya confirmaste y lo que falta.
    for (final San s in <San>[contabilidad, barrio]) {
      if (!sanesTodos.contains(s)) continue;
      final AvanceDeCobro? a = estado.avanceDe(s);
      if (a == null || a.completo) continue;
      final DateTime? f = s.seRifa ? estado.proximaEntrega(s) : s.fechasCobro[s.proximaFecha];
      if (f == null) continue;
      filas.add((
        f,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.comprobante),
          titulo: s.seRifa ? tr('Recoges {dinero}', {'dinero': s.dinero(a.total)}) : tr('Te llegan {dinero}', {'dinero': s.dinero(a.total)}),
          subtitulo: '${s.nombre} · ${fechaCorta(f)}',
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/validar', arguments: s),
        ),
      ));
    }
    filas.sort(((DateTime, Widget) a, (DateTime, Widget) b) => a.$1.compareTo(b.$1));
    if (sinTerminarFilas.isNotEmpty) {
      return <Widget>[...sinTerminarFilas, for (final (DateTime, Widget) f in filas) f.$2];
    }
    if (filas.isEmpty) {
      return <Widget>[
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.verificado),
          titulo: tr('Nada pendiente por ahora'),
        ),
      ];
    }
    return <Widget>[for (final (DateTime, Widget) f in filas) f.$2];
  }

  /// «Para organizar»: lo que le toca hacer a Yokasta como organizadora, por fecha; lo que no
  /// tiene fecha va al final.
  List<Widget> _tareasDeOrganizar(BuildContext context) {
    final List<(DateTime?, Widget)> tareas = <(DateTime?, Widget)>[];
    // Solo los sanes que organizas: el rol va por san.
    final List<San> mios = sanesQueAdministras;
    final DateTime? entrega = estado.proximaEntrega(barrio);
    if (mios.contains(barrio) && entrega != null && estado.listoParaRifar(barrio)) {
      final int n = barrio.participaciones.length;
      tareas.add((
        entrega,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.sorteo),
          titulo: tr('Rifar la entrega'),
          subtitulo:
              tr('{nombre} · {fechaCorta} · {v1} de {n} confirmados', {'nombre': barrio.nombre, 'fechaCorta': fechaCorta(entrega), 'v1': n - estado.faltanPorPagar(barrio), 'n': n}),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/san/barrio'),
        ),
      ));
    }
    // «Preparar el próximo san»: cuando un san que organizas entra en su ventana de aviso.
    for (final San s in mios) {
      if (!estado.enVentanaDeRenovacion(s)) continue;
      tareas.add((
        ultimaFechaDe(s),
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.ronda),
          titulo: tr('Preparar el próximo san'),
          subtitulo: tr('{nombre} · termina el {fechaCorta}', {'nombre': s.nombre, 'fechaCorta': fechaCorta(ultimaFechaDe(s))}),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/proximo', arguments: s),
        ),
      ));
    }
    final List<CuotaMiembro> cuotas = estado.cuotasOficina;
    final int deben = estado.debenOficina;
    if (mios.contains(oficina) && deben > 0) {
      final List<CuotaMiembro> atrasados =
          cuotas
              .where((CuotaMiembro q) =>
                  q.estado == EstadoCuota.atrasado || q.estado == EstadoCuota.noLlego)
              .toList();
      final String nota = atrasados.isEmpty
          ? '${oficina.nombre} · ${oficina.fechaCuota}'
          : (atrasados.length == 1
              ? tr('{nombre} · {fechaCuota} · {corto} está atrasado', {'nombre': oficina.nombre, 'fechaCuota': oficina.fechaCuota, 'corto': atrasados.first.miembro.corto})
              : tr('{nombre} · {fechaCuota} · {corto} y {v1} más están atrasados', {'nombre': oficina.nombre, 'fechaCuota': oficina.fechaCuota, 'corto': atrasados.first.miembro.corto, 'v1': atrasados.length - 1}));
      tareas.add((
        fechaDe(oficina.fechaCuota),
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.recordatorio),
          titulo: deben == 1 ? tr('Cobrar 1 cuota') : tr('Cobrar {deben} cuotas', {'deben': deben}),
          subtitulo: nota,
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/cuotas'),
        ),
      ));
    }
    if (mios.contains(oficina) && estado.cambio == EstadoCambio.pendiente) {
      tareas.add((
        null,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.cambio),
          titulo: tr('Aprobar un cambio de turno'),
          subtitulo: tr('{nombre} · Franklin T. y Yudelka B.', {'nombre': oficina.nombre}),
          flecha: true,
          alTocar: () => mostrarCambio(context, san: oficina),
        ),
      ));
    }
    // Las divisiones de número que esperan a quien organiza (solo las de sanes que organizas).
    for (final DivisionDeNumero d in estado.divisionesPorOrganizar) {
      tareas.add((
        null,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.persona),
          titulo: tr('Aceptar una división'),
          subtitulo: '${d.contexto.sanNombre} · ${d.quienes}',
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/division', arguments: d.id),
        ),
      ));
    }
    // Las salidas: lo que pidió quien quiere salir, y el pago de quien organiza cuando toma el número.
    for (final SalidaDeSan s in estado.salidas) {
      final San? san = sanPorId(s.sanId);
      if (san == null || !puedeOrganizar(san)) continue;
      final bool porPagar = s.estado == EstadoSalida.aceptada && s.tomador == yo;
      if (s.estado != EstadoSalida.pedida && !porPagar) continue;
      tareas.add((
        null,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.persona),
          titulo: porPagar ? tr('Pagar el número de {corto}', {'corto': s.quien.corto}) : tr('Pedido de salida'),
          subtitulo: '${s.sanNombre} · ${s.quien.corto}',
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/salida', arguments: s.id),
        ),
      ));
    }
    // Con fecha, de la más próxima a la más lejana; sin fecha, al final (el orden se mantiene).
    final List<(DateTime?, Widget)> ordenadas = <(DateTime?, Widget)>[
      ...tareas.where(((DateTime?, Widget) t) => t.$1 != null).toList()
        ..sort(((DateTime?, Widget) a, (DateTime?, Widget) b) => a.$1!.compareTo(b.$1!)),
      ...tareas.where(((DateTime?, Widget) t) => t.$1 == null),
    ];
    return <Widget>[for (final (DateTime?, Widget) t in ordenadas) t.$2];
  }

  /// Las tres primeras tareas, o todas si ya se abrió «Ver N más».
  List<Widget> _paraOrganizar(BuildContext context, List<Widget> filas) {
    if (filas.length <= _maximoTareas || _verMas) return filas;
    final int resto = filas.length - _maximoTareas;
    return <Widget>[
      ...filas.take(_maximoTareas),
      Fila(
        titulo: tr('Ver {resto} más', {'resto': resto}),
        flecha: true,
        alTocar: () => setState(() => _verMas = true),
      ),
    ];
  }

  Widget _tarjetaSan(BuildContext context, San san, List<String> lineas) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String rol = puedeOrganizar(san) ? tr('Administras') : tr('Participas');
    final String ruta = rutaDeSan(san);
    return InkWell(
      onTap: () => Navigator.of(context).pushNamed(ruta),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(san.nombre, style: t.textTheme.titleMedium)),
                const SizedBox(width: 8),
                Text(rol, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Ronda(san: san),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (int i = 0; i < lineas.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: Text(lineas[i], style: t.textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Fila _actividad(IconoMiSan icono, String titulo, String detalle) {
    return Fila(inicio: CuadritoIcono(icono), titulo: titulo, subtitulo: detalle);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: <Widget>[
          ListenableBuilder(
            listenable: sinTerminar,
            builder: (BuildContext context, Widget? _) => BandaPestana(
              titulo: tr('Inicio'),
              subtitulo: fechaLarga(sinTerminar.hoy),
              inicio: MarcaMiSan(tam: 44, navidad: temporadaNavidad),
              acciones: <Widget>[_acciones(context)],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge(<Listenable>[estado, sinTerminar]),
              builder: (BuildContext context, Widget? _) {
                final int pc = estado.porConfirmarOficina;
                final String sufijoPc = pc == 0
                    ? ''
                    : (pc == 1 ? tr(' · 1 pago por confirmar') : tr(' · {pc} pagos por confirmar', {'pc': pc}));
                final List<String> lineasOficina = <String>[
                  tr('Tu turno: {tuNumero} · te llegan {dinero} el {fecha}', {'tuNumero': oficina.tuNumero, 'dinero': oficina.dinero(desgloseTuyo(oficina)!.neto), 'fecha': oficina.tuTurno.fecha}),
                  tr('Confirmados {dinero}{sufijoPc}', {'dinero': oficina.dinero(estado.llegadoOficina), 'sufijoPc': sufijoPc}),
                ];
                final String quien = familiar.turnoProximo.miembro.corto;
                final String cuotaFamiliar;
                switch (estado.pagoFamiliar) {
                  case PagoFamiliar.pendiente:
                    cuotaFamiliar = tr('Tu cuota de esta semana: pendiente');
                    break;
                  case PagoFamiliar.enviado:
                    cuotaFamiliar = tr('Tu cuota de esta semana: enviada, falta que {quien} confirme', {'quien': quien});
                    break;
                  case PagoFamiliar.confirmado:
                    cuotaFamiliar = tr('Tu cuota de esta semana: confirmada');
                    break;
                }
                final List<String> lineasFamiliar = <String>[
                  tr('Tu turno: {tuNumero} · te llegan {dinero} el {fecha}', {'tuNumero': familiar.tuNumero, 'dinero': familiar.dinero(desgloseTuyo(familiar)!.neto), 'fecha': familiar.tuTurno.fecha}),
                  cuotaFamiliar,
                ];
                final PagoFamiliar pago = estado.pagoFamiliar;
                final List<Widget> tareas = _tareasDeOrganizar(context);
                final List<Widget> organizar = _paraOrganizar(context, tareas);
                return ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    // Lo guardado del libro no se leyó entero: se avisa una vez (se guardó copia).
                    if (estado.avisoDelLibro)
                      Grupo(
                        margen: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        hijos: <Widget>[
                          Fila(
                            inicio: const Icon(Icons.info_outline_rounded),
                            titulo: tr('No pudimos leer algunos pagos guardados en este teléfono. '
                                'Guardamos una copia por si hace falta.'),
                            fin: IconButton(
                              icon: const Icon(Icons.close_rounded),
                              tooltip: tr('Cerrar aviso'),
                              onPressed: estado.cerrarAvisoDelLibro,
                            ),
                          ),
                        ],
                      ),
                    Grupo(titulo: tr('Te toca'), sangria: 72, hijos: _teToca(context)),
                    if (organizar.isNotEmpty)
                      Grupo(
                        titulo: tr('Para organizar ({tareas})', {'tareas': tareas.length}),
                        sangria: 72,
                        hijos: organizar,
                      ),
                    // «Tus sanes»: un título y cuatro tarjetas con la misma estructura de grupo.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Semantics(
                        header: true,
                        child: Text(tr('Tus sanes'), style: Theme.of(context).textTheme.titleMedium),
                      ),
                    ),
                    // Los sanes que de verdad tiene la persona, cada uno con su rol.
                    for (final San s in sanesTodos)
                      if (s.modalidad == ModalidadSan.porNumeros)
                        ResumenSanNumeros(san: s, margen: const EdgeInsets.fromLTRB(16, 12, 16, 0))
                      else if (s.seRifa)
                        ResumenSanBarrio(san: s, margen: const EdgeInsets.fromLTRB(16, 12, 16, 0))
                      else
                        Grupo(
                          margen: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          hijos: <Widget>[
                            _tarjetaSan(
                              context,
                              s,
                              s.id == oficina.id
                                  ? lineasOficina
                                  : (s.id == familiar.id
                                      ? lineasFamiliar
                                      : <String>[s.proximoTexto]),
                            ),
                          ],
                        ),
                    Grupo(
                      titulo: tr('Actividad'),
                      sangria: 72,
                      hijos: <Widget>[
                        if (pago == PagoFamiliar.confirmado)
                          _actividad(
                            IconoMiSan.verificado,
                            tr('{quien} confirmó tu cuota', {'quien': quien}),
                            tr('San familiar · hoy, 10:20 a. m.'),
                          )
                        else if (pago == PagoFamiliar.enviado)
                          _actividad(
                            IconoMiSan.comprobante,
                            tr('Enviaste tu cuota a {quien} · falta que confirme', {'quien': quien}),
                            tr('San familiar · hoy, 10:02 a. m.'),
                          ),
                        if (sanesTodos.contains(oficina))
                          _actividad(
                              IconoMiSan.comprobante,
                              tr('Wanda E. te envió la cuota del {fechaCuota}', {'fechaCuota': oficina.fechaCuota}),
                              tr('{nombre} · hoy, 9:40 a. m.', {'nombre': oficina.nombre})),
                        if (puedeOrganizar(oficina) && sanesTodos.contains(oficina))
                          _actividad(IconoMiSan.recordatorio,
                              tr('Recordatorio enviado por WhatsApp a 2 personas'),
                              tr('{nombre} · ayer', {'nombre': oficina.nombre})),
                        if (sanesTodos.contains(familiar))
                          _actividad(
                              IconoMiSan.cuenta,
                              tr('{corto} recibió {dinero}', {'corto': _turnoAnterior(familiar).miembro.corto, 'dinero': familiar.dinero(familiar.entrega)}),
                              '${familiar.nombre} · ${_turnoAnterior(familiar).fecha}'),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
