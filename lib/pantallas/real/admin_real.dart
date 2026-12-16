import 'package:flutter/material.dart';

import '../../real/admin_real.dart';
import '../../real/avisos_reales.dart' show cuandoTexto;
import '../../real/opiniones.dart';
import '../../servidor/servidor.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

/// «Administración de MiSan» (ruta `/admin`, solo para quien administra): Personas, Errores de la app y Opiniones; en cada
/// reporte, lo que contó la persona y los botones para marcarlo.
class PantallaReportesAdminReal extends StatefulWidget {
  const PantallaReportesAdminReal({super.key});

  @override
  State<PantallaReportesAdminReal> createState() => _EstadoReportesAdminReal();
}

class _EstadoReportesAdminReal extends State<PantallaReportesAdminReal> {
  static const List<(String, String)> _pestanas = <(String, String)>[
    ('abierto', 'Sin revisar'),
    ('visto', 'Vistos'),
    ('resuelto', 'Resueltos'),
  ];

  /// Las tres secciones: lo que escribe la gente, los errores de la app y las opiniones.
  String _seccion = 'persona';
  bool _conPrueba = false;
  String _estadoReportes = 'abierto';

  /// Lo que se está leyendo: el estado de los reportes o «opiniones».
  String get _estado => _seccion == 'opiniones' ? 'opiniones' : _estadoReportes;
  List<ReporteReal>? _lista;
  List<OpinionDePersona>? _opiniones;
  ResumenOpiniones? _resumen;
  final Set<String> _conDetalle = <String>{};
  String? _error;
  final Set<String> _ocupados = <String>{};

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final String estado = _estado;
    setState(() {
      _lista = null;
      _opiniones = null;
      _error = null;
    });
    if (estado == 'opiniones') {
      try {
        ResumenOpiniones? res;
        try {
          res = await resumenOpinionesReal(conPrueba: _conPrueba);
        } on ErrorDeServidor catch (e) {
          if (e.sesionVencida) rethrow;
        }
        final List<OpinionDePersona> o = await opinionesParaRevisarReal(conPrueba: _conPrueba);
        if (mounted && estado == _estado) {
          setState(() {
            _resumen = res;
            _opiniones = o;
          });
        }
      } on ErrorDeServidor catch (e) {
        if (mounted && estado == _estado && !e.sesionVencida) setState(() => _error = e.mensaje);
      }
      return;
    }
    try {
      final List<ReporteReal> r = await reportesParaRevisar(estado, origen: _seccion, conPrueba: _conPrueba);
      if (mounted && estado == _estado) setState(() => _lista = r);
    } on ErrorDeServidor catch (e) {
      if (mounted && estado == _estado && !e.sesionVencida) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _marcar(ReporteReal r, String nuevo) async {
    if (_ocupados.contains(r.id)) return;
    setState(() => _ocupados.add(r.id));
    try {
      await marcarReporteReal(r.id, nuevo);
      if (!mounted) return;
      setState(() => _lista = <ReporteReal>[for (final ReporteReal x in _lista ?? const <ReporteReal>[]) if (x.id != r.id) x]);
      adminReal.contar();
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupados.remove(r.id));
    }
  }

  String _meta(ReporteReal r) {
    final DateTime? c = r.creado;
    return <String>[
      r.deNombre ?? 'Alguien',
      if (c != null) cuandoTexto(c, DateTime.now()),
      if (r.pantalla != null) 'en ${r.pantalla}',
      if (r.version != null) 'versión ${r.version}',
      if (r.dePrueba) 'Prueba',
    ].join(' · ');
  }

  Widget _tarjeta(BuildContext context, ReporteReal r) {
    final ThemeData t = Theme.of(context);
    final bool ocupado = _ocupados.contains(r.id);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (r.esDeLaApp)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('Error de la app', style: t.textTheme.labelLarge!.copyWith(color: t.colorScheme.error)),
              ),
            Text(r.texto, style: t.textTheme.bodyLarge),
            if (r.detalle != null) ...<Widget>[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() {
                    if (!_conDetalle.remove(r.id)) _conDetalle.add(r.id);
                  }),
                  child: Text(_conDetalle.contains(r.id) ? 'Ocultar detalle' : 'Ver detalle'),
                ),
              ),
              if (_conDetalle.contains(r.id)) SelectableText(r.detalle!, style: t.textTheme.bodySmall),
            ],
            const SizedBox(height: 6),
            Text(_meta(r), style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: <Widget>[
                if (r.estado == 'abierto')
                  OutlinedButton(
                    onPressed: ocupado ? null : () => _marcar(r, 'visto'),
                    child: const Text('Marcar como visto'),
                  ),
                if (r.estado != 'resuelto')
                  FilledButton.tonal(
                    onPressed: ocupado ? null : () => _marcar(r, 'resuelto'),
                    child: const Text('Marcar como resuelto'),
                  ),
                if (r.estado == 'resuelto')
                  OutlinedButton(
                    onPressed: ocupado ? null : () => _marcar(r, 'abierto'),
                    child: const Text('Volver a abrir'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaOpinion(BuildContext context, OpinionDePersona o) {
    final ThemeData t = Theme.of(context);
    final DateTime? c = o.creado;
    final String? momento = textoDeMomento(o.momento);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('${o.puntaje} de 5 · ${palabraDeNota(o.puntaje)}', style: t.textTheme.titleMedium),
            if (o.comentario != null) ...<Widget>[const SizedBox(height: 4), Text(o.comentario!, style: t.textTheme.bodyLarge)],
            const SizedBox(height: 6),
            Text(
              <String>[
                o.deNombre ?? 'Alguien',
                if (c != null) cuandoTexto(c, DateTime.now()),
                if (momento != null) momento,
                if (o.dePrueba) 'Prueba',
                if (o.version != null) 'versión ${o.version}',
              ].join(' · '),
              style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cuerpoOpiniones(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<OpinionDePersona>? lista = _opiniones;
    if (_error != null && lista == null) {
      return ListView(padding: const EdgeInsets.all(16), children: <Widget>[
        ErrorConIcono(_error!),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _leer, child: const Text('Reintentar'))),
      ]);
    }
    if (lista == null) return const Center(child: CircularProgressIndicator(semanticsLabel: 'Cargando'));
    final ResumenOpiniones? r = _resumen;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (r != null && r.cuantas > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(r.linea, style: t.textTheme.titleMedium),
              Text(
                <String>[for (int n = 5; n >= 1; n--) '$n: ${r.porNota[n - 1]}'].join(' · '),
                style: t.textTheme.bodyMedium,
              ),
            ]),
          ),
        if (lista.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text('Todavía no hay opiniones.', textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
          ),
        for (final OpinionDePersona o in lista) _tarjetaOpinion(context, o),
      ],
    );
  }

  Widget _cuerpo(BuildContext context) {
    if (_estado == 'opiniones') return _cuerpoOpiniones(context);
    final ThemeData t = Theme.of(context);
    final List<ReporteReal>? lista = _lista;
    if (_error != null && lista == null) {
      return ListView(padding: const EdgeInsets.all(16), children: <Widget>[
        ErrorConIcono(_error!),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _leer, child: const Text('Reintentar'))),
      ]);
    }
    if (lista == null) return const Center(child: CircularProgressIndicator(semanticsLabel: 'Cargando'));
    if (lista.isEmpty) {
      final String vacio = switch (_estado) {
        'visto' => 'No hay reportes vistos.',
        'resuelto' => 'No hay reportes resueltos.',
        _ => 'No hay reportes sin revisar.',
      };
      return ListView(padding: const EdgeInsets.all(32), children: <Widget>[
        Text(vacio, textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
      ]);
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: ErrorConIcono(_error!)),
        for (final ReporteReal r in lista) _tarjeta(context, r),
      ],
    );
  }

  String _etiquetaSeccion(String clave, String titulo) {
    final ResumenAdmin? r = adminReal.resumen;
    final int? n = r == null
        ? null
        : switch (clave) {
            'persona' => r.reportesPersonas,
            'error' => r.erroresApp,
            _ => r.opiniones7Dias,
          };
    return n == null ? titulo : '$titulo ($n)';
  }

  void _elegirSeccion(String s) {
    if (_seccion == s) return;
    _seccion = s;
    _leer();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Administración de MiSan'), leading: BotonVolver('/perfil')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Flexible(child: Text('Incluir cuentas de prueba', style: t.textTheme.bodySmall)),
                Switch(
                  value: _conPrueba,
                  onChanged: (bool v) {
                    _conPrueba = v;
                    _leer();
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Wrap(
              spacing: 8,
              children: <Widget>[
                for (final (String, String) s in const <(String, String)>[
                  ('persona', 'Personas'),
                  ('error', 'Errores de la app'),
                  ('opiniones', 'Opiniones'),
                ])
                  ChoiceChip(
                    label: Text(_etiquetaSeccion(s.$1, s.$2)),
                    selected: _seccion == s.$1,
                    onSelected: (bool _) => _elegirSeccion(s.$1),
                  ),
              ],
            ),
          ),
          if (_seccion != 'opiniones')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(
                spacing: 8,
                children: <Widget>[
                  for (final (String, String) p in _pestanas)
                    ChoiceChip(
                      label: Text(p.$2),
                      selected: _estadoReportes == p.$1,
                      onSelected: (bool _) {
                        if (_estadoReportes == p.$1) return;
                        _estadoReportes = p.$1;
                        _leer();
                      },
                    ),
                ],
              ),
            ),
          Expanded(child: RefreshIndicator(onRefresh: _leer, child: _cuerpo(context))),
        ],
      ),
    );
  }
}
