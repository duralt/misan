import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ayudas.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/ayuda.dart';
import '../widgets/barra.dart';
import '../widgets/captura.dart';
import '../widgets/desglose.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/monto.dart';

/// «Confirmar pagos»: una sola pantalla para los tres tipos de san (igual para todos, por
/// números y que se rifa). Lista con miniatura y estado, visor «uno por uno» con el comprobante
/// en grande, marcas provisionales y una hoja final que es la que guarda.
class PantallaValidar extends StatefulWidget {
  const PantallaValidar({super.key, this.san = oficina});

  /// El san cuyos pagos se confirman.
  final San san;

  @override
  State<PantallaValidar> createState() => _EstadoPantallaValidar();
}

String _pagosTexto(int n) => n == 1 ? '1 pago' : '$n pagos';

class _EstadoPantallaValidar extends State<PantallaValidar> {
  /// Marcas provisionales («llegó» / «no llegó») por nombre: valen hasta confirmar al final.
  final Map<String, MarcaPago> _marcas = <String, MarcaPago>{};

  San get _san => widget.san;
  bool get _puede => estado.puedeConfirmar(_san);
  List<PagoRevisable> get _pagos => estado.pagosParaRevisar(_san);

  /// «San de la oficina · cuota del jue 15 dic».
  String get _encabezado {
    final San s = _san;
    if (s.seRifa) {
      final DateTime? f = estado.proximaEntrega(s);
      return f == null ? s.nombre : '${s.nombre} · entrega del ${fechaCorta(f)}';
    }
    if (s.porNumeros) {
      return '${s.nombre} · cuota del ${fechaCorta(s.fechasCobro[s.proximaFecha])}';
    }
    return '${s.nombre} · cuota del ${fechaConDia(s.fechaCuota)}';
  }

  /// Quien recibe, para el aviso de solo lectura.
  String get _quienRecibe {
    final San s = _san;
    if (s.porNumeros) {
      return <String>[for (final Cobro x in s.cobros[s.proximaFecha]) x.miembro.corto].join(' y ');
    }
    return s.turnoProximo.miembro.corto;
  }

  // ---------- Acciones ----------

  Future<void> _abrirVisor(int indice) async {
    final List<PagoRevisable> pagos = <PagoRevisable>[
      for (final PagoRevisable p in _pagos)
        if (!p.propia) p,
    ];
    if (pagos.isEmpty) return;
    final bool? termino = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (BuildContext _) => _VisorPagos(
        san: _san,
        orden: <Miembro>[for (final PagoRevisable p in pagos) p.de],
        inicial: indice.clamp(0, pagos.length - 1),
        marcas: _marcas,
        alCambiar: () {
          if (mounted) setState(() {});
        },
      ),
    ));
    if (!mounted) return;
    setState(() {});
    if (termino == true) await _abrirHoja();
  }

  /// El primer pago por revisar sin marca (o el primero, si no hay).
  void _revisarUnoPorUno() {
    final List<PagoRevisable> pagos = <PagoRevisable>[
      for (final PagoRevisable p in _pagos)
        if (!p.propia) p,
    ];
    int i = pagos.indexWhere((PagoRevisable p) => p.porRevisar && _marcas[p.de.clave] == null);
    if (i < 0) i = 0;
    _abrirVisor(i);
  }

  void _marcarTodos() {
    setState(() {
      for (final PagoRevisable p in _pagos) {
        if (p.porRevisar && _marcas[p.de.clave] == null) {
          _marcas[p.de.clave] = MarcaPago.llego;
        }
      }
    });
  }

  Future<void> _abrirHoja() async {
    final ResumenRevision r = resumenDeRevision(_pagos, _marcas);
    if (r.marcados == 0) return;
    final bool? si = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaConfirmar(resumen: r, san: _san),
    );
    if (si != true || !mounted) return;
    final List<PagoRevisable> pagos = _pagos;
    final List<Miembro> llegaron = <Miembro>[
      for (final PagoRevisable p in pagos)
        if (_marcas[p.de.clave] == MarcaPago.llego) p.de,
    ];
    final List<Miembro> noLlegaron = <Miembro>[
      for (final PagoRevisable p in pagos)
        if (_marcas[p.de.clave] == MarcaPago.noLlego) p.de,
    ];
    estado.confirmarRevision(_san, llegaron: llegaron, noLlegaron: noLlegaron);
    setState(_marcas.clear);
    avisar(
      context,
      llegaron.isNotEmpty
          ? 'Confirmaste ${_pagosTexto(llegaron.length)}.'
          : 'Marcaste ${noLlegaron.length == 1 ? '1 pago' : '${noLlegaron.length} pagos'} como no llegados.',
    );
  }

  /// Con marcas sin confirmar, salir pregunta.
  Future<void> _salir() async {
    final int n = _marcas.length;
    if (n == 0) {
      volver(context, '/inicio');
      return;
    }
    final String? r = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(n == 1
            ? 'Tienes 1 pago marcado sin confirmar.'
            : 'Tienes $n pagos marcados sin confirmar.'),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(ctx).pop('seguir'),
              child: const Text('Seguir aquí')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop('salir'),
              child: const Text('Salir sin confirmar')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop('confirmar'),
              child: const Text('Confirmar ahora')),
        ],
      ),
    );
    if (!mounted) return;
    if (r == 'confirmar') {
      await _abrirHoja();
    } else if (r == 'salir') {
      // Se descartan las marcas y, ya con el PopScope abierto, se sale en el cuadro siguiente.
      setState(_marcas.clear);
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) volver(context, '/inicio');
      });
    }
  }

  // ---------- Piezas ----------

  Widget _avisoLectura(ThemeData t, String quien) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const IconoMS(IconoMiSan.candado, tam: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Solo $quien puede confirmar estos pagos, porque es quien los recibe.',
              style: t.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  /// El estado del renglón, al final: nunca solo en color.
  Widget _estadoRenglon(BuildContext context, PagoRevisable p) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final MarcaPago? m = _marcas[p.de.clave];
    if (p.estado == EstadoRevision.confirmado) {
      return _marcaEstado(t, IconoMS(IconoMiSan.candado, tam: 16, color: c.onSurfaceVariant),
          'Confirmado', c.onSurfaceVariant);
    }
    if (m == MarcaPago.llego) {
      return _marcaEstado(
          t, IconoMS(IconoMiSan.verificado, tam: 16, color: c.secondary), 'Llegó', c.secondary);
    }
    if (m == MarcaPago.noLlego || p.estado == EstadoRevision.noLlego) {
      return _marcaEstado(t, Icon(Icons.error_outline_rounded, size: 16, color: context.col.error),
          'No llegó', context.col.error);
    }
    return Text('Por revisar',
        style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant));
  }

  Widget _marcaEstado(ThemeData t, Widget icono, String texto, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          icono,
          const SizedBox(width: 4),
          Text(texto,
              style: t.textTheme.bodyMedium!.copyWith(color: color, fontWeight: FontWeight.w600)),
        ],
      );

  /// Una cuota de una fecha pasada: se confirma o se marca «No llegó» en SU entrega, al momento.
  Widget _renglonPasado(BuildContext context, PagoRevisable v) {
    final ThemeData t = Theme.of(context);
    final bool noLlego = v.estado == EstadoRevision.noLlego;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Fila(
          inicio: AvatarPersona(v.de),
          titulo: v.de.nombre,
          subtitulo: '${v.etiqueta} · ${_san.dinero(v.monto)}${noLlego ? ' · no llegó' : ''}',
        ),
        Padding(
          padding: const EdgeInsets.only(left: 56),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              TextButton(
                onPressed: () => estado.confirmarRevision(_san,
                    llegaron: <Miembro>[v.de], noLlegaron: const <Miembro>[], entrega: v.entrega),
                child: const Text('Confirmar'),
              ),
              if (!noLlego)
                TextButton(
                  onPressed: () => estado.confirmarRevision(_san,
                      llegaron: const <Miembro>[], noLlegaron: <Miembro>[v.de], entrega: v.entrega),
                  child: Text('No llegó', style: t.textTheme.labelLarge),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _renglon(BuildContext context, PagoRevisable p, int indice) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    if (p.propia) {
      return Fila(
        inicio: AvatarPersona(p.de),
        titulo: p.de.nombre,
        subtitulo: '${_san.dinero(p.monto)} · tu propia cuota',
      );
    }
    return Fila(
      inicio: AvatarPersona(p.de),
      titulo: p.de.nombre,
      subtitulo: p.pidioOtro ? '${_san.dinero(p.monto)} · pediste otro comprobante' : _san.dinero(p.monto),
      fin: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (p.tieneComprobante)
            const MiniaturaCaptura(ancho: 28, alto: 36)
          else
            Text('Sin comprobante',
                style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 4),
          _estadoRenglon(context, p),
        ],
      ),
      alTocar: () => _abrirVisor(indice),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return PopScope(
      canPop: _marcas.isEmpty,
      onPopInvokedWithResult: (bool salio, Object? _) {
        if (!salio) _salir();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Confirmar pagos'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Volver',
            onPressed: _salir,
          ),
        ),
        body: ListenableBuilder(
          listenable: estado,
          builder: (BuildContext context, Widget? _) {
            final List<PagoRevisable> pagos = _pagos;
            final Widget cabeza = Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(_encabezado,
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
            );
            final List<PagoRevisable> viejos = estado.pagosAtrasadosParaRevisar(_san);
            final Widget deFechasPasadas = viejos.isEmpty
                ? const SizedBox.shrink()
                : Grupo(
                    titulo: 'De fechas pasadas',
                    hijos: <Widget>[for (final PagoRevisable v in viejos) _renglonPasado(context, v)],
                  );
            if (!_puede && viejos.isEmpty) {
              return ListView(children: <Widget>[cabeza, _avisoLectura(t, _quienRecibe)]);
            }
            if (!_puede || pagos.where((PagoRevisable p) => !p.propia).isEmpty) {
              if (viejos.isNotEmpty) {
                return ListView(children: <Widget>[cabeza, deFechasPasadas]);
              }
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text('No tienes pagos por confirmar.',
                          textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
                      const SizedBox(height: 4),
                      Text('Cuando alguien te envíe su cuota, aparece aquí.',
                          textAlign: TextAlign.center,
                          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              );
            }
            final ResumenRevision r = resumenDeRevision(pagos, _marcas);
            // En un san «igual» el total de arriba es lo que de verdad te llega: tu turno menos
            // tu propia cuota. En los otros, la suma de los pagos de la lista.
            final DesgloseCobro? desglose =
                !_san.porNumeros && !_san.seRifa && _san.proximo == _san.tuNumero
                    ? desgloseTuyo(_san)
                    : null;
            final AvanceDeCobro? avance = estado.avanceDe(_san);
            int i = 0;
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                cabeza,
                deFechasPasadas,
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                        desglose != null
                            ? 'Te deben llegar ${_san.dinero(desglose.neto)} en ${_pagosTexto(pagadoresDe(_san))}.'
                            : 'Te deben llegar ${_san.dinero(r.monto)} en ${_pagosTexto(r.pagos)}.',
                        style: t.textTheme.titleMedium),
                  ),
                ),
                if (avance != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(avance.texto,
                          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                    ),
                  ),
                if (desglose != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: TextButton(
                        onPressed: () => mostrarDesglose(context, desglose,
                            titulo: 'Las cuentas de tu turno'),
                        child: Text(
                            'Ver las cuentas: ${_san.dinero(desglose.turno)} menos tu cuota${desglose.ganancia > 0 ? ' y la ganancia de quien organiza' : ''}'),
                      ),
                    ),
                  ),
                if (r.confirmados + r.marcados > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Text(
                      'Ya confirmaste ${r.confirmados} · marcaste ${r.marcados} · faltan ${r.sinRevisar} por revisar',
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      FilledButton(
                        onPressed: r.sinRevisar > 0 ? _revisarUnoPorUno : null,
                        child: const Text('Revisar uno por uno'),
                      ),
                      TextButton(
                        onPressed: r.sinRevisar > 0 ? _marcarTodos : null,
                        child: const Text('Marcar todos como llegados'),
                      ),
                    ],
                  ),
                ),
                Grupo(
                  hijos: <Widget>[
                    for (final PagoRevisable p in pagos)
                      _renglon(context, p, p.propia ? 0 : i++),
                  ],
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: !_puede
            ? null
            : ListenableBuilder(
                listenable: estado,
                builder: (BuildContext context, Widget? _) => _barraInferior(context),
              ),
      ),
    );
  }

  Widget _barraInferior(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<PagoRevisable> pagos = _pagos;
    if (pagos.where((PagoRevisable p) => !p.propia).isEmpty) return const SizedBox.shrink();
    final ResumenRevision r = resumenDeRevision(pagos, _marcas);
    final bool terminado = r.marcados == 0 && r.sinRevisar == 0;
    if (terminado) {
      final bool rifar = _san.seRifa && estado.listoParaRifar(_san);
      return BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(rifar ? 'Listo, a rifar' : 'Listo'),
            ),
          ),
        ],
      );
    }
    return Material(
      color: t.colorScheme.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(
            border: Border(top: BorderSide(color: t.colorScheme.outlineVariant))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (r.sinRevisar > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      r.sinRevisar == 1
                          ? 'Falta 1 por revisar.'
                          : 'Faltan ${r.sinRevisar} por revisar.',
                      style: t.textTheme.bodyMedium!
                          .copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ),
                FilledButton(
                  onPressed: r.marcados > 0 ? _abrirHoja : null,
                  child: Text('Confirmar (${r.marcados})'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La hoja final: «¿Confirmar estos pagos?». Es la que guarda.
class _HojaConfirmar extends StatelessWidget {
  const _HojaConfirmar({required this.resumen, required this.san});

  final ResumenRevision resumen;
  final San san;

  String get _noLlegaron {
    final List<String> n = resumen.nombresNoLlegaron;
    final String cuantos = '${resumen.noLlegaron}';
    final String lista = n.length <= 3
        ? n.join(', ')
        : '${n.take(3).join(', ')} … y ${n.length - 3} más';
    return resumen.noLlegaron == 1
        ? '$cuantos que no te llegó: $lista'
        : '$cuantos que no te llegaron: $lista';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ResumenRevision r = resumen;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
                header: true,
                child: Text('¿Confirmar estos pagos?', style: t.textTheme.titleLarge)),
            const SizedBox(height: 12),
            if (r.llegaron > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${r.llegaron} ${r.llegaron == 1 ? 'pago que te llegó' : 'pagos que te llegaron'} · ${san.dinero(r.llegaronMonto)}',
                  style: t.textTheme.bodyLarge,
                ),
              ),
            if (r.noLlegaron > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_noLlegaron, style: t.textTheme.bodyLarge),
              ),
            if (r.sinRevisar > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${r.sinRevisar} sin revisar: se quedan pendientes.',
                    style: t.textTheme.bodyLarge),
              ),
            Text('Le avisamos a cada persona. Después no se puede cambiar.',
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Sí, confirmar')),
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Seguir revisando')),
          ],
        ),
      ),
    );
  }
}

/// El visor «uno por uno»: pantalla completa con el comprobante en grande.
class _VisorPagos extends StatefulWidget {
  const _VisorPagos({
    required this.san,
    required this.orden,
    required this.inicial,
    required this.marcas,
    required this.alCambiar,
  });

  final San san;

  /// Quiénes, en el orden de la lista.
  final List<Miembro> orden;
  final int inicial;

  /// Las mismas marcas provisionales de la lista.
  final Map<String, MarcaPago> marcas;
  final VoidCallback alCambiar;

  @override
  State<_VisorPagos> createState() => _EstadoVisorPagos();
}

class _EstadoVisorPagos extends State<_VisorPagos> {
  late final PageController _ctl = PageController(initialPage: widget.inicial);
  late int _i = widget.inicial;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  PagoRevisable _pago(int i) => estado
      .pagosParaRevisar(widget.san)
      .firstWhere((PagoRevisable p) => p.de == widget.orden[i]);

  bool _pendiente(int i) {
    final PagoRevisable p = _pago(i);
    return p.porRevisar && widget.marcas[p.de.clave] == null;
  }

  /// El siguiente por revisar después de [desde] (da la vuelta), o -1.
  int _siguientePendiente(int desde) {
    final int n = widget.orden.length;
    for (int k = 1; k <= n; k++) {
      final int j = (desde + k) % n;
      if (j != desde && _pendiente(j)) return j;
    }
    return -1;
  }

  void _ir(int j) {
    _ctl.animateToPage(j,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  void _marcar(MarcaPago m) {
    final PagoRevisable p = _pago(_i);
    widget.marcas[p.de.clave] = m;
    widget.alCambiar();
    setState(() {});
    final int sig = _siguientePendiente(_i);
    if (sig < 0) {
      Navigator.of(context).pop(true);
    } else {
      _ir(sig);
    }
  }

  void _saltar() {
    final int sig = _siguientePendiente(_i);
    if (sig < 0) {
      Navigator.of(context).pop(false);
    } else {
      _ir(sig);
    }
  }

  void _pedirOtro() {
    final PagoRevisable p = _pago(_i);
    widget.marcas.remove(p.de.clave);
    widget.alCambiar();
    estado.pedirOtroComprobante(widget.san, p.de);
    avisar(context, 'Le avisamos a ${p.de.corto}');
    setState(() {});
  }

  void _copiar(String texto, String aviso) {
    Clipboard.setData(ClipboardData(text: texto));
    avisar(context, aviso);
  }

  Widget _pagina(BuildContext context, int i) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final PagoRevisable p = _pago(i);
    final MarcaPago? m = widget.marcas[p.de.clave];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: <Widget>[
        if (p.repetido)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.col.pendienteFondo,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                IconoMS(IconoMiSan.verificado, tam: 20, color: context.col.pendiente),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Este comprobante ya se usó en otro pago${p.usadaEn.isEmpty ? '' : ' (cuota del ${p.usadaEn})'}. Revisa bien en tu banco antes de confirmar.',
                    style: t.textTheme.bodyMedium!.copyWith(color: context.col.pendiente),
                  ),
                ),
              ],
            ),
          ),
        if (p.tieneComprobante)
          InteractiveViewer(
            maxScale: 4,
            child: TarjetaComprobante(
              monto: p.monto,
              moneda: widget.san.moneda,
              cuentaDestino: estado.cuenta.enmascarada,
              referencia: p.referencia.replaceFirst('Ref. ', ''),
              cuando: p.cuando,
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${p.de.nombre} no subió comprobante. Busca en tu banco una transferencia de ${widget.san.dinero(p.monto)}.',
              style: t.textTheme.bodyLarge,
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            AvatarPersona(p.de),
            const SizedBox(width: 12),
            Expanded(child: Text(p.de.nombre, style: t.textTheme.titleLarge)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            MontoRD(p.monto, moneda: widget.san.moneda, tam: 32),
            const Spacer(),
            TextButton(
                onPressed: () => _copiar('${p.monto}', 'Monto copiado'),
                child: const Text('Copiar')),
          ],
        ),
        Text('Enviado el ${p.cuando}',
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
        Row(
          children: <Widget>[
            Text(p.referencia, style: t.textTheme.bodyLarge),
            const Spacer(),
            TextButton(
                onPressed: () => _copiar(p.referencia.replaceFirst('Ref. ', ''), 'Referencia copiada'),
                child: const Text('Copiar')),
          ],
        ),
        if (p.estado == EstadoRevision.confirmado)
          Row(
            children: <Widget>[
              IconoMS(IconoMiSan.candado, tam: 16, color: c.onSurfaceVariant),
              const SizedBox(width: 6),
              Text('Confirmado', style: t.textTheme.bodyMedium),
            ],
          )
        else if (m == MarcaPago.llego)
          Text('Marcado: llegó',
              style: t.textTheme.bodyMedium!.copyWith(color: c.secondary, fontWeight: FontWeight.w600))
        else if (m == MarcaPago.noLlego || p.estado == EstadoRevision.noLlego)
          Text('Marcado: no llegó',
              style: t.textTheme.bodyMedium!
                  .copyWith(color: context.col.error, fontWeight: FontWeight.w600)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final int n = widget.orden.length;
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final PagoRevisable actual = _pago(_i);
        final bool confirmado = actual.estado == EstadoRevision.confirmado;
        return Scaffold(
          appBar: AppBar(
            title: Text('${_i + 1} de $n'),
            leading: IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Volver a la lista',
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
          body: PageView.builder(
            controller: _ctl,
            itemCount: n,
            onPageChanged: (int j) => setState(() => _i = j),
            itemBuilder: (BuildContext context, int j) => _pagina(context, j),
          ),
          bottomNavigationBar: Material(
            color: t.colorScheme.surfaceContainerLow,
            child: DecoratedBox(
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: t.colorScheme.outlineVariant))),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (!confirmado)
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _marcar(MarcaPago.noLlego),
                                child: const Text('No me llegó'),
                              ),
                            ),
                            const BotonAyuda(Ayudas.noMeLlego),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: () => _marcar(MarcaPago.llego),
                                child: const Text('Me llegó'),
                              ),
                            ),
                          ],
                        ),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        children: <Widget>[
                          TextButton.icon(
                            onPressed: _i > 0 ? () => _ir(_i - 1) : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                            label: const Text('Anterior'),
                          ),
                          if (!confirmado) ...<Widget>[
                            TextButton(onPressed: _saltar, child: const Text('Saltar')),
                            TextButton(
                                onPressed: _pedirOtro,
                                child: const Text('Pedir otro comprobante')),
                            const BotonAyuda(Ayudas.pedirOtroComprobante),
                          ],
                          TextButton(
                            onPressed: _i < n - 1 ? () => _ir(_i + 1) : null,
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text('Siguiente'),
                                Icon(Icons.chevron_right_rounded),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
