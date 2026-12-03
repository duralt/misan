import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/iniciales.dart';
import 'orden.dart';

/// Paso a paso − / + con el valor al centro.
class _Paso extends StatelessWidget {
  const _Paso({
    required this.valor,
    required this.minimo,
    required this.maximo,
    required this.alCambiar,
  });

  final int valor;
  final int minimo;
  final int maximo;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          icon: const Icon(Icons.remove_rounded),
          tooltip: 'Menos',
          onPressed: valor > minimo ? () => alCambiar(valor - 1) : null,
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$valor',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add_rounded),
          tooltip: 'Más',
          onPressed: valor < maximo ? () => alCambiar(valor + 1) : null,
        ),
      ],
    );
  }
}

/// Opción de selección única con un círculo propio (sin Radio).
class _OpcionOrden extends StatelessWidget {
  const _OpcionOrden({
    required this.icono,
    required this.titulo,
    required this.detalle,
    required this.elegida,
    required this.alTocar,
  });

  final IconoMiSan icono;
  final String titulo;
  final String detalle;
  final bool elegida;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: elegida,
        child: Fila(
          inicio: CuadritoIcono(icono),
          titulo: titulo,
          subtitulo: detalle,
          alTocar: alTocar,
          fin: ExcludeSemantics(
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: elegida ? c.primary : c.outline, width: elegida ? 2 : 1.5),
              ),
              child: elegida
                  ? Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class PantallaNuevoSan extends StatefulWidget {
  const PantallaNuevoSan({super.key});

  @override
  State<PantallaNuevoSan> createState() => _EstadoPantallaNuevoSan();
}

class _EstadoPantallaNuevoSan extends State<PantallaNuevoSan> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _nombre = TextEditingController();
  final TextEditingController _cuota = TextEditingController();
  final TextEditingController _nuevo = TextEditingController();
  final List<String> _miembros = <String>['Yokasta Rodríguez'];
  int _frecuencia = 0;
  int _orden = 0;
  int _gracia = 2;
  String? _errorNombre;
  bool _errorMiembros = false;

  @override
  void dispose() {
    _nombre.dispose();
    _cuota.dispose();
    _nuevo.dispose();
    super.dispose();
  }

  void _agregar() {
    final String n = _nuevo.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (n.isEmpty) {
      setState(() => _errorNombre = 'Escribe un nombre');
      return;
    }
    if (_miembros.any((String m) => m.toLowerCase() == n.toLowerCase())) {
      setState(() => _errorNombre = 'Ese nombre ya está en la lista');
      return;
    }
    setState(() {
      _miembros.add(n);
      _nuevo.clear();
      _errorNombre = null;
      _errorMiembros = false;
    });
  }

  void _crear() {
    final bool camposOk = _form.currentState?.validate() ?? false;
    final bool miembrosOk = _miembros.length >= 3;
    setState(() => _errorMiembros = !miembrosOk);
    if (!camposOk || !miembrosOk) return;
    if (_orden == 0) {
      mostrarSorteo(context, List<String>.of(_miembros));
    } else {
      Navigator.of(context).pushNamed(
        '/orden',
        arguments: ArgumentosOrden(
          titulo: _orden == 1 ? 'Anota el orden de los papelitos' : 'Pon el orden',
          nombres: List<String>.of(_miembros),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final TextStyle suave = t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nuevo san'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/'),
              ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextFormField(
                    controller: _nombre,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: campo('Nombre'),
                    validator: (String? v) =>
                        (v ?? '').trim().isEmpty ? 'Ponle un nombre al san' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _cuota,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                    decoration: campo('Cuota en RD\$'),
                    validator: (String? v) {
                      final int? n = int.tryParse((v ?? '').trim());
                      return (n == null || n <= 0) ? 'Escribe la cuota' : null;
                    },
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<int>(
                    segments: const <ButtonSegment<int>>[
                      ButtonSegment<int>(value: 0, label: Text('Quincenal (15 y 30)')),
                      ButtonSegment<int>(value: 1, label: Text('Semanal')),
                      ButtonSegment<int>(value: 2, label: Text('Mensual')),
                    ],
                    selected: <int>{_frecuencia},
                    showSelectedIcon: false,
                    onSelectionChanged: (Set<int> s) => setState(() => _frecuencia = s.first),
                  ),
                ],
              ),
            ),
            Grupo(
              titulo: 'Miembros',
              hijos: <Widget>[
                for (int i = 0; i < _miembros.length; i++)
                  Fila(
                    inicio: Iniciales(inicialesDe(_miembros[i])),
                    titulo: i == 0 ? '${_miembros[i]} (tú)' : _miembros[i],
                    fin: i == 0
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            tooltip: 'Quitar',
                            onPressed: () => setState(() => _miembros.removeAt(i)),
                          ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _nuevo,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.done,
                          decoration: campo('Nombre del miembro', errorText: _errorNombre),
                          onChanged: (String _) {
                            if (_errorNombre != null) setState(() => _errorNombre = null);
                          },
                          onSubmitted: (String _) => _agregar(),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_rounded),
                        tooltip: 'Agregar',
                        onPressed: _agregar,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Números: ${_miembros.length} · uno por miembro', style: suave),
            ),
            if (_errorMiembros)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  'Agrega al menos 3 miembros',
                  style: t.textTheme.labelMedium!.copyWith(color: c.error),
                ),
              ),
            Grupo(
              titulo: '¿Cómo eligen el orden?',
              sangria: 72,
              hijos: <Widget>[
                _OpcionOrden(
                  icono: IconoMiSan.sorteo,
                  titulo: 'Sorteo en la app',
                  detalle: 'MiSan sortea y guarda una clave para comprobarlo',
                  elegida: _orden == 0,
                  alTocar: () => setState(() => _orden = 0),
                ),
                _OpcionOrden(
                  icono: IconoMiSan.libreta,
                  titulo: 'Papelitos en persona',
                  detalle: 'Tú sacas los papelitos y anotas el orden',
                  elegida: _orden == 1,
                  alTocar: () => setState(() => _orden = 1),
                ),
                _OpcionOrden(
                  icono: IconoMiSan.persona,
                  titulo: 'Lo acuerdan entre todos',
                  detalle: 'Tú pones el orden a mano',
                  elegida: _orden == 2,
                  alTocar: () => setState(() => _orden = 2),
                ),
              ],
            ),
            Grupo(
              titulo: 'Días de gracia',
              hijos: <Widget>[
                Fila(
                  titulo: 'Días de gracia',
                  fin: _Paso(
                    valor: _gracia,
                    minimo: 0,
                    maximo: 7,
                    alCambiar: (int v) => setState(() => _gracia = v),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Días después de la fecha antes de marcar a alguien como atrasado. 0 es sin gracia.',
                style: suave,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: FilledButton(onPressed: _crear, child: const Text('Crear san')),
          ),
        ],
      ),
    );
  }
}

/// Hoja «Sorteo listo».
Future<void> mostrarSorteo(BuildContext context, List<String> nombres) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaSorteo(nombres: nombres),
  );
}

class _HojaSorteo extends StatefulWidget {
  const _HojaSorteo({required this.nombres});

  final List<String> nombres;

  @override
  State<_HojaSorteo> createState() => _EstadoHojaSorteo();
}

class _EstadoHojaSorteo extends State<_HojaSorteo> {
  late final String _clave;
  late final List<String> _orden;
  bool _copiada = false;

  @override
  void initState() {
    super.initState();
    _clave = generarClave();
    _orden = ordenPorSorteo(widget.nombres, _clave);
  }

  void _guardar() {
    final NavigatorState nav = Navigator.of(context);
    nav.pop();
    nav.pushNamedAndRemoveUntil('/', (Route<dynamic> r) => false);
    avisar(context, 'Orden guardado. Le avisamos a los miembros.');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Sorteo listo', style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            Grupo(
              margen: EdgeInsets.zero,
              borde: true,
              hijos: <Widget>[
                for (int i = 0; i < _orden.length; i++)
                  Fila(
                    inicio: SizedBox(
                      width: 24,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.right,
                        style: t.textTheme.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                    titulo: _orden[i],
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(child: Text(_clave, style: t.textTheme.titleLarge)),
                IconButton(
                  icon: Icon(_copiada ? Icons.check_rounded : Icons.copy_rounded),
                  tooltip: 'Copiar clave',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _clave));
                    setState(() => _copiada = true);
                  },
                ),
              ],
            ),
            if (_copiada)
              Text('Clave copiada',
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 8),
            Text(
              'Con esta clave, el sorteo siempre da este mismo orden.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _guardar, child: const Text('Guardar orden')),
          ],
        ),
      ),
    );
  }
}
