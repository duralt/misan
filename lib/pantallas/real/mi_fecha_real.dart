import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/acciones_reales.dart';
import '../../real/cambios_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iniciales.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import 'cambios_real.dart';
import 'pagos_real.dart' show fechaIdReal;

/// «3 números», «1 número», «medio número».
String _cuantos(int unidades, int escala) => cantidadTexto(unidades, escala);

/// «Tu fecha de cobro» (/mi-fecha/<san>, maquetas 7 y 8): lo que salió en la rifa y con quién se puede cambiar.
class PantallaMiFechaReal extends StatefulWidget {
  const PantallaMiFechaReal({super.key, required this.sanId});

  final String sanId;

  @override
  State<PantallaMiFechaReal> createState() => _EstadoMiFecha();
}

class _EstadoMiFecha extends State<PantallaMiFechaReal> {
  bool _cargando = true;
  String? _error;
  MiSorteo? _sorteo;
  List<TurnoParaCambiar> _turnos = const <TurnoParaCambiar>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leer());
  }

  /// Los cobros que cuentan: los que todavía no llegan; si ya pasaron todos, los míos.
  List<int> _misCobros(San san) {
    final List<int> porVenir = misTurnosPorVenir(san);
    if (porVenir.isNotEmpty) return porVenir;
    return <int>[
      for (int i = 0; i < san.fechasCobro.length && i < san.cobros.length; i++)
        if (san.cobros[i].any((Cobro c) => c.miembro == yo)) i,
    ];
  }

  int _misUnidadesEn(San san, int indice) =>
      san.cobros[indice].where((Cobro c) => c.miembro == yo).fold(0, (int a, Cobro c) => a + c.numeros);

  Future<void> _leer() async {
    if (!mounted) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      // Se lee otra vez: el aviso llega con la rifa recién hecha.
      await sanesReales.cargar();
      final MiSorteo? sorteo = await miSorteoReal(widget.sanId);
      await cambiosReales.cargarSan(widget.sanId);
      final San? san = sanPorId(widget.sanId);
      List<TurnoParaCambiar> turnos = const <TurnoParaCambiar>[];
      if (san != null) {
        final List<int> porVenir = misTurnosPorVenir(san);
        final String? mia = porVenir.isEmpty ? null : fechaIdReal(san.id, porVenir.first);
        if (mia != null) turnos = await turnosParaCambiarReal(mia);
      }
      if (!mounted) return;
      setState(() {
        _sorteo = sorteo;
        _turnos = turnos;
        _cargando = false;
      });
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  /// El nombre completo de quien ofrece el turno (el servidor manda el corto).
  String _nombreDe(TurnoParaCambiar x) {
    final String n = sanesReales.libro.nombreDe(x.miembroId).trim();
    return n.isEmpty ? x.nombre : n;
  }

  String get _organiza {
    final String? fila = sanesReales.libro.filaOrganiza(widget.sanId);
    final String n = fila == null ? '' : sanesReales.libro.nombreDe(fila).trim();
    return n.isEmpty ? tr('quien organiza') : n;
  }

  Future<void> _pedir(San san, int indice, TurnoParaCambiar b) async {
    final String? enviado = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaPedir(
        san: san,
        indice: indice,
        turno: b,
        nombre: _nombreDe(b),
        unidades: _misUnidadesEn(san, indice),
        organiza: _organiza,
      ),
    );
    if (enviado == null || !mounted) return;
    avisar(context, conPunto(tr('Listo: le avisamos a {enviado}', {'enviado': enviado})));
    await _leer();
  }

  Widget _tarjeta(BuildContext context, San san, List<int> mios) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final List<DateTime> fechas = <DateTime>[for (final int i in mios) san.fechasCobro[i]];
    final int unidades = mios.fold(0, (int a, int i) => a + _misUnidadesEn(san, i));
    final List<String> textos = <String>[for (final DateTime f in fechas) tr('el {diaDelMesLargo}', {'diaDelMesLargo': diaDelMesLargo(f)})];
    final String cuando =
        textos.length == 1 ? textos.first : tr('{textos} y {textos2}', {'textos': textos.sublist(0, textos.length - 1).join(', '), 'textos2': textos.last});
    final String por = unidades == san.escala
        ? tr('tu número')
        : (unidades < san.escala ? tr('tu medio número') : tr('tus {cuantos}', {'cuantos': _cuantos(unidades, san.escala)}));
    final String dia = fechas.length == 1 ? tr('Ese día') : tr('Esos días');
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: k.bandaDe, borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(tr('Ya se hizo la rifa'), style: t.textTheme.bodyMedium!.copyWith(color: k.sobreBandaSuave)),
            const SizedBox(height: 6),
            Text(tr('Te toca {cuando}', {'cuando': cuando}), style: estiloTitulo(30, altura: 1.15, color: k.sobreBanda)),
            const SizedBox(height: 8),
            Text(tr('{dia} cobras {dinero} por {por}.', {'dia': dia, 'dinero': san.dinero(san.cobroDeUnidades(unidades)), 'por': por}),
                style: t.textTheme.bodyLarge!.copyWith(color: k.sobreBandaSuave)),
          ],
        ),
      ),
    );
  }

  /// Qué pasó con la fecha que pedí; nulo si no pedí.
  Widget? _loPedido(BuildContext context, San san) {
    final MiSorteo? s = _sorteo;
    final DateTime? d = s?.fechaPedida(san.fechasCobro);
    if (s == null || d == null) return null;
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final String la = s.pidieron == 1 ? tr('la pidió 1 persona') : tr('la pidieron {pidieron} personas', {'pidieron': s.pidieron});
    // Tras un cambio de turno esa fecha ya no es la mía: se dice qué pedí, sin decir que me tocó.
    final bool sigueMia = _misCobros(san).any((int i) => DateUtils.isSameDay(san.fechasCobro[i], d));
    final String cabian = s.cabian == 1 ? tr('cabía 1') : tr('cabían {cabian}', {'cabian': s.cabian});
    final String cuantas = tr('L{la} y {cabian}', {'la': la.substring(1), 'cabian': cabian});
    final String resto = !s.salio
        ? tr('. {cuantas}: se sorteó y no saliste.', {'cuantas': cuantas})
        : !sigueMia
            ? (s.pidieron > s.cabian ? '. $cuantas.' : '.')
            : s.pidieron > s.cabian
                ? tr(' y saliste: {la} y {cabian}.', {'la': la, 'cabian': cabian})
                : tr(' y te tocó.');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(k.primarioClaro.withValues(alpha: 0.5), k.tarjeta),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.borde),
      ),
      child: Text.rich(
        TextSpan(children: <InlineSpan>[
          TextSpan(text: tr('Pediste el ')),
          TextSpan(text: diaDelMesLargo(d), style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: resto),
        ]),
        style: t.textTheme.bodyLarge,
      ),
    );
  }

  /// «¿Prefieres otra fecha?»: con quién se puede cambiar.
  List<Widget> _otraFecha(BuildContext context, San san, int indice) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave);
    final int unidades = _misUnidadesEn(san, indice);
    final String cuantos = _cuantos(unidades, san.escala);
    final CambioReal? pendiente = cambiosReales
        .de(san.id)
        .where((CambioReal c) => c.puedoCancelar && c.miPapel == 'pido')
        .firstOrNull;
    final bool letraGrande = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return <Widget>[
      const SizedBox(height: 24),
      Semantics(header: true, child: Text(tr('¿Prefieres otra fecha?'), style: t.textTheme.titleLarge)),
      const SizedBox(height: 6),
      if (_turnos.isEmpty)
        Text(
          pendiente == null
              ? tr('Nadie más lleva {cuantos}: no hay con quién cambiar.', {'cuantos': cuantos})
              : tr('Ya pediste cambiar con {conNombre}. Míralo en «Cambios de turno», en el san.', {'conNombre': pendiente.conNombre}),
          style: suave,
        )
      else ...<Widget>[
        Text(tr('Puedes cambiar con quienes llevan {cuantos}, igual que tú.', {'cuantos': cuantos}), style: suave),
        const SizedBox(height: 12),
        Grupo(
          margen: EdgeInsets.zero,
          borde: true,
          sangria: 0,
          hijos: <Widget>[
            for (final TurnoParaCambiar x in _turnos)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Row(
                  children: <Widget>[
                    Iniciales(inicialesDe(_nombreDe(x)), tam: 36),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(_nombreDe(x), style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                          if (x.fecha != null)
                            Text.rich(
                              TextSpan(children: <InlineSpan>[
                                TextSpan(text: tr('Cobra el ')),
                                TextSpan(
                                    text: diaDelMesLargo(x.fecha!),
                                    style: TextStyle(fontWeight: FontWeight.w700, color: k.tinta)),
                              ]),
                              style: suave,
                            ),
                          // Con la letra muy grande el botón no cabe al lado: va debajo.
                          if (letraGrande) _botonPedir(san, indice, x),
                        ],
                      ),
                    ),
                    if (!letraGrande) ...<Widget>[const SizedBox(width: 6), _botonPedir(san, indice, x)],
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // Mientras el san se arma no hay «Cambiar mi turno»: se vuelve a esta pantalla desde el san.
        Text(
          tr('La otra persona tiene que aceptar y después lo aprueba quien organiza. '
          '{v1}', {'v1': sanesReales.estadoDe[san.id] == 'formando' ? tr('Puedes pedirlo más tarde: entra al san y toca «Tu fecha de cobro».') : tr('Puedes pedirlo más tarde en «Cambiar mi turno».')}),
          style: suave,
        ),
      ],
    ];
  }

  /// Angosto (maqueta 7): la fecha de al lado tiene que caber en un renglón.
  Widget _botonPedir(San san, int indice, TurnoParaCambiar x) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 14),
        ),
        onPressed: () => _pedir(san, indice, x),
        child: Text(tr('Pedir cambio')),
      );

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final San? san = sanPorId(widget.sanId);
    final List<int> mios = san == null ? const <int>[] : _misCobros(san);
    final List<int> porVenir = san == null ? const <int>[] : misTurnosPorVenir(san);
    final List<Widget> hijos;
    if (_cargando) {
      hijos = <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
        ),
      ];
    } else if (_error != null) {
      hijos = <Widget>[
        ErrorConIcono(_error!),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _leer, child: Text(tr('Reintentar')))),
      ];
    } else if (san == null) {
      hijos = <Widget>[Text(tr('No encontramos este san.'), style: t.textTheme.bodyLarge)];
    } else if (mios.isEmpty) {
      hijos = <Widget>[Text(tr('Todavía no tienes fecha en este san.'), style: t.textTheme.bodyLarge)];
    } else {
      final Widget? pedido = _loPedido(context, san);
      hijos = <Widget>[
        _tarjeta(context, san, mios),
        if (pedido != null) ...<Widget>[const SizedBox(height: 12), pedido],
        if (porVenir.isNotEmpty) ..._otraFecha(context, san, porVenir.first),
      ];
    }
    final bool listo = !_cargando && _error == null && san != null && mios.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: BotonVolver('/san/${widget.sanId}'),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(tr('Tu fecha de cobro')),
            if (san != null)
              Text(san.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.labelSmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: hijos),
      bottomNavigationBar: listo
          ? BarraInferior(hijos: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: () => volver(context, '/san/${widget.sanId}'),
                  child: Text(tr('Me quedo con el {diaDelMesLargo}', {'diaDelMesLargo': diaDelMesLargo(san.fechasCobro[mios.first])}),
                      textAlign: TextAlign.center),
                ),
              ),
            ])
          : null,
    );
  }
}

/// «¿Pedirle el cambio a Marta Reyes?». Se cierra con el nombre de a quién se le avisó.
class _HojaPedir extends StatefulWidget {
  const _HojaPedir({
    required this.san,
    required this.indice,
    required this.turno,
    required this.nombre,
    required this.unidades,
    required this.organiza,
  });

  final San san;
  final int indice;
  final TurnoParaCambiar turno;
  final String nombre;
  final int unidades;
  final String organiza;

  @override
  State<_HojaPedir> createState() => _EstadoHojaPedir();
}

class _EstadoHojaPedir extends State<_HojaPedir> {
  String? _error;

  String get _clave => 'pedir-cambio-${widget.san.id}';

  Future<void> _pedir() async {
    final String? mia = fechaIdReal(widget.san.id, widget.indice);
    if (mia == null) return;
    await unaVez(_clave, () async {
      try {
        await pedirCambioReal(widget.san.id, mia, widget.turno.miembroId, widget.turno.fechaId);
        if (mounted) cerrarUnaVez(context, widget.turno.nombre);
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
      }
    });
  }

  Widget _caja(BuildContext context, String titulo, DateTime antes, DateTime despues) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: k.superficie,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: k.borde),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(titulo, style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w600, color: k.tintaSuave)),
            const SizedBox(height: 6),
            Text(diaDelMesLargo(antes),
                style: t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave, decoration: TextDecoration.lineThrough)),
            Text(diaDelMesLargo(despues), style: estiloTitulo(19, color: k.tinta)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final San san = widget.san;
    final DateTime mia = san.fechasCobro[widget.indice];
    final DateTime suya = widget.turno.fecha ?? mia;
    final String corto = widget.nombre.trim().split(' ').first;
    final bool letraGrande = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave);
    final Widget yoCobraria = _caja(context, tr('Tú cobrarías el'), mia, suya);
    final Widget otroCobraria = _caja(context, tr('{corto} cobraría el', {'corto': corto}), suya, mia);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Semantics(
              header: true, child: Text(tr('¿Pedirle el cambio a {nombre}?', {'nombre': widget.nombre}), style: t.textTheme.titleLarge)),
          const SizedBox(height: 16),
          if (letraGrande) ...<Widget>[
            yoCobraria,
            const SizedBox(height: 8),
            otroCobraria,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: yoCobraria),
                const SizedBox(width: 12),
                Expanded(child: otroCobraria),
              ],
            ),
          const SizedBox(height: 12),
          Text(
            tr('Los dos llevan {cuantos} y cobran '
            '{dinero}: las dos fechas siguen cuadradas.', {'cuantos': _cuantos(widget.unidades, san.escala), 'dinero': san.dinero(san.cobroDeUnidades(widget.unidades))}),
            style: suave,
          ),
          const SizedBox(height: 8),
          Text(explicacionDeCambio(san.id, widget.turno, otro: corto, organiza: widget.organiza), style: suave),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            ErrorConIcono(_error!),
          ],
          const SizedBox(height: 16),
          MientrasUnaVez(
            clave: _clave,
            builder: (BuildContext _, bool ocupado) =>
                FilledButton(onPressed: ocupado ? null : _pedir, child: Text(tr('Pedir el cambio'))),
          ),
          const SizedBox(height: 4),
          TextButton(onPressed: () => cerrarUnaVez(context), child: Text(tr('Ahora no'))),
        ],
      ),
    );
  }
}
