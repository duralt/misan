import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../acciones.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
import '../widgets/iniciales.dart';
import '../widgets/monto.dart';
import '../widgets/ronda.dart';
import 'cambio.dart';
import 'pagos.dart';
import 'reglas.dart';

class PantallaSan extends StatefulWidget {
  const PantallaSan({
    super.key,
    required this.id,
    this.pestana = 0,
    this.abrirCambio = false,
  });

  final String id;
  final int pestana;
  final bool abrirCambio;

  @override
  State<PantallaSan> createState() => _EstadoPantallaSan();
}

class _EstadoPantallaSan extends State<PantallaSan> {
  late int _vista;
  int _filtro = 0;
  bool _abierto = false;

  San get _san => sanPorId(widget.id);

  @override
  void initState() {
    super.initState();
    _vista = widget.pestana.clamp(0, 2).toInt();
    if (widget.abrirCambio) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) mostrarCambio(context);
      });
    }
  }

  // ---------- acciones ----------

  String get _invitacion =>
      'Hola. Te invito a recibir por WhatsApp los recordatorios del San de la oficina. Solo tienes que aceptar el mensaje de MiSan.';

  void _copiarInvitacion() {
    Clipboard.setData(ClipboardData(text: _invitacion));
    if (mounted) avisar(context, 'Invitación copiada');
  }

  void _marcarPagado(Miembro m) {
    estado.marcarPagado(m);
    avisar(
      context,
      'Marcaste a ${m.corto} como pagado',
      accion: 'Deshacer',
      alTocar: () => estado.deshacerPagado(m),
    );
  }

  void _recordar(Miembro m) {
    if (m.aceptoWhatsApp) {
      avisar(context, 'Le recordamos a ${m.corto} por WhatsApp');
    } else {
      avisar(
        context,
        '${m.corto} no ha aceptado mensajes de WhatsApp. Pásale la invitación para que la acepte.',
        accion: 'Copiar invitación',
        alTocar: _copiarInvitacion,
      );
    }
  }

  void _recordarGrupo() {
    final List<Miembro> deben = estado.cuotasOficina
        .where((CuotaMiembro q) => q.estado != EstadoCuota.pagado)
        .map((CuotaMiembro q) => q.miembro)
        .toList();
    final int enviados = deben.where((Miembro m) => m.aceptoWhatsApp).length;
    final List<String> sin =
        deben.where((Miembro m) => !m.aceptoWhatsApp).map((Miembro m) => m.corto).toList();
    String texto = 'Enviamos el recordatorio a $enviados.';
    if (sin.isNotEmpty) {
      final String nombres = sin.join(', ');
      texto += sin.length == 1
          ? ' $nombres no ha aceptado mensajes de WhatsApp.'
          : ' $nombres no han aceptado mensajes de WhatsApp.';
      avisar(context, texto, accion: 'Copiar invitación', alTocar: _copiarInvitacion);
    } else {
      avisar(context, texto);
    }
  }

  // ---------- piezas ----------

  Widget _barra(List<Widget> botones) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Material(
      color: c.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.outlineVariant))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: botones,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _barraInferior(San san) {
    final bool admin = san.rol == Rol.administras;
    if (_vista == 2) return null;
    if (admin) {
      final int n = estado.debenOficina;
      return _barra(<Widget>[
        Expanded(
          child: FilledButton(
            onPressed: n == 0 ? null : _recordarGrupo,
            child: Text(
              n == 0 ? 'Nadie debe' : 'Recordar a los $n que deben',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ]);
    }
    if (estado.esperando) {
      final ThemeData t = Theme.of(context);
      return _barra(<Widget>[
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Tu cuota está enviada; falta que Altagracia R. confirme',
              textAlign: TextAlign.center,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      ]);
    }
    return _barra(<Widget>[
      Expanded(
        child: FilledButton(
          onPressed: () => yaPague(context),
          child: const Text('Ya pagué mi cuota', textAlign: TextAlign.center),
        ),
      ),
    ]);
  }

  // ---------- Turnos ----------

  Widget _filaTurno(San san, Turno t) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final bool pasado = t.numero < san.proximo;
    final bool proximo = t.numero == san.proximo;
    final bool soyYo = t.numero == san.tuNumero;
    Widget? fin;
    if (pasado) {
      fin = Text('Recibió', style: tt.bodyMedium!.copyWith(color: c.onSurfaceVariant));
    } else if (proximo) {
      fin = const EstadoTexto.proximo();
    }
    return Fila(
      inicio: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 56,
            child: Text(
              t.fecha,
              style: tt.bodyMedium!.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          SizedBox(
            width: 24,
            child: Text(
              '${t.numero}',
              textAlign: TextAlign.right,
              style: tt.bodyMedium!
                  .copyWith(fontWeight: FontWeight.w600, color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
      titulo: t.miembro.nombre,
      marca: soyYo ? 'Tú' : null,
      subtitulo: proximo ? 'recibe ${rd(san.entrega)}' : null,
      fin: fin,
    );
  }

  Widget _separadorHoy() {
    final ColorScheme c = Theme.of(context).colorScheme;
    return SeparadorGrupo(
      child: Container(
      color: c.surfaceContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: <Widget>[
          Text(
            'Hoy, 3 dic',
            style: Theme.of(context)
                .textTheme
                .labelMedium!
                .copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: c.outline, height: 1)),
        ],
      ),
      ),
    );
  }

  Widget _vistaTurnos(San san) {
    final List<Turno> turnos = estado.turnosDe(san);
    final List<Turno> pasados = turnos.where((Turno t) => t.numero < san.proximo).toList();
    final List<Turno> siguen = turnos.where((Turno t) => t.numero >= san.proximo).toList();
    final ColorScheme c = Theme.of(context).colorScheme;
    final int atrasados = estado.atrasadosDe(san);

    final List<Widget> orden = <Widget>[];
    if (pasados.isNotEmpty) {
      orden.add(Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Fila(
            titulo: 'Turnos 1 a ${pasados.length} · ya recibieron',
            fin: Icon(
              _abierto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              color: c.onSurfaceVariant,
            ),
            alTocar: () => setState(() => _abierto = !_abierto),
          ),
          if (_abierto)
            for (final Turno t in pasados) ...<Widget>[
              const Divider(indent: 16, endIndent: 0),
              _filaTurno(san, t),
            ],
        ],
      ));
    }
    orden.add(_separadorHoy());
    for (final Turno t in siguen) {
      orden.add(_filaTurno(san, t));
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Ronda(san: san),
        ),
        Grupo(
          hijos: <Widget>[
            Fila(titulo: 'Cada turno recibe', fin: MontoRD(san.entrega, tam: 17)),
            Fila(
              titulo: 'Sin atrasos',
              fin: Text(
                '${san.numeros - atrasados} de ${san.numeros}',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ],
        ),
        Grupo(
          titulo: 'Orden de cobro',
          accion: TextButton(
            onPressed: san.rol == Rol.administras
                ? () => mostrarCambio(context)
                : () => pedirCambioDeTurno(context),
            child: Text(san.rol == Rol.administras ? 'Cambiar turnos' : 'Pedir cambio'),
          ),
          hijos: orden,
        ),
      ],
    );
  }

  // ---------- Cuotas ----------

  List<Widget> _filaCuota(CuotaMiembro q) {
    final bool pago = q.estado == EstadoCuota.pagado;
    final Miembro m = q.miembro;
    return <Widget>[
      Fila(
        inicio: Iniciales(m.iniciales),
        titulo: m.nombre,
        subtitulo: q.detalle,
        pie: pago ? null : EstadoTexto.cuota(q.estado),
        fin: pago
            ? const EstadoTexto.cuota(EstadoCuota.pagado)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextButton(
                    onPressed: () => _recordar(m),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Recordar'),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded),
                    tooltip: 'Más acciones',
                    onSelected: (String v) {
                      if (v == 'pagado') {
                        _marcarPagado(m);
                      } else {
                        _recordar(m);
                      }
                    },
                    itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(value: 'pagado', child: Text('Marcar como pagado')),
                      PopupMenuItem<String>(value: 'whatsapp', child: Text('Recordar por WhatsApp')),
                    ],
                  ),
                ],
              ),
      ),
    ];
  }

  Widget _vistaCuotasAdmin(San san) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final List<CuotaMiembro> todas = estado.cuotasOficina;
    final List<CuotaMiembro> atrasadas =
        todas.where((CuotaMiembro q) => q.estado == EstadoCuota.atrasado).toList();
    final List<CuotaMiembro> pendientes =
        todas.where((CuotaMiembro q) => q.estado == EstadoCuota.pendiente).toList();
    final List<CuotaMiembro> pagadas =
        todas.where((CuotaMiembro q) => q.estado == EstadoCuota.pagado).toList();
    final int deben = atrasadas.length + pendientes.length;
    final int pagaron = pagadas.length;
    final int cobrado = pagaron * san.cuota;
    final int total = san.numeros * san.cuota;
    final int falta = total - cobrado;

    List<CuotaMiembro> visibles;
    if (_filtro == 0) {
      visibles = <CuotaMiembro>[...atrasadas, ...pendientes];
    } else if (_filtro == 1) {
      visibles = pagadas;
    } else {
      visibles = <CuotaMiembro>[...atrasadas, ...pendientes, ...pagadas];
    }

    final List<Color> colores = <Color>[
      for (int i = 0; i < pagaron; i++) c.primary,
      for (int i = 0; i < pendientes.length; i++) c.outlineVariant,
      for (int i = 0; i < atrasadas.length; i++) c.error,
    ];

    final List<Widget> filas = <Widget>[];
    for (final CuotaMiembro q in visibles) {
      filas.addAll(_filaCuota(q));
    }

    final Widget lista;
    if (visibles.isEmpty && _filtro == 1) {
      lista = Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Nadie ha pagado todavía la cuota del ${san.fechaCuota}.',
            textAlign: TextAlign.center,
            style: t.textTheme.bodyLarge,
          ),
        ),
      );
    } else if (visibles.isEmpty) {
      lista = Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: <Widget>[
              Text(
                'Todos pagaron la cuota del ${san.fechaCuota}.',
                textAlign: TextAlign.center,
                style: t.textTheme.bodyLarge,
              ),
              const SizedBox(height: 4),
              Text(
                '${san.turnoProximo.miembro.corto} recibe ${rd(san.entrega)} el ${san.turnoProximo.fecha}.',
                textAlign: TextAlign.center,
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    } else {
      lista = Grupo(hijos: filas);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text('Cuota del ${san.fechaCuota}', style: t.textTheme.titleLarge),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pushNamed('/recordatorios'),
                    icon: const Icon(Icons.notifications_none_rounded),
                    label: const Text('Recordatorios'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  MontoRD(cobrado, tam: 28),
                  Flexible(
                    child: Text(
                      ' de ${rd(total)}',
                      style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                label: '$pagaron de ${san.numeros} pagaron',
                child: ExcludeSemantics(
                  child: Row(
                    children: <Widget>[
                      for (final Color color in colores)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1.5),
                            child: Container(
                              height: 8,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                falta > 0
                    ? '$pagaron de ${san.numeros} pagaron · faltan ${rd(falta)}'
                    : '$pagaron de ${san.numeros} pagaron',
                style: t.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilterChip(
                    label: Text('Por cobrar $deben'),
                    selected: _filtro == 0,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 0),
                  ),
                  FilterChip(
                    label: Text('Pagaron $pagaron'),
                    selected: _filtro == 1,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 1),
                  ),
                  FilterChip(
                    label: Text('Todos ${todas.length}'),
                    selected: _filtro == 2,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 2),
                  ),
                ],
              ),
            ],
          ),
        ),
        lista,
      ],
    );
  }

  Widget _vistaCuotasParticipas() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Grupo(titulo: 'Tus cuotas', hijos: filasCuotasFamiliar(conSan: false)),
      ],
    );
  }

  // ---------- Miembros ----------

  Widget _vistaMiembros(San san) {
    final TextTheme tt = Theme.of(context).textTheme;
    final ColorScheme c = Theme.of(context).colorScheme;
    final List<Turno> turnos = estado.turnosDe(san);
    final int aceptaron = turnos.where((Turno t) => t.miembro.aceptoWhatsApp).length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Grupo(
          hijos: <Widget>[
            for (final Turno t in turnos)
              Fila(
                inicio: Iniciales(t.miembro.iniciales),
                titulo: t.miembro.nombre,
                marca: t.numero == san.tuNumero ? 'Tú' : null,
                subtitulo: 'Turno ${t.numero} · ${t.fecha}',
                fin: t.miembro.aceptoWhatsApp
                    ? Text(
                        'WhatsApp activo',
                        style: tt.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                      )
                    : const EstadoTexto.cuota(EstadoCuota.pendiente, texto: 'Sin WhatsApp'),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            '$aceptaron de ${san.numeros} aceptaron recibir mensajes por WhatsApp.',
            style: tt.labelMedium!.copyWith(color: c.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  // ---------- pantalla ----------

  @override
  Widget build(BuildContext context) {
    final San san = _san;
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool admin = san.rol == Rol.administras;

    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final Widget cuerpo;
        if (_vista == 0) {
          cuerpo = _vistaTurnos(san);
        } else if (_vista == 1) {
          cuerpo = admin ? _vistaCuotasAdmin(san) : _vistaCuotasParticipas();
        } else {
          cuerpo = _vistaMiembros(san);
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(san.nombre),
            leading: Navigator.of(context).canPop()
                ? null
                : IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: 'Volver',
                    onPressed: () => volver(context, '/sanes'),
                  ),
            actions: <Widget>[
              IconButton(
                icon: const Icon(Icons.help_outline_rounded),
                tooltip: 'Cómo funciona este san',
                onPressed: () => mostrarReglas(context, san),
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      san.resumen,
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                    Text(
                      admin ? 'Lo administras tú' : 'Lo administra ${san.administradora}',
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: SegmentedButton<int>(
                  segments: const <ButtonSegment<int>>[
                    ButtonSegment<int>(value: 0, label: Text('Turnos')),
                    ButtonSegment<int>(value: 1, label: Text('Cuotas')),
                    ButtonSegment<int>(value: 2, label: Text('Miembros')),
                  ],
                  selected: <int>{_vista},
                  showSelectedIcon: false,
                  onSelectionChanged: (Set<int> s) => setState(() => _vista = s.first),
                ),
              ),
              Expanded(child: cuerpo),
            ],
          ),
          bottomNavigationBar: _barraInferior(san),
        );
      },
    );
  }
}
