import 'dart:convert';

import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/acciones_reales.dart';
import '../../real/caja_negra.dart' show cajaNegra;
import '../../real/pagos_reales.dart' show CuotaReal;
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/cerrar_hoja.dart' show cerrarUnaVez;
import '../../widgets/grupo.dart';
import '../../widgets/muestra_de_lista.dart' show RondaPequena;
import '../../widgets/registro.dart' show CabezaRegistro, ErrorConIcono;
import '../../widgets/seleccion.dart' show PasoContador;

/// Cuántas cuotas de antes (de las fechas 1 a [hasta]) pudo deber [m]: las fechas de antes en que esa persona
/// pagaba. Si el servidor ya dice lo que debía cada quien (`estado_cuotas`), se cuentan las fechas con `debe` mayor
/// que cero; si no, quien cobra todo lo suyo en una fecha no paga ese día.
int topeDeCuotasDeAntes(San san, Miembro m, int hasta) {
  final String? fila = sanesReales.filaDeMiembro(san.id, m);
  final List<CuotaReal> deSan = <CuotaReal>[
    for (final CuotaReal c in sanesReales.libro.cuotas)
      if (c.sanId == san.id) c,
  ];
  if (fila != null && deSan.isNotEmpty) {
    return deSan.where((CuotaReal c) => c.miembroId == fila && c.n <= hasta && c.debe > 0).length;
  }
  int suyos = 0;
  for (final Participacion p in san.participaciones) {
    if (p.miembro == m) suyos += p.numeros;
  }
  final List<List<Cobro>> cobros = san.cobros;
  int tope = 0;
  for (int i = 0; i < hasta && i < cobros.length; i++) {
    int cobra = 0;
    for (final Cobro c in cobros[i]) {
      if (c.miembro == m) cobra += c.numeros;
    }
    if (cobra > 0 && cobra >= suyos) continue;
    tope++;
  }
  return tope;
}

/// La clave donde se recuerda lo marcado en los pasos de un san (F68): si la app se cierra a la mitad, se sigue donde se iba.
String claveDePasosDeMigrar(String sanId) => 'misan_pasar_san_$sanId';

/// «Pasar un san que ya empezó» (0.40.0, antes «Migrar un san»): los pasos que se abren al tocar «Pasar a MiSan» en un
/// san que ya empezó en libreta, Excel o WhatsApp. Nada se guarda hasta «Pasar mi san»: se llama UNA vez a
/// `migrar_san`, después de una hoja que lo resume y avisa que no se deshace.
class PantallaMigrarSan extends StatefulWidget {
  const PantallaMigrarSan({super.key, required this.san});

  final San san;

  @override
  State<PantallaMigrarSan> createState() => _EstadoPantallaMigrarSan();
}

class _EstadoPantallaMigrarSan extends State<PantallaMigrarSan> {
  /// 0 = «¿Hasta dónde va tu san?», 1 = «¿Alguien quedó debiendo?», 2 = «Listo» (ya se pasó).
  int _paso = 0;

  /// La última entrega que ya se hizo (su número, de 1 a N); nulo hasta que se toca una.
  int? _hasta;
  bool _hayDeudas = false;

  /// Cuántas cuotas de antes debe cada persona (por su id de Miembro).
  final Map<String, int> _deben = <String, int>{};
  bool _migrando = false;
  String? _error;

  /// Lo que se dice en «Listo» (F12): hasta dónde se pasó y quién debe.
  int _hastaHecho = 0;
  List<String> _debenHechos = <String>[];

  San get _san => widget.san;

  List<DateTime> get _fechas => _san.fechasCobro;

  DateTime get _hoy => hoy;

  @override
  void initState() {
    super.initState();
    _recordado();
  }

  /// F68: lo marcado antes de que la app se cerrara (si tiene menos de 24 horas y todavía vale).
  void _recordado() {
    try {
      final String crudo = cajaNegra.almacen.leer(claveDePasosDeMigrar(_san.id)) ?? '';
      if (crudo.isEmpty) return;
      final Object? m = jsonDecode(crudo);
      if (m is! Map<String, Object?>) return;
      final Object? hora = m['hora'];
      if (hora is! int) return;
      final Duration edad = cajaNegra.ahora().difference(DateTime.fromMillisecondsSinceEpoch(hora));
      if (edad.isNegative || edad > const Duration(hours: 24)) return;
      final Object? h = m['hasta'];
      if (h is! int || h < 1 || !_elegible(h - 1)) return;
      _hasta = h;
      _hayDeudas = m['hayDeudas'] == true;
      final Object? d = m['deben'];
      if (d is Map<String, Object?>) {
        for (final MapEntry<String, Object?> e in d.entries) {
          final Object? v = e.value;
          if (v is int && v > 0) _deben[e.key] = v;
        }
      }
      _paso = m['paso'] == 1 ? 1 : 0;
    } catch (_) {
      // Lo guardado no se pudo leer: se empieza en blanco.
      _hasta = null;
      _hayDeudas = false;
      _deben.clear();
      _paso = 0;
    }
  }

  void _recordar() {
    try {
      final int? h = _hasta;
      cajaNegra.almacen.guardar(
        claveDePasosDeMigrar(_san.id),
        h == null
            ? ''
            : jsonEncode(<String, Object?>{
                'hora': cajaNegra.ahora().millisecondsSinceEpoch,
                'hasta': h,
                'hayDeudas': _hayDeudas,
                'deben': _deben,
                'paso': _paso,
              }),
      );
    } catch (_) {
      // Recordarlo es un favor: si no se puede, los pasos siguen igual.
    }
  }

  void _olvidar() {
    try {
      cajaNegra.almacen.guardar(claveDePasosDeMigrar(_san.id), '');
    } catch (_) {}
  }

  /// Se puede elegir como «última entrega hecha» una fecha de hoy o anterior que no sea la última del san.
  bool _elegible(int i) => i < _fechas.length - 1 && !_fechas[i].isAfter(_hoy);

  /// Hasta qué fecha se puede elegir (índice), o -1 si ninguna.
  int get _ultimaElegible {
    int r = -1;
    for (int i = 0; i < _fechas.length; i++) {
      if (_elegible(i)) r = i;
    }
    return r;
  }

  /// «Tú» si es quien organiza (F35); si no, su nombre corto.
  String _nombreDe(Miembro m) => m == yo ? tr('Tú') : m.corto;

  String _nombres(int i) {
    final List<List<Cobro>> cobros = _san.cobros;
    if (i >= cobros.length) return '';
    return cobros[i].map((Cobro c) => c.miembro.corto).join(tr(' y '));
  }

  void _atras() {
    if (_paso == 1) {
      setState(() {
        _paso = 0;
        _error = null;
      });
      _recordar();
    } else {
      cerrarUnaVez(context);
    }
  }

  void _elegir(int i) {
    if (!_elegible(i)) return;
    setState(() {
      _hasta = i + 1;
      // Si se cambia la entrega, lo marcado antes ya no vale (el tope depende de las fechas de antes).
      _deben.clear();
      _hayDeudas = false;
    });
    _recordar();
  }

  int _debe(Miembro m) => _deben[m.id] ?? 0;

  /// Las personas que deben y cuántas cuotas (las mismas que pintan los contadores).
  List<({Miembro miembro, int cuotas})> _quienesDeben(int hasta) => <({Miembro miembro, int cuotas})>[
        if (_hayDeudas)
          for (final Participacion p in _san.participaciones)
            if (_debe(p.miembro).clamp(0, topeDeCuotasDeAntes(_san, p.miembro, hasta)).toInt() > 0)
              (
                miembro: p.miembro,
                cuotas: _debe(p.miembro).clamp(0, topeDeCuotasDeAntes(_san, p.miembro, hasta)).toInt()
              ),
      ];

  String _cuotas(int n) => n == 1 ? tr('1 cuota') : tr('{n} cuotas', {'n': n});

  /// F1: la hoja que resume lo que se va a pasar y avisa que no se deshace. Verdadero si se confirma.
  Future<bool> _confirmar(int hasta, List<({Miembro miembro, int cuotas})> deben) async {
    final List<String> cobraron = <String>[
      for (int i = 0; i < hasta; i++) if (_nombres(i).isNotEmpty) _nombres(i),
    ];
    final bool? si = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        final ThemeData t = Theme.of(ctx);
        final ColorScheme c = t.colorScheme;
        Widget linea(String fuerte, String resto) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text.rich(TextSpan(
                style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant),
                children: <InlineSpan>[
                  TextSpan(text: fuerte, style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700)),
                  if (resto.isNotEmpty) TextSpan(text: ' $resto'),
                ],
              )),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(header: true, child: Text(tr('¿Pasamos tu san así?'), style: t.textTheme.titleLarge)),
                const SizedBox(height: 16),
                linea(tr('Ya cobraron {hasta} de {fechas}:', {'hasta': hasta, 'fechas': _fechas.length}), cobraron.join(', ')),
                if (deben.isEmpty)
                  linea(tr('Nadie debe de antes.'), '')
                else
                  linea(tr('Debe de antes:'),
                      deben.map((({Miembro miembro, int cuotas}) d) => '${_nombreDe(d.miembro)}, ${_cuotas(d.cuotas)}').join('; ')),
                linea(tr('Desde el {fechaCorta}', {'fechaCorta': fechaCorta(_fechas[hasta])}), tr('MiSan lleva las cuentas. A nadie le llega aviso por lo de antes.')),
                linea(tr('Esto no se puede deshacer.'), ''),
                const SizedBox(height: 4),
                FilledButton(onPressed: () => cerrarUnaVez(ctx, true), child: Text(tr('Sí, pasar mi san'))),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => cerrarUnaVez(ctx, false), child: Text(tr('Revisar'))),
              ],
            ),
          ),
        );
      },
    );
    return si == true;
  }

  Future<void> _migrar() async {
    final int? hasta = _hasta;
    if (hasta == null || _migrando) return;
    final List<({String miembroId, int cuotas})> deben = <({String miembroId, int cuotas})>[];
    final List<({Miembro miembro, int cuotas})> quienes = _quienesDeben(hasta);
    for (final ({Miembro miembro, int cuotas}) q in quienes) {
      final String? fila = sanesReales.filaDeMiembro(_san.id, q.miembro);
      if (fila == null) {
        setState(() => _error = tr('No pude identificar a {corto} en este san. No se pasó nada; vuelve a abrir el san e inténtalo otra vez.', {'corto': q.miembro.corto}));
        return;
      }
      deben.add((miembroId: fila, cuotas: q.cuotas));
    }
    setState(() => _error = null);
    // Los nombres se fijan ANTES de pasar el san: al recargarse, «yo» ya no es el mismo objeto y saldría el nombre.
    final List<String> debenDichos = <String>[
      for (final ({Miembro miembro, int cuotas}) q in quienes)
        q.miembro == yo ? tr('Tú debes {cuotas}', {'cuotas': _cuotas(q.cuotas)}) : tr('{corto} debe {cuotas}', {'corto': q.miembro.corto, 'cuotas': _cuotas(q.cuotas)}),
    ];
    if (!await _confirmar(hasta, quienes) || !mounted) return;
    setState(() {
      _migrando = true;
      _error = null;
    });
    try {
      await migrarSan(_san.id, hasta, deben);
      if (!mounted) return;
      _olvidar();
      setState(() {
        _hastaHecho = hasta;
        _debenHechos = debenDichos;
        _paso = 2;
      });
    } on ErrorDeServidor catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _migrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return PopScope(
      canPop: _paso != 1,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _atras();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Pasar tu san a MiSan')),
          leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), tooltip: tr('Volver'), onPressed: _atras),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: _paso == 0 ? _cuerpoHasta(t) : (_paso == 1 ? _cuerpoDeudas(t) : _cuerpoListo(t)),
        ),
        bottomNavigationBar: _paso == 0 ? _barraSeguir(t) : (_paso == 1 ? _barraMigrar(t) : _barraListo(t)),
      ),
    );
  }

  // ---------- Paso 1: ¿Hasta dónde va tu san? ----------

  List<Widget> _cuerpoHasta(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final List<DateTime> fechas = _fechas;
    final int? hasta = _hasta;
    // Se enseñan las fechas que se pueden elegir y la siguiente; el resto se resume en una línea.
    final int cuantas = (_ultimaElegible + 2).clamp(0, fechas.length).toInt();
    return <Widget>[
      CabezaRegistro(
        paso: 1,
        total: 2,
        progreso: false,
        titulo: tr('¿Hasta dónde va tu san?'),
        detalle: tr('Toca la última entrega que ya se hizo.'),
        espacioAbajo: 16,
      ),
      Semantics(
        container: true,
        label: tr('Última entrega que ya se hizo'),
        child: Grupo(
          margen: EdgeInsets.zero,
          hijos: <Widget>[
            for (int i = 0; i < cuantas; i++) _filaDeFecha(t, i),
            if (cuantas < fechas.length)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Text(
                  tr('y {v1} {v2}, hasta el {fechaSinDia}', {'v1': fechas.length - cuantas, 'v2': fechas.length - cuantas == 1 ? tr('fecha más') : tr('fechas más'), 'fechaSinDia': fechaSinDia(fechas.last)}),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
      if (hasta != null && hasta < fechas.length)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text.rich(
            TextSpan(
              style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant),
              children: <InlineSpan>[
                TextSpan(
                  text: tr('Van {hasta} de {fechas}.', {'hasta': hasta, 'fechas': fechas.length}),
                  style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text: tr(' Lo de antes queda como pagado. Desde el {fechaSinDia}, '
                      'MiSan lleva las cuentas y avisa.', {'fechaSinDia': fechaSinDia(fechas[hasta])}),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _filaDeFecha(ThemeData t, int i) {
    final ColorScheme c = t.colorScheme;
    final ColoresMiSan k = context.col;
    final DateTime f = _fechas[i];
    final int n = i + 1;
    final int? hasta = _hasta;
    final bool elegible = _elegible(i);
    final bool elegida = hasta == n;
    final String mes = fechaSinDia(f).split(' ').last;
    final Widget estado;
    if (hasta != null && n <= hasta) {
      estado = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.check_rounded, size: 16, color: k.tinta),
          const SizedBox(width: 4),
          Flexible(child: Text(tr('Ya cobró'), style: t.textTheme.bodyMedium!.copyWith(color: k.tinta))),
        ],
      );
    } else if (hasta != null && n == hasta + 1) {
      estado = Text(tr('Le toca · aquí empieza MiSan'),
          style: t.textTheme.bodyMedium!.copyWith(color: c.primary, fontWeight: FontWeight.w600));
    } else {
      // F34: antes de elegir, «Cobra»: una fecha de antes no «le toca» a nadie.
      estado = Text(tr('Cobra'), style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant));
    }
    // F70: una sola opción entre las fechas (el lector dice «seleccionado», no «botón seleccionado»).
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: elegida,
        enabled: elegible,
        child: InkWell(
          key: ValueKey<String>('fecha-$n'),
          onTap: elegible ? () => _elegir(i) : null,
          child: Container(
            color: elegida ? c.primary.withValues(alpha: 0.14) : null,
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 44,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text('${f.day}', style: t.textTheme.titleLarge),
                      Text(mes, style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(_nombres(i), style: t.textTheme.bodyLarge),
                      const SizedBox(height: 2),
                      estado,
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _Circulo(elegida: elegida, apagada: !elegible),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _barraSeguir(ThemeData t) {
    final bool falta = _hasta == null;
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // F30: el botón apagado dice por qué.
              if (falta)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(tr('Elige una fecha para seguir.'),
                      style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              FilledButton(
                onPressed: falta
                    ? null
                    : () {
                        setState(() => _paso = 1);
                        _recordar();
                      },
                child: Text(tr('Seguir')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- Paso 2: ¿Alguien quedó debiendo? ----------

  List<Widget> _cuerpoDeudas(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final ColoresMiSan k = context.col;
    final int hasta = _hasta ?? 0;
    return <Widget>[
      CabezaRegistro(
        paso: 2,
        total: 2,
        progreso: false,
        titulo: tr('¿Alguien quedó debiendo?'),
        detalle: tr('Marca quién debe cuotas de antes. Los demás quedan al día.'),
        espacioAbajo: 16,
      ),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _OpcionDeuda(
                texto: tr('No, todos están al día'),
                elegida: !_hayDeudas,
                alTocar: () {
                  setState(() {
                    _hayDeudas = false;
                    _deben.clear();
                  });
                  _recordar();
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _OpcionDeuda(
                texto: tr('Sí, hay quien debe'),
                elegida: _hayDeudas,
                alTocar: () {
                  setState(() => _hayDeudas = true);
                  _recordar();
                },
              ),
            ),
          ],
        ),
      ),
      // F10: a nadie le llega un aviso por lo de antes.
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(tr('No le mandamos ningún mensaje a nadie por lo de antes. Tú decides si se lo recuerdas.'),
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
      ),
      if (_hayDeudas) ...<Widget>[
        const SizedBox(height: 16),
        Grupo(
          margen: EdgeInsets.zero,
          hijos: <Widget>[
            for (final Participacion p in _san.participaciones) _filaDePersona(t, p.miembro, hasta, k),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(tr('Esas cuotas quedan como atrasadas en la app.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
        ),
        // F9: a qué fechas se anotan.
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(tr('Se anotan en las fechas más recientes de antes.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
        ),
      ],
    ];
  }

  Widget _filaDePersona(ThemeData t, Miembro m, int hasta, ColoresMiSan k) {
    final int tope = topeDeCuotasDeAntes(_san, m, hasta);
    final int n = _debe(m).clamp(0, tope).toInt();
    final String nombre = _nombreDe(m);
    return Fila(
      key: ValueKey<String>('debe-${m.id}'),
      titulo: nombre,
      subtitulo: n == 0 ? tr('Al día') : (n == 1 ? tr('Debe 1 cuota') : tr('Debe {n} cuotas', {'n': n})),
      subtituloColor: n == 0 ? null : k.error,
      fin: PasoContador(
        valor: n,
        minimo: 0,
        maximo: tope,
        tooltipMenos: tr('Quitar una cuota a {nombre}', {'nombre': nombre}),
        tooltipMas: tr('Agregar una cuota a {nombre}', {'nombre': nombre}),
        alCambiar: (int v) {
          setState(() => _deben[m.id] = v);
          _recordar();
        },
      ),
    );
  }

  Widget _barraMigrar(ThemeData t) {
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // F11: el error de pasar el san sale pegado al botón, donde se ve.
              if (_error != null)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorConIcono(_error!)),
              FilledButton(
                onPressed: _migrando ? null : _migrar,
                child: _migrando
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 12),
                          Text(tr('Pasando…')),
                        ],
                      )
                    : Text(tr('Pasar mi san')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- Listo (F12) ----------

  List<Widget> _cuerpoListo(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final List<DateTime> fechas = _fechas;
    final int hecho = _hastaHecho;
    final bool hayProxima = hecho < fechas.length;
    Widget linea(String texto) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Align(
              alignment: Alignment.centerLeft,
              child: Text(texto, style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant))),
        );
    // La ronda dibuja hasta 12 puestos; con más fechas, lo cobrado se escala en proporción.
    final int puestosRonda = fechas.length < 1 ? 1 : (fechas.length > 12 ? 12 : fechas.length);
    final int llenosRonda = fechas.length > 12 ? (hecho * 12 / fechas.length).round() : hecho.clamp(0, puestosRonda).toInt();
    return <Widget>[
      Semantics(
          header: true,
          child: Text(tr('Listo: tu san ya está en MiSan'),
              style: t.textTheme.titleLarge!.copyWith(fontSize: 32, height: 1.12))),
      const SizedBox(height: 20),
      // El resumen, en una sola tarjeta: la ronda con lo cobrado, y debajo las líneas de siempre.
      Grupo(
        margen: EdgeInsets.zero,
        borde: true,
        hijos: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                RondaPequena(puestos: puestosRonda, llenos: llenosRonda),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(tr('Ya cobraron {hecho} de {fechas}', {'hecho': hecho, 'fechas': fechas.length}),
                          style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600, color: c.onSurface)),
                      Text(tr('Lo de antes quedó anotado.'),
                          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_debenHechos.isEmpty) linea(tr('Nadie debe de antes.')) else for (final String d in _debenHechos) linea(d),
          if (hayProxima) linea(tr('Próxima: {fechaCorta}, cobra {nombres}', {'fechaCorta': fechaCorta(fechas[hecho]), 'nombres': _nombres(hecho)})),
        ],
      ),
    ];
  }

  Widget _barraListo(ThemeData t) {
    return BarraInferior(
      hijos: <Widget>[
        Expanded(child: FilledButton(onPressed: () => cerrarUnaVez(context), child: Text(tr('Ver el san')))),
      ],
    );
  }
}

/// El círculo de elegir de la derecha de cada fecha (lleno si es la elegida, apagado si no se puede elegir).
class _Circulo extends StatelessWidget {
  const _Circulo({required this.elegida, required this.apagada});

  final bool elegida;
  final bool apagada;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: elegida ? c.primary : (apagada ? c.outlineVariant.withValues(alpha: 0.5) : c.outline),
            width: 2,
          ),
        ),
        child: elegida
            ? Center(child: Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: c.primary)))
            : null,
      ),
    );
  }
}

/// Una de las dos opciones de «¿Alguien quedó debiendo?» (maqueta 3): círculo y texto.
class _OpcionDeuda extends StatelessWidget {
  const _OpcionDeuda({required this.texto, required this.elegida, required this.alTocar});

  final String texto;
  final bool elegida;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    // F70: de las dos, solo una (el lector la dice como opción única).
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: elegida,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: alTocar,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: elegida ? c.primary.withValues(alpha: 0.14) : c.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: elegida ? c.primary : c.outlineVariant, width: elegida ? 1.5 : 1),
            ),
            child: Row(
              children: <Widget>[
                _Circulo(elegida: elegida, apagada: false),
                const SizedBox(width: 10),
                Expanded(child: Text(texto, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
