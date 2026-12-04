import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/barra.dart';
import '../widgets/grupo.dart';
import 'invitar.dart' show contactosMuestra;
import 'numeros.dart';

/// «Asignar números»: la organizadora le pone a cada quien los números que lleva y MiSan le
/// ayuda a cuadrar (cuántos quedan, cómo dividir lo que queda y una cuadrícula que se llena).
class PantallaAsignar extends StatefulWidget {
  const PantallaAsignar({super.key, required this.san});

  /// El san en formación: sus participaciones son el punto de partida.
  final San san;

  @override
  State<PantallaAsignar> createState() => _EstadoPantallaAsignar();
}

class _EstadoPantallaAsignar extends State<PantallaAsignar> {
  /// Lo asignado vive en el estado de la app: si sales y vuelves, sigue igual.
  late List<Participacion> _gente = List<Participacion>.of(
      estado.asignacionDe(widget.san.id) ?? widget.san.participaciones);

  San get _san => widget.san;
  int get _cupo => _san.numeros;
  int get _porFecha => _san.numerosPorFecha;
  int get _fechas => _porFecha <= 0 ? 0 : _cupo ~/ _porFecha;
  int get _tope => _san.topeNumeros;
  int get _valor => _san.valorNumero;

  int get _asignados => _gente.fold(0, (int a, Participacion p) => a + p.numeros);
  int get _quedan => _cupo - _asignados;
  int get _personas => _gente.where((Participacion p) => p.numeros > 0).length;

  void _cambiar(int i, int delta) {
    final Participacion p = _gente[i];
    final int n = p.numeros + delta;
    if (n < 0 || n > _tope || delta > _quedan) return;
    setState(() {
      _gente = List<Participacion>.of(_gente)
        ..[i] = Participacion(p.miembro, n, recibeVia: p.recibeVia);
    });
    estado.guardarAsignacion(_san.id, _gente);
  }

  void _agregar(Miembro m) {
    setState(() => _gente = <Participacion>[..._gente, Participacion(m, 0)]);
    estado.guardarAsignacion(_san.id, _gente);
  }

  void _hojaPersonas() {
    final List<Miembro> faltan = <Miembro>[
      for (final Miembro m in contactosMuestra)
        if (!_gente.any((Participacion p) => p.miembro == m)) m,
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) {
        final ThemeData t = Theme.of(hoja);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Semantics(
                  header: true,
                  child: Text('Mis contactos', style: t.textTheme.titleLarge),
                ),
              ),
              Grupo(
                borde: true,
                sangria: 60,
                hijos: <Widget>[
                  for (final Miembro m in faltan)
                    Fila(
                      inicio: AvatarPersona(m),
                      titulo: m.nombre,
                      alTocar: () {
                        Navigator.of(hoja).pop();
                        _agregar(m);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  void _repartir() {
    final San armado = repartirFechasDe(_san, _gente);
    final NavigatorState nav = Navigator.of(context);
    final int dentro = armado.participaciones.length;
    nav.pushReplacement(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/san/${armado.id}'),
        builder: (BuildContext _) => PantallaSanNumeros(san: armado),
      ),
    );
    avisar(
      context,
      'Listo: MiSan repartió las ${armado.nFechas} fechas.',
      accion: 'Invitar',
      alTocar: () => nav.pushNamed(
        '/invitar',
        arguments: sanNuevoDeSan(armado, armado.totalNumeros, dentro),
      ),
    );
  }

  String _numerosTexto(int n) => n == 1 ? '1 número' : '$n números';

  String _subtitulo(Participacion p) {
    if (p.numeros == 0) return 'Sin números todavía';
    if (p.numeros >= _tope) return '${_numerosTexto(p.numeros)} · tope';
    return '${_numerosTexto(p.numeros)} · paga ${rd(p.numeros * _valor)} por fecha';
  }

  Widget _cuadre(ThemeData t) {
    final ColoresMiSan col = context.col;
    final int quedan = _quedan;
    final TextStyle grande = t.textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w600);
    final TextStyle cifra = grande.copyWith(
      fontFamily: familiaLetra,
      fontSize: 40,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final TextStyle pequeno = t.textTheme.labelMedium!.copyWith(color: col.tintaSuave);
    final List<List<(int, int)>> formas = sugerenciasCupo(quedan, _tope);
    return Grupo(
      hijos: <Widget>[
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                liveRegion: true,
                child: Text.rich(
                  TextSpan(
                    style: grande,
                    children: <InlineSpan>[
                      const TextSpan(text: 'Quedan '),
                      TextSpan(text: '$quedan', style: cifra),
                      TextSpan(text: ' de $_cupo'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Van $_asignados · $_personas ${_personas == 1 ? 'persona' : 'personas'}',
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              _Cuadricula(asignados: _asignados, porFecha: _porFecha, fechas: _fechas, cupo: _cupo),
              const SizedBox(height: 12),
              Text(
                'Cada fila es una fecha de ${rd(_porFecha * _valor * _fechas)}.',
                style: pequeno,
              ),
              Text(resumenFilas(_asignados, _porFecha, _fechas), style: pequeno),
              if (quedan > 0) ...<Widget>[
                const SizedBox(height: 16),
                Text('Para completar los $quedan:', style: t.textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final List<(int, int)> forma in formas)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('· ${textoSugerencia(forma)}', style: t.textTheme.bodyLarge),
                  ),
              ] else ...<Widget>[
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Icon(Icons.check_circle_rounded, size: 20, color: col.primario),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text('Cupo lleno: $_cupo de $_cupo.', style: t.textTheme.bodyLarge),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _filaPersona(ThemeData t, int i) {
    final Participacion p = _gente[i];
    final String nombre = p.miembro.nombre;
    final bool puedeMas = p.numeros < _tope && _quedan > 0;
    return Fila(
      inicio: AvatarPersona(p.miembro),
      titulo: nombre,
      marca: p.miembro == _san.organizadora ? 'Tú' : null,
      subtitulo: _subtitulo(p),
      fin: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.remove_rounded),
            tooltip: 'Quitar un número a $nombre',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: p.numeros > 0 ? () => _cambiar(i, -1) : null,
          ),
          SizedBox(
            width: 24,
            child: Text('${p.numeros}', textAlign: TextAlign.center, style: t.textTheme.titleMedium),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Agregar un número a $nombre',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: puedeMas ? () => _cambiar(i, 1) : null,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final int quedan = _quedan;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asignar números'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              '${_san.nombre} · ${rd(_valor)} el número · cupo $_cupo · tope $_tope por persona',
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          _cuadre(t),
          Grupo(
            sangria: 60,
            hijos: <Widget>[
              for (int i = 0; i < _gente.length; i++) _filaPersona(t, i),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: OutlinedButton(
              onPressed: _hojaPersonas,
              child: const Text('Agregar persona'),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (quedan > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      quedan == 1
                          ? 'Falta 1 número para llenar el cupo.'
                          : 'Faltan $quedan números para llenar el cupo.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.labelMedium!.copyWith(color: context.col.tintaSuave),
                    ),
                  ),
                FilledButton(
                  onPressed: quedan == 0 ? _repartir : null,
                  child: const Text('Repartir fechas'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [fechas] filas × [porFecha] cuadritos que se llenan en orden de lectura, uno por número
/// asignado. Toda la cuadrícula es un solo nodo de accesibilidad.
class _Cuadricula extends StatelessWidget {
  const _Cuadricula({
    required this.asignados,
    required this.porFecha,
    required this.fechas,
    required this.cupo,
  });

  final int asignados;
  final int porFecha;
  final int fechas;
  final int cupo;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan col = context.col;
    const double hueco = 6;
    return LayoutBuilder(
      builder: (BuildContext _, BoxConstraints caja) {
        final double ancho = caja.maxWidth.isFinite ? caja.maxWidth : 326;
        final double lado =
            porFecha <= 0 ? 22 : ((ancho - (porFecha - 1) * hueco) / porFecha).clamp(10.0, 22.0);
        return Semantics(
          container: true,
          label: '$asignados de $cupo números asignados',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (int f = 0; f < fechas; f++)
                Padding(
                  padding: EdgeInsets.only(top: f == 0 ? 0 : hueco),
                  child: Row(
                    children: <Widget>[
                      for (int c = 0; c < porFecha; c++)
                        Padding(
                          padding: EdgeInsets.only(left: c == 0 ? 0 : hueco),
                          child: _Cuadrito(lleno: f * porFecha + c < asignados, lado: lado, col: col),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Cuadrito extends StatelessWidget {
  const _Cuadrito({required this.lleno, required this.lado, required this.col});

  final bool lleno;
  final double lado;
  final ColoresMiSan col;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        color: lleno ? col.primario : null,
        border: Border.all(color: lleno ? col.primario : col.contorno, width: 1.5),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
