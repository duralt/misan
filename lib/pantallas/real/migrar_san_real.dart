import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../real/acciones_reales.dart';
import '../../real/pagos_reales.dart' show CuotaReal;
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/cerrar_hoja.dart' show cerrarUnaVez;
import '../../widgets/grupo.dart';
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

/// «Migrar un san» (0.40.0): los dos pasos que se abren al tocar «Empezar el san» en un san que ya empezó en
/// libreta, Excel o WhatsApp. Nada se guarda hasta «Migrar san»: se llama UNA vez a `migrar_san`.
class PantallaMigrarSan extends StatefulWidget {
  const PantallaMigrarSan({super.key, required this.san});

  final San san;

  @override
  State<PantallaMigrarSan> createState() => _EstadoPantallaMigrarSan();
}

class _EstadoPantallaMigrarSan extends State<PantallaMigrarSan> {
  /// 0 = «¿Hasta dónde va tu san?», 1 = «¿Alguien quedó debiendo?».
  int _paso = 0;

  /// La última entrega que ya se hizo (su número, de 1 a N); nulo hasta que se toca una.
  int? _hasta;
  bool _hayDeudas = false;

  /// Cuántas cuotas de antes debe cada persona (por su id de Miembro).
  final Map<String, int> _deben = <String, int>{};
  bool _migrando = false;
  String? _error;

  San get _san => widget.san;

  List<DateTime> get _fechas => _san.fechasCobro;

  DateTime get _hoy => hoy;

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

  String _nombres(int i) {
    final List<List<Cobro>> cobros = _san.cobros;
    if (i >= cobros.length) return '';
    return cobros[i].map((Cobro c) => c.miembro.corto).join(' y ');
  }

  void _atras() {
    if (_paso == 1) {
      setState(() {
        _paso = 0;
        _error = null;
      });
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
  }

  int _debe(Miembro m) => _deben[m.id] ?? 0;

  Future<void> _migrar() async {
    final int? hasta = _hasta;
    if (hasta == null || _migrando) return;
    final List<({String miembroId, int cuotas})> deben = <({String miembroId, int cuotas})>[];
    if (_hayDeudas) {
      // Las mismas personas y números que pintan los contadores; sin descartar a nadie en silencio.
      for (final Participacion p in _san.participaciones) {
        final int n = _debe(p.miembro).clamp(0, topeDeCuotasDeAntes(_san, p.miembro, hasta)).toInt();
        if (n <= 0) continue;
        final String? fila = sanesReales.filaDeMiembro(_san.id, p.miembro);
        if (fila == null) {
          setState(() => _error = 'No pude identificar a ${p.miembro.corto} en este san. No se migró nada; vuelve a abrir el san e inténtalo otra vez.');
          return;
        }
        deben.add((miembroId: fila, cuotas: n));
      }
    }
    setState(() {
      _migrando = true;
      _error = null;
    });
    try {
      await migrarSan(_san.id, hasta, deben);
      if (!mounted) return;
      avisar(context, 'Listo: tu san ya está en MiSan.');
      cerrarUnaVez(context);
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
      canPop: _paso == 0,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _atras();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Migrar un san'),
          leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), tooltip: 'Volver', onPressed: _atras),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: _paso == 0 ? _cuerpoHasta(t) : _cuerpoDeudas(t),
        ),
        bottomNavigationBar: _paso == 0 ? _barraSeguir(t) : _barraMigrar(t),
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
      const CabezaRegistro(
        paso: 1,
        total: 2,
        progreso: false,
        titulo: '¿Hasta dónde va tu san?',
        detalle: 'Toca la última entrega que ya se hizo.',
      ),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          for (int i = 0; i < cuantas; i++) _filaDeFecha(t, i),
          if (cuantas < fechas.length)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Text(
                'y ${fechas.length - cuantas} ${fechas.length - cuantas == 1 ? 'fecha más' : 'fechas más'}, hasta el ${fechaSinDia(fechas.last)}',
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              ),
            ),
        ],
      ),
      if (hasta != null && hasta < fechas.length)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text.rich(
            TextSpan(
              style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant),
              children: <InlineSpan>[
                TextSpan(
                  text: 'Van $hasta de ${fechas.length}.',
                  style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text: ' Lo de antes queda como pagado. Desde el ${fechaSinDia(fechas[hasta])}, '
                      'MiSan lleva las cuentas y avisa.',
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
          Flexible(child: Text('Ya cobró', style: t.textTheme.bodyMedium!.copyWith(color: k.tinta))),
        ],
      );
    } else if (hasta != null && n == hasta + 1) {
      estado = Text('Le toca · aquí empieza MiSan',
          style: t.textTheme.bodyMedium!.copyWith(color: c.primary, fontWeight: FontWeight.w600));
    } else {
      estado = Text('Le toca', style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant));
    }
    return Semantics(
      button: true,
      selected: elegida,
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
    );
  }

  Widget _barraSeguir(ThemeData t) {
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: FilledButton(
            onPressed: _hasta == null ? null : () => setState(() => _paso = 1),
            child: const Text('Seguir'),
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
      const CabezaRegistro(
        paso: 2,
        total: 2,
        progreso: false,
        titulo: '¿Alguien quedó debiendo?',
        detalle: 'Marca quién debe cuotas de antes. Los demás quedan al día.',
      ),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _OpcionDeuda(
                texto: 'No, todos están al día',
                elegida: !_hayDeudas,
                alTocar: () => setState(() {
                  _hayDeudas = false;
                  _deben.clear();
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _OpcionDeuda(
                texto: 'Sí, hay quien debe',
                elegida: _hayDeudas,
                alTocar: () => setState(() => _hayDeudas = true),
              ),
            ),
          ],
        ),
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
          child: Text('Esas cuotas quedan como atrasadas en la app.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
        ),
      ],
      if (_error != null)
        Padding(padding: const EdgeInsets.only(top: 16), child: ErrorConIcono(_error!)),
    ];
  }

  Widget _filaDePersona(ThemeData t, Miembro m, int hasta, ColoresMiSan k) {
    final int tope = topeDeCuotasDeAntes(_san, m, hasta);
    final int n = _debe(m).clamp(0, tope).toInt();
    return Fila(
      key: ValueKey<String>('debe-${m.id}'),
      titulo: m.corto,
      subtitulo: n == 0 ? 'Al día' : (n == 1 ? 'Debe 1 cuota' : 'Debe $n cuotas'),
      subtituloColor: n == 0 ? null : k.error,
      fin: PasoContador(
        valor: n,
        minimo: 0,
        maximo: tope,
        alCambiar: (int v) => setState(() => _deben[m.id] = v),
      ),
    );
  }

  Widget _barraMigrar(ThemeData t) {
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: FilledButton(
            onPressed: _migrando ? null : _migrar,
            child: _migrando
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 12),
                      Text('Migrando…'),
                    ],
                  )
                : const Text('Migrar san'),
          ),
        ),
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
    return Semantics(
      button: true,
      selected: elegida,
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
    );
  }
}
