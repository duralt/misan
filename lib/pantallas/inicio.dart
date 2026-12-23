import 'package:flutter/material.dart';

import '../datos.dart';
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
          tooltip: 'Nuevo san',
          onPressed: () => Navigator.of(context).pushNamed('/nuevo'),
        ),
        IconButton(
          icon: Icon(Icons.calculate_outlined, color: context.col.sobreBanda),
          tooltip: 'Calculadora',
          onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
        ),
        ListenableBuilder(
          listenable: estado,
          builder: (BuildContext context, Widget? _) {
            final int sinLeer = estado.sinLeer;
            return Semantics(
              label: sinLeer == 0
                  ? 'Avisos'
                  : (sinLeer == 1 ? 'Avisos, 1 sin leer' : 'Avisos, $sinLeer sin leer'),
              button: true,
              excludeSemantics: true,
              child: Tooltip(
                message: 'Avisos',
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
          titulo: s.enArmar ? 'Terminar de armar' : 'Terminar de crear',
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
                titulo: 'Pagar ${p.san.dinero(p.monto)}',
                subtitulo:
                    '${p.san.nombre} · a ${p.para} · vence ${fechaCorta(p.fecha)}',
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
                titulo: 'Esperando que ${p.para} confirme tu pago',
                subtitulo: 'San familiar · cuota del ${fechaCorta(p.fecha)}',
                pie: DemoDePantalla(
                  id: 'confirmacion-familiar',
                  titulo: 'Simular confirmación del San familiar',
                  detalle: 'Hace como si quien cobra hubiera confirmado tu pago.',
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
            titulo: 'Pagar ${p.san.dinero(p.monto)}',
            subtitulo: '${p.san.nombre} · a ${p.para} · vence ${fechaCorta(p.fecha)}',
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
        ? 'San de la oficina · ${fechaConDia(oficina.fechaCuota)} · $porConfirmar por confirmar'
        : 'San de la oficina · ${fechaConDia(oficina.fechaCuota)}';
    if (sanesTodos.contains(oficina)) {
    filas.add((
      fechaDe(oficina.fechaCuota),
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuenta),
        titulo: 'Te llegan ${oficina.dinero(tuyo!.neto)}',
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
          titulo: s.seRifa ? 'Recoges ${s.dinero(a.total)}' : 'Te llegan ${s.dinero(a.total)}',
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
        const Fila(
          inicio: CuadritoIcono(IconoMiSan.verificado),
          titulo: 'Nada pendiente por ahora',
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
          titulo: 'Rifar la entrega',
          subtitulo:
              '${barrio.nombre} · ${fechaCorta(entrega)} · ${n - estado.faltanPorPagar(barrio)} de $n confirmados',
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
          titulo: 'Preparar el próximo san',
          subtitulo: '${s.nombre} · termina el ${fechaCorta(ultimaFechaDe(s))}',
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
              ? '${oficina.nombre} · ${oficina.fechaCuota} · ${atrasados.first.miembro.corto} está atrasado'
              : '${oficina.nombre} · ${oficina.fechaCuota} · ${atrasados.first.miembro.corto} y ${atrasados.length - 1} más están atrasados');
      tareas.add((
        fechaDe(oficina.fechaCuota),
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.recordatorio),
          titulo: deben == 1 ? 'Cobrar 1 cuota' : 'Cobrar $deben cuotas',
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
          titulo: 'Aprobar un cambio de turno',
          subtitulo: '${oficina.nombre} · Franklin T. y Yudelka B.',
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
          titulo: 'Aceptar una división',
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
          titulo: porPagar ? 'Pagar el número de ${s.quien.corto}' : 'Pedido de salida',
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
        titulo: 'Ver $resto más',
        flecha: true,
        alTocar: () => setState(() => _verMas = true),
      ),
    ];
  }

  Widget _tarjetaSan(BuildContext context, San san, List<String> lineas) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String rol = puedeOrganizar(san) ? 'Administras' : 'Participas';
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
              titulo: 'Inicio',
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
                    : (pc == 1 ? ' · 1 pago por confirmar' : ' · $pc pagos por confirmar');
                final List<String> lineasOficina = <String>[
                  'Tu turno: ${oficina.tuNumero} · te llegan ${oficina.dinero(desgloseTuyo(oficina)!.neto)} el ${oficina.tuTurno.fecha}',
                  'Confirmados ${oficina.dinero(estado.llegadoOficina)}$sufijoPc',
                ];
                final String quien = familiar.turnoProximo.miembro.corto;
                final String cuotaFamiliar;
                switch (estado.pagoFamiliar) {
                  case PagoFamiliar.pendiente:
                    cuotaFamiliar = 'Tu cuota de esta semana: pendiente';
                    break;
                  case PagoFamiliar.enviado:
                    cuotaFamiliar = 'Tu cuota de esta semana: enviada, falta que $quien confirme';
                    break;
                  case PagoFamiliar.confirmado:
                    cuotaFamiliar = 'Tu cuota de esta semana: confirmada';
                    break;
                }
                final List<String> lineasFamiliar = <String>[
                  'Tu turno: ${familiar.tuNumero} · te llegan ${familiar.dinero(desgloseTuyo(familiar)!.neto)} el ${familiar.tuTurno.fecha}',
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
                            titulo: 'No pudimos leer algunos pagos guardados en este teléfono. '
                                'Guardamos una copia por si hace falta.',
                            fin: IconButton(
                              icon: const Icon(Icons.close_rounded),
                              tooltip: 'Cerrar aviso',
                              onPressed: estado.cerrarAvisoDelLibro,
                            ),
                          ),
                        ],
                      ),
                    Grupo(titulo: 'Te toca', sangria: 72, hijos: _teToca(context)),
                    if (organizar.isNotEmpty)
                      Grupo(
                        titulo: 'Para organizar (${tareas.length})',
                        sangria: 72,
                        hijos: organizar,
                      ),
                    // «Tus sanes»: un título y cuatro tarjetas con la misma estructura de grupo.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Semantics(
                        header: true,
                        child: Text('Tus sanes', style: Theme.of(context).textTheme.titleMedium),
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
                      titulo: 'Actividad',
                      sangria: 72,
                      hijos: <Widget>[
                        if (pago == PagoFamiliar.confirmado)
                          _actividad(
                            IconoMiSan.verificado,
                            '$quien confirmó tu cuota',
                            'San familiar · hoy, 10:20 a. m.',
                          )
                        else if (pago == PagoFamiliar.enviado)
                          _actividad(
                            IconoMiSan.comprobante,
                            'Enviaste tu cuota a $quien · falta que confirme',
                            'San familiar · hoy, 10:02 a. m.',
                          ),
                        if (sanesTodos.contains(oficina))
                          _actividad(
                              IconoMiSan.comprobante,
                              'Wanda E. te envió la cuota del ${oficina.fechaCuota}',
                              '${oficina.nombre} · hoy, 9:40 a. m.'),
                        if (puedeOrganizar(oficina) && sanesTodos.contains(oficina))
                          _actividad(IconoMiSan.recordatorio,
                              'Recordatorio enviado por WhatsApp a 2 personas',
                              '${oficina.nombre} · ayer'),
                        if (sanesTodos.contains(familiar))
                          _actividad(
                              IconoMiSan.cuenta,
                              '${_turnoAnterior(familiar).miembro.corto} recibió ${familiar.dinero(familiar.entrega)}',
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
