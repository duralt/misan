import 'package:flutter/material.dart';

import '../../real/admin_real.dart';
import '../../real/avisos_reales.dart' show cuandoTexto;
import '../../servidor/servidor.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

/// «Reportes de problemas» (ruta `/admin/reportes`, solo para quien administra): tres pestañas y, en cada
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
  String _estado = 'abierto';
  List<ReporteReal>? _lista;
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
      _error = null;
    });
    try {
      final List<ReporteReal> r = await reportesParaRevisar(estado);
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
            Text(r.texto, style: t.textTheme.bodyLarge),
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

  Widget _cuerpo(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<ReporteReal>? lista = _lista;
    if (_error != null && lista == null) {
      return ListView(padding: const EdgeInsets.all(16), children: <Widget>[
        ErrorConIcono(_error!),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _leer, child: const Text('Reintentar'))),
      ]);
    }
    if (lista == null) return const Center(child: CircularProgressIndicator());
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reportes de problemas'), leading: BotonVolver('/perfil')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              children: <Widget>[
                for (final (String, String) p in _pestanas)
                  ChoiceChip(
                    label: Text(p.$2),
                    selected: _estado == p.$1,
                    onSelected: (bool _) {
                      if (_estado == p.$1) return;
                      _estado = p.$1;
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
