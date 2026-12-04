import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/fila_miembro.dart';
import '../widgets/selector_secciones.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/menu_san.dart';
import 'reglas.dart';

/// Lo que /pagar necesita para entregarle la rifa al que salió.
class ArgumentosEntrega {
  const ArgumentosEntrega(this.san, this.pago, this.fecha);
  final San san;
  final Transferencia pago;
  final DateTime fecha;
}

TextStyle _cifras(TextStyle base, {FontWeight? peso, Color? color}) => base.copyWith(
      fontFamily: familiaLetra,
      fontWeight: peso,
      color: color,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

/// «Pedro A.» o, si lleva varios números, «Pedro A. · número 2».
String _boletoTexto(San san, Boleto b) =>
    san.numerosDe(b.miembro) > 1 ? '${b.miembro.corto} · número ${b.n}' : b.miembro.corto;

/// El san que se rifa en cada entrega (San del barrio).
class PantallaSanBarrio extends StatefulWidget {
  const PantallaSanBarrio({super.key});

  @override
  State<PantallaSanBarrio> createState() => _EstadoPantallaSanBarrio();
}

class _EstadoPantallaSanBarrio extends State<PantallaSanBarrio> {
  /// 0 = Entregas, 1 = Miembros.
  int _vista = 0;

  String _cabecera(San san) {
    final int dia = san.calendario!.dias.first;
    final String nombreDia = nombreDiaSemana(dia);
    final String plural = dia >= 6 ? '${nombreDia}s' : nombreDia;
    final String cuando = san.cuandoRifa == CuandoRifa.alReunir
        ? 'le pagan a la organizadora'
        : 'pagan directo al que sale';
    return '${rd(san.valorNumero)} ${san.frecuencia} ($plural) · ${san.participaciones.length} personas · '
        'se rifa en cada entrega · $cuando';
  }

  @override
  Widget build(BuildContext context) {
    final San san = barrio;
    return Scaffold(
      appBar: AppBar(
        title: Text(san.nombre),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.help_outline_rounded),
            tooltip: 'Cómo funciona',
            onPressed: () => mostrarReglas(context, san),
          ),
          MenuSan(san: san),
        ],
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/sanes'),
              ),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final ThemeData t = Theme.of(context);
          final ColorScheme c = t.colorScheme;
          final List<Rifa> hechas = estado.rifasDe(san);
          final List<Boleto> faltan = estado.bolsaDe(san);
          final Widget cuerpo = _vista == 0
              ? ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    _proxima(context, san),
                    Grupo(
                      titulo: 'Faltan por cobrar (${faltan.length})',
                      hijos: <Widget>[
                        if (faltan.isEmpty)
                          const Fila(titulo: 'Ya cobraron todos')
                        else
                          for (final Boleto b in faltan)
                            Fila(
                              inicio: AvatarPersona(b.miembro, tam: 32),
                              titulo: _boletoTexto(san, b),
                              marca: b.miembro == Gente.yokasta ? 'Tú' : null,
                            ),
                      ],
                    ),
                    if (hechas.isNotEmpty)
                      Grupo(
                        titulo: 'Ya cobraron',
                        hijos: <Widget>[for (final Rifa r in hechas) _filaCobro(context, san, r)],
                      ),
                  ],
                )
              : _miembros(san, hechas);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  _cabecera(san),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              SelectorSecciones(
                etiquetas: const <String>['Entregas', 'Miembros'],
                actual: _vista,
                alElegir: (int v) => setState(() => _vista = v),
              ),
              Expanded(child: cuerpo),
            ],
          );
        },
      ),
    );
  }

  /// Los miembros del san, con la misma fila que en los otros sanes.
  Widget _miembros(San san, List<Rifa> hechas) {
    String detalle(Miembro m) {
      for (final Rifa r in hechas) {
        if (r.salieron.any((Boleto b) => b.miembro == m)) return 'Cobró el ${fechaCorta(r.fecha)}';
      }
      return 'Falta por cobrar · cobra en ${m.cuenta.banco}';
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Grupo(
          hijos: <Widget>[
            for (final Participacion p in san.participaciones)
              FilaMiembro(miembro: p.miembro, subtitulo: detalle(p.miembro)),
          ],
        ),
      ],
    );
  }

  Widget _proxima(BuildContext context, San san) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final DateTime? fecha = estado.proximaEntrega(san);
    if (fecha == null) {
      return Grupo(hijos: <Widget>[
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.verificado),
          titulo: 'El san terminó: todos cobraron',
          subtitulo: 'Se entregó ${rd(estado.entregadoEnRifas(san))} en total',
        ),
      ]);
    }
    final Set<Miembro> pagaron = estado.pagaronDe(san);
    final int total = san.participaciones.length;
    final int faltanPagar = estado.faltanPorPagar(san);
    final bool listo = estado.listoParaRifar(san);
    final String dia = fechaCorta(fecha);
    return Grupo(
      titulo: 'Próxima entrega · $dia',
      accion: listo
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: context.col.secundarioClaro,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Lista para rifar',
                  style: t.textTheme.labelMedium!.copyWith(color: context.col.sobreSecundarioClaro),
                ),
              ),
            )
          : null,
      hijos: <Widget>[
        SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  faltanPagar == 0
                      ? '${pagaron.length} de $total confirmados'
                      : '${pagaron.length} de $total confirmados · $faltanPagar por confirmar',
                  style: _cifras(t.textTheme.titleMedium!),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final Participacion p in san.participaciones)
                      Semantics(
                        label: '${p.miembro.nombre}, ${pagaron.contains(p.miembro) ? 'pagó' : 'falta'}',
                        child: ExcludeSemantics(
                          child: Opacity(
                            opacity: pagaron.contains(p.miembro) ? 1 : 0.45,
                            child: AvatarPersona(p.miembro, tam: 32),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                FilledButton(
                  onPressed: listo ? () => _rifar(context, san) : null,
                  child: Text(
                    listo
                        ? 'Rifar la entrega del $dia'
                        : (faltanPagar == 1
                            ? 'Falta 1 por confirmar para rifar'
                            : 'Faltan $faltanPagar por confirmar para rifar'),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (faltanPagar > 0)
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pushNamed('/validar', arguments: san),
                    child: const Text('Confirmar pagos'),
                  ),
                TextButton(
                  onPressed: listo ? () => _papelito(context, san) : null,
                  child: const Text('La rifamos con papelito'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _filaCobro(BuildContext context, San san, Rifa r) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final Boleto b = r.salieron.first;
    final int monto = r.salieron.length * san.cobroPorNumero;
    final String nota = r.conPapelito
        ? 'Rifa con papelito, anotada por ${r.anotadaPor!.corto}'
        : 'Rifa con la app · clave ${r.clave}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          AvatarPersona(b.miembro, tam: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${fechaCorta(r.fecha)} · ${r.salieron.map((Boleto x) => x.miembro.corto).join(' y ')} · ${rd(monto)}',
                  style: _cifras(
                    t.textTheme.bodyLarge!,
                    color: c.onSurfaceVariant,
                  ).copyWith(decoration: TextDecoration.lineThrough),
                ),
                const SizedBox(height: 2),
                Text(
                  nota,
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _rifar(BuildContext context, San san) async {
    final List<Boleto> candidatos = estado.bolsaDe(san);
    final Rifa? r = estado.rifarAhora(san);
    if (r == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      settings: const RouteSettings(name: '/san/barrio/rifa'),
      builder: (BuildContext c) => HojaRifa(san: san, rifa: r, candidatos: candidatos),
    ));
  }

  Future<void> _papelito(BuildContext context, San san) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => HojaPapelito(san: san),
    );
  }
}

/// La rifa con la app: los nombres se resaltan uno tras otro, cada vez más lento, y paran en el
/// ganador. La animación solo muestra el resultado de [rifarEntrega]; no decide nada.
class HojaRifa extends StatefulWidget {
  const HojaRifa({super.key, required this.san, required this.rifa, required this.candidatos});

  final San san;
  final Rifa rifa;

  /// La bolsa que había antes de rifar.
  final List<Boleto> candidatos;

  @override
  State<HojaRifa> createState() => _EstadoHojaRifa();
}

class _EstadoHojaRifa extends State<HojaRifa> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final List<Boleto> _orden;
  late final int _ganador;
  bool _iniciado = false;

  @override
  void initState() {
    super.initState();
    _orden = List<Boleto>.of(widget.candidatos)
      ..sort((Boleto a, Boleto b) {
        final int c = a.miembro.nombre.compareTo(b.miembro.nombre);
        return c != 0 ? c : a.n.compareTo(b.n);
      });
    _ganador = _orden.indexOf(widget.rifa.salieron.first);
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
    _ctl.addStatusListener((AnimationStatus s) {
      if (s == AnimationStatus.completed && mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctl.value = 1;
    } else {
      _ctl.forward();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  /// Qué nombre está resaltado: da vueltas a la lista y frena hasta parar en el ganador.
  int get _resaltado {
    final int n = _orden.length;
    if (_ctl.isCompleted) return _ganador;
    final int pasos = 3 * n + _ganador;
    final double t = Curves.easeOutCubic.transform(_ctl.value);
    return (t * pasos).floor() % n;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = widget.san;
    final Boleto gano = widget.rifa.salieron.first;
    final int monto = widget.rifa.salieron.length * san.cobroPorNumero;
    final bool alReunir = san.cuandoRifa == CuandoRifa.alReunir;
    return Scaffold(
      appBar: AppBar(
        title: Text('Rifa del ${fechaCorta(widget.rifa.fecha)}'),
        automaticallyImplyLeading: false,
      ),
      body: AnimatedBuilder(
        animation: _ctl,
        builder: (BuildContext context, Widget? _) {
          final bool listo = _ctl.isCompleted;
          final int res = _resaltado;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              if (!listo)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('Rifando entre los que faltan por cobrar…',
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                ),
              for (int i = 0; i < _orden.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: i == res
                          ? (listo ? context.col.primarioClaro : c.secondaryContainer)
                          : c.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: i == res && listo ? context.col.primario : c.outlineVariant,
                        width: i == res && listo ? 2 : 1,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: <Widget>[
                          AvatarPersona(_orden[i].miembro, tam: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _boletoTexto(san, _orden[i]),
                              style: t.textTheme.bodyLarge!.copyWith(
                                fontWeight: i == res ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (i == res && listo)
                            Icon(Icons.check_circle_rounded, color: context.col.primario),
                        ],
                      ),
                    ),
                  ),
                ),
              if (listo) ...<Widget>[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text('Salió ${gano.miembro.nombre}', style: t.textTheme.headlineSmall),
                ),
                const SizedBox(height: 8),
                Text(
                  'Le toca ${rd(monto)}. Les avisamos a todos.',
                  style: _cifras(t.textTheme.bodyLarge!),
                ),
                const SizedBox(height: 12),
                Text(
                  'Clave de la rifa: ${widget.rifa.clave} · quedaban ${widget.candidatos.length}',
                  style: _cifras(t.textTheme.bodyMedium!, color: c.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  'La rifa no se repite: queda en la libreta.',
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                if (alReunir && gano.miembro != san.organizadora)
                  FilledButton(
                    onPressed: () {
                      final Transferencia pago =
                          Transferencia(san.organizadora, gano.miembro, monto);
                      Navigator.of(context).pushReplacementNamed(
                        '/pagar',
                        arguments: ArgumentosEntrega(san, pago, widget.rifa.fecha),
                      );
                    },
                    child: Text(
                      'Entregar ${rd(monto)} a ${gano.miembro.corto}',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  Text(
                    gano.miembro == san.organizadora
                        ? 'Te tocó a ti: no hay nada que entregar.'
                        : 'Cada quien le paga directo a ${gano.miembro.corto}.',
                    style: t.textTheme.bodyMedium,
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Listo'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// La rifa con papelito: se anota quién salió. Queda en la libreta y no se puede cambiar.
class HojaPapelito extends StatefulWidget {
  const HojaPapelito({super.key, required this.san});

  final San san;

  @override
  State<HojaPapelito> createState() => _EstadoHojaPapelito();
}

class _EstadoHojaPapelito extends State<HojaPapelito> {
  final List<Boleto> _elegidos = <Boleto>[];

  /// Cuántos boletos salieron en esa entrega (en «por números», varios).
  int get _cuantos {
    final int quedan = estado.bolsaDe(widget.san).length;
    return widget.san.numerosPorFecha < quedan ? widget.san.numerosPorFecha : quedan;
  }

  void _tocar(Boleto b) {
    setState(() {
      if (_elegidos.contains(b)) {
        _elegidos.remove(b);
      } else if (_cuantos == 1) {
        _elegidos
          ..clear()
          ..add(b);
      } else if (_elegidos.length < _cuantos) {
        _elegidos.add(b);
      }
    });
  }

  Future<void> _anotar() async {
    final List<Boleto> quienes = List<Boleto>.of(_elegidos);
    final String nombres = quienes.map((Boleto b) => b.miembro.corto).join(' y ');
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('¿Anotar a $nombres?'),
        content: const Text('Esto queda en la libreta y no se puede cambiar.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Volver')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Sí, anotar')),
        ],
      ),
    );
    if (si != true || !mounted) return;
    final Rifa? r = estado.anotarPapelito(widget.san, quienes);
    final NavigatorState nav = Navigator.of(context);
    nav.pop();
    if (r != null) avisar(context, 'Quedó anotado: salió $nombres');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final List<Boleto> faltan = estado.bolsaDe(widget.san);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              _cuantos == 1
                  ? '¿Quién salió en el papelito?'
                  : 'Elige los $_cuantos números que salieron',
              style: t.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Grupo(
              margen: EdgeInsets.zero,
              borde: true,
              hijos: <Widget>[
                for (final Boleto b in faltan)
                  Fila(
                    inicio: AvatarPersona(b.miembro, tam: 32),
                    titulo: _boletoTexto(widget.san, b),
                    fin: Icon(
                      _elegidos.contains(b)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: _elegidos.contains(b) ? context.col.secundario : c.outline,
                    ),
                    alTocar: () => _tocar(b),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Esto queda en la libreta y no se puede cambiar.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _elegidos.length == _cuantos ? _anotar : null,
              child: const Text('Anotar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Confirmar los pagos de la próxima entrega: la organizadora recibe y confirma «Me llegó», uno por uno.
class PantallaValidarRifa extends StatelessWidget {
  const PantallaValidarRifa({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirmar pagos'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final Set<Miembro> listos = estado.pagaronDe(san);
          final DateTime? fecha = estado.proximaEntrega(san);
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  fecha == null
                      ? san.nombre
                      : '${san.nombre} · entrega del ${fechaCorta(fecha)} · '
                          '${listos.length} de ${san.participaciones.length} confirmados',
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Todos le pagan a la organizadora. Revisa en tu banco que cada transferencia llegó.',
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              Grupo(
                hijos: <Widget>[
                  for (final Participacion p in san.participaciones)
                    Fila(
                      inicio: AvatarPersona(p.miembro),
                      titulo: p.miembro.nombre,
                      subtitulo: p.miembro == san.organizadora
                          ? '${rd(san.cuotaDe(p.miembro))} · tu propia cuota'
                          : rd(san.cuotaDe(p.miembro)),
                      fin: listos.contains(p.miembro)
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconoMS(IconoMiSan.candado, tam: 16, color: c.onSurfaceVariant),
                                const SizedBox(width: 6),
                                Text('Confirmado', style: t.textTheme.bodyMedium),
                              ],
                            )
                          : FilledButton(
                              onPressed: () {
                                estado.confirmarPagoRifa(san, p.miembro);
                                avisar(context, 'Confirmaste el pago de ${conPunto(p.miembro.corto)}');
                              },
                              child: const Text('Me llegó'),
                            ),
                    ),
                ],
              ),
              if (estado.listoParaRifar(san))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Listo, a rifar'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
