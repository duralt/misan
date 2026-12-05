import 'package:flutter/material.dart';

import '../../real/persona_real.dart';
import '../../real/sesion_real.dart';
import '../../servidor/servidor.dart';
import '../../widgets/registro.dart';

/// Inicio del modo real: saludo, «Tus sanes» y el aviso de versión de prueba.
class PantallaInicioReal extends StatefulWidget {
  const PantallaInicioReal({super.key});

  @override
  State<PantallaInicioReal> createState() => _EstadoInicioReal();
}

class _EstadoInicioReal extends State<PantallaInicioReal> {
  PersonaReal? _persona;
  List<SanResumen> _sanes = const <SanResumen>[];
  String? _error;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final NavigatorState nav = Navigator.of(context);
    try {
      final PersonaReal p = await miPersona();
      // Una persona nueva no pasa sin nombre.
      if (p.sinNombre) {
        if (mounted) nav.pushReplacementNamed('/entrar/datos');
        return;
      }
      final List<SanResumen> sanes = await misSanes();
      if (!mounted) return;
      setState(() {
        _persona = p;
        _sanes = sanes;
        _cargando = false;
      });
    } on ErrorDeServidor catch (e) {
      // Con la sesión vencida la app ya va a «Entrar»: no se enseña un error aquí.
      if (mounted && !e.sesionVencida) {
        setState(() {
          _error = e.mensaje;
          _cargando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final PersonaReal? p = _persona;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('MiSan'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            tooltip: 'Mi perfil',
            onPressed: () => Navigator.of(context).pushNamed('/perfil'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          if (_cargando)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null) ...<Widget>[
            ErrorConIcono(_error!),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
            ),
          ] else if (p != null) ...<Widget>[
            Semantics(
              header: true,
              child: Text('Hola, ${p.nombre}', style: t.textTheme.headlineSmall),
            ),
            const SizedBox(height: 24),
            Semantics(header: true, child: Text('Tus sanes', style: t.textTheme.titleMedium)),
            const SizedBox(height: 8),
            if (_sanes.isEmpty)
              Text(
                'Todavía no estás en ningún san.',
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              )
            else
              for (final SanResumen s in _sanes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.nombre),
                  subtitle: Text(s.estado),
                ),
          ],
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Versión de prueba conectada. Crear y pagar sanes llega en la próxima entrega.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Perfil del modo real: nombre, correo y «Cerrar sesión».
class PantallaPerfilReal extends StatefulWidget {
  const PantallaPerfilReal({super.key});

  @override
  State<PantallaPerfilReal> createState() => _EstadoPerfilReal();
}

class _EstadoPerfilReal extends State<PantallaPerfilReal> {
  PersonaReal? _persona;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final PersonaReal p = await miPersona();
      if (mounted) setState(() => _persona = p);
    } on ErrorDeServidor catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final PersonaReal? p = _persona;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () {
            final NavigatorState nav = Navigator.of(context);
            if (nav.canPop()) {
              nav.pop();
            } else {
              nav.pushReplacementNamed('/inicio');
            }
          },
        ),
        title: const Text('Mi perfil'),
      ),
      body: ListenableBuilder(
        listenable: sesionReal,
        builder: (BuildContext context, Widget? _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            if (p != null) Text(p.nombreCompleto, style: t.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(sesionReal.actual?.correo ?? '', style: t.textTheme.bodyLarge),
            if (_error != null) ErrorConIcono(_error!),
            if (sesionReal.error != null) ErrorConIcono(sesionReal.error!),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: sesionReal.cargando ? null : sesionReal.salir,
                child: const Text('Cerrar sesión'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
