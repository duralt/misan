import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/registro.dart';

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

/// Un día extra que se está editando: su día, su nombre opcional y una llave estable.
class _ExtraEditable {
  _ExtraEditable(this.dia, String nombre) : nombre = TextEditingController(text: nombre);

  int dia;
  final TextEditingController nombre;
  final Key llave = UniqueKey();
}

const List<String> _meses = <String>[
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
  'octubre', 'noviembre', 'diciembre',
];

class PantallaNuevoSan extends StatefulWidget {
  const PantallaNuevoSan({super.key});

  @override
  State<PantallaNuevoSan> createState() => _EstadoPantallaNuevoSan();
}

class _EstadoPantallaNuevoSan extends State<PantallaNuevoSan> {
  static const int _pasos = 3;
  static const List<String> _titulos = <String>['El san', 'Cuándo se paga', 'Orden y entrada'];
  static const List<String> _diasCorto = <String>['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

  final TextEditingController _nombre = TextEditingController();
  final TextEditingController _cuota = TextEditingController();
  int _paso = 0;
  int _participantes = 10;
  Frecuencia _frecuencia = Frecuencia.quincenal;

  /// 0 = «15 y 30», 1 = «12 y 27», 2 = «Otros días».
  int _preset = 0;
  int _otroA = 10;
  int _otroB = 25;
  int _diaSemana = 5;
  int _diaMes = 30;
  int _primero = 0;
  int _gracia = 2;
  OrdenSan _orden = OrdenSan.sorteo;
  bool _entranSolos = true;
  bool _hayExtras = false;
  int _mesExtra = 12;
  final List<_ExtraEditable> _extras = <_ExtraEditable>[];

  @override
  void dispose() {
    for (final _ExtraEditable e in _extras) {
      e.nombre.dispose();
    }
    _nombre.dispose();
    _cuota.dispose();
    super.dispose();
  }

  int get _cuotaValor => int.tryParse(_cuota.text.trim()) ?? 0;

  List<int> get _dias {
    switch (_frecuencia) {
      case Frecuencia.quincenal:
        if (_preset == 0) return <int>[15, 30];
        if (_preset == 1) return <int>[12, 27];
        return <int>[_otroA, _otroB];
      case Frecuencia.semanal:
        return <int>[_diaSemana];
      case Frecuencia.mensual:
        return <int>[_diaMes];
    }
  }

  Calendario get _calendario => Calendario(
        _frecuencia,
        _dias,
        extras: !_hayExtras
            ? const <PagoExtra>[]
            : <PagoExtra>[
                for (final _ExtraEditable e in _extras)
                  PagoExtra(mes: _mesExtra, dia: e.dia, nombre: e.nombre.text.trim()),
              ],
      );

  String? get _errorExtras => validarCalendario(_calendario);

  bool get _diasOk {
    final List<int> d = _dias;
    if (d.isEmpty) return false;
    return d.toSet().length == d.length && _errorExtras == null;
  }

  void _activarExtras(bool v) {
    setState(() {
      _hayExtras = v;
      _primero = 0;
      if (v && _extras.isEmpty) {
        // Ejemplo: diciembre con la regalía y el bono.
        _extras.add(_ExtraEditable(5, 'Regalía'));
        _extras.add(_ExtraEditable(18, 'Bono'));
      }
    });
  }

  bool get _paso1Ok => _nombre.text.trim().isNotEmpty && _cuotaValor > 0;

  /// Las próximas fechas del calendario contando desde hoy.
  List<DateTime> get _proximas => fechasDePago(_calendario, hoyMaqueta, 8);

  DateTime get _primerPago => _proximas[_primero.clamp(0, 7)];

  void _cambiarCalendario(VoidCallback cambio) {
    setState(() {
      cambio();
      _primero = 0;
    });
  }

  bool get _puedeSeguir {
    if (_paso == 0) return _paso1Ok;
    if (_paso == 1) return _diasOk;
    return _paso1Ok && _diasOk;
  }

  void _seguir() {
    if (_paso < _pasos - 1) {
      setState(() => _paso++);
      return;
    }
    final SanNuevo san = SanNuevo(
      nombre: _nombre.text.trim(),
      cuota: _cuotaValor,
      participantes: _participantes,
      calendario: _calendario,
      primerPago: _primerPago,
      organiza: Gente.yokasta,
      orden: _orden,
      entranSolos: _entranSolos,
      gracia: _gracia,
      codigo: generarClave(),
    );
    Navigator.of(context).pushReplacementNamed('/invitar', arguments: san);
  }

  void _atras() {
    if (_paso > 0) {
      setState(() => _paso--);
    } else {
      volver(context, '/inicio');
    }
  }

  Widget _dropdownDia(String etiqueta, int valor, ValueChanged<int> alCambiar) {
    return DropdownButtonFormField<int>(
      initialValue: valor,
      isExpanded: true,
      decoration: campo(etiqueta),
      items: <DropdownMenuItem<int>>[
        for (int d = 1; d <= 31; d++) DropdownMenuItem<int>(value: d, child: Text('$d')),
      ],
      onChanged: (int? v) {
        if (v != null) alCambiar(v);
      },
    );
  }

  Widget _filaExtra(int i) {
    final _ExtraEditable e = _extras[i];
    return Padding(
      key: e.llave,
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 96,
                child: _dropdownDia('Día', e.dia, (int v) => _cambiarCalendario(() => e.dia = v)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: e.nombre,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: campo('Nombre (opcional)'),
                  onChanged: (String _) => setState(() {}),
                ),
              ),
              if (_extras.length > 1)
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Quitar este día extra',
                  onPressed: () => _cambiarCalendario(() {
                    _extras.removeAt(i).nombre.dispose();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String sugerencia in const <String>['Regalía', 'Bono', 'Doble sueldo'])
                ActionChip(
                  label: Text(sugerencia),
                  onPressed: () => setState(() => e.nombre.text = sugerencia),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- Paso 1: el san ----------

  List<Widget> _pasoSan(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final int entrega = _cuotaValor * _participantes;
    final DateTime ultimo = fechasDePago(_calendario, _primerPago, _participantes).last;
    final String termina = 'termina el ${fechaCorta(ultimo)} ${ultimo.year}';
    final String linea =
        entrega > 0 ? 'Cada turno recibe ${rd(entrega)} · $termina' : 'El san $termina';
    return <Widget>[
      TextField(
        controller: _nombre,
        textCapitalization: TextCapitalization.sentences,
        decoration: campo('Nombre del san'),
        onChanged: (String _) => setState(() {}),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _cuota,
        keyboardType: TextInputType.number,
        inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
        decoration: campo('Cuota en RD\$'),
        onChanged: (String _) => setState(() {}),
      ),
      const SizedBox(height: 16),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          Fila(
            titulo: 'Participantes',
            fin: _Paso(
              valor: _participantes,
              minimo: 3,
              maximo: 30,
              alCambiar: (int v) => setState(() => _participantes = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Semantics(
        liveRegion: true,
        child: Text(linea, style: t.textTheme.bodyLarge!.copyWith(color: c.onSurface)),
      ),
    ];
  }

  // ---------- Paso 2: cuándo se paga ----------

  List<Widget> _pasoCuando(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final TextStyle suave = t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant);
    final List<DateTime> proximas = _proximas;
    final List<DateTime> fechas = fechasDePago(_calendario, _primerPago, _hayExtras ? 6 : 4);
    final String listaFechas = fechas.map((DateTime d) {
      final String? extra = etiquetaExtra(_calendario, d);
      return extra == null ? fechaCorta(d) : '${fechaCorta(d)} ($extra)';
    }).join(', ');
    Widget chip(String texto, bool elegido, VoidCallback alTocar) => FilterChip(
          label: Text(texto),
          selected: elegido,
          showCheckmark: false,
          onSelected: (bool _) => alTocar(),
        );
    return <Widget>[
      SegmentedButton<Frecuencia>(
        segments: const <ButtonSegment<Frecuencia>>[
          ButtonSegment<Frecuencia>(value: Frecuencia.quincenal, label: Text('Quincenal')),
          ButtonSegment<Frecuencia>(value: Frecuencia.semanal, label: Text('Semanal')),
          ButtonSegment<Frecuencia>(value: Frecuencia.mensual, label: Text('Mensual')),
        ],
        selected: <Frecuencia>{_frecuencia},
        showSelectedIcon: false,
        onSelectionChanged: (Set<Frecuencia> s) => _cambiarCalendario(() => _frecuencia = s.first),
      ),
      const SizedBox(height: 16),
      if (_frecuencia == Frecuencia.quincenal) ...<Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            chip('15 y 30', _preset == 0, () => _cambiarCalendario(() => _preset = 0)),
            chip('12 y 27', _preset == 1, () => _cambiarCalendario(() => _preset = 1)),
            chip('Otros días', _preset == 2, () => _cambiarCalendario(() => _preset = 2)),
          ],
        ),
        if (_preset == 2) ...<Widget>[
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: _dropdownDia('Primer día', _otroA, (int v) => _cambiarCalendario(() => _otroA = v)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dropdownDia('Segundo día', _otroB, (int v) => _cambiarCalendario(() => _otroB = v)),
              ),
            ],
          ),
          if (!_diasOk) const ErrorConIcono('Los dos días deben ser distintos.'),
        ],
        const SizedBox(height: 8),
        Text('Si el mes no tiene ese día, se paga el último día del mes', style: suave),
      ] else if (_frecuencia == Frecuencia.semanal)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (int d = 1; d <= 7; d++)
              chip(_diasCorto[d - 1], _diaSemana == d, () => _cambiarCalendario(() => _diaSemana = d)),
          ],
        )
      else ...<Widget>[
        _dropdownDia('Día del mes', _diaMes, (int v) => _cambiarCalendario(() => _diaMes = v)),
        const SizedBox(height: 8),
        Text('Si el mes no tiene ese día, se paga el último día del mes', style: suave),
      ],
      const SizedBox(height: 24),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          MergeSemantics(
            child: Fila(
              titulo: 'Hay meses con pagos extra',
              fin: Switch(value: _hayExtras, onChanged: _activarExtras),
            ),
          ),
        ],
      ),
      if (_hayExtras) ...<Widget>[
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: _mesExtra,
          isExpanded: true,
          decoration: campo('Mes'),
          items: <DropdownMenuItem<int>>[
            for (int m = 1; m <= 12; m++)
              DropdownMenuItem<int>(value: m, child: Text(_meses[m - 1])),
          ],
          onChanged: (int? v) {
            if (v != null) _cambiarCalendario(() => _mesExtra = v);
          },
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < _extras.length; i++) _filaExtra(i),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _extras.length >= 6
                ? null
                : () => _cambiarCalendario(() => _extras.add(_ExtraEditable(10, ''))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Agregar otro día extra'),
          ),
        ),
        if (_errorExtras != null) ErrorConIcono(_errorExtras!),
        const SizedBox(height: 4),
        Text('Cada pago extra es una cuota más del mismo monto y un turno más.', style: suave),
      ],
      if (_diasOk) ...<Widget>[
        const SizedBox(height: 24),
        DropdownButtonFormField<int>(
          key: ValueKey<String>('primero-$_frecuencia-$_dias-$_primero'),
          initialValue: _primero.clamp(0, 7),
          isExpanded: true,
          decoration: campo('Primer pago'),
          items: <DropdownMenuItem<int>>[
            for (int i = 0; i < proximas.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: Text('${fechaCorta(proximas[i])} ${proximas[i].year}'),
              ),
          ],
          onChanged: (int? v) {
            if (v != null) setState(() => _primero = v);
          },
        ),
        const SizedBox(height: 8),
        Text('Fechas: $listaFechas…', style: t.textTheme.bodyMedium),
      ],
      const SizedBox(height: 24),
      Grupo(
        margen: EdgeInsets.zero,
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
      const SizedBox(height: 8),
      Text(
        'Días después de la fecha antes de marcar a alguien como atrasado. 0 es sin gracia.',
        style: suave,
      ),
    ];
  }

  // ---------- Paso 3: orden y entrada ----------

  List<Widget> _pasoOrden(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    return <Widget>[
      Text('¿Cómo eligen el orden?', style: t.textTheme.titleMedium),
      const SizedBox(height: 8),
      Grupo(
        margen: EdgeInsets.zero,
        sangria: 72,
        hijos: <Widget>[
          _OpcionOrden(
            icono: IconoMiSan.sorteo,
            titulo: 'Sorteo en la app',
            detalle: 'MiSan sortea y guarda una clave para comprobarlo',
            elegida: _orden == OrdenSan.sorteo,
            alTocar: () => setState(() => _orden = OrdenSan.sorteo),
          ),
          _OpcionOrden(
            icono: IconoMiSan.libreta,
            titulo: 'Papelitos en persona',
            detalle: 'Tú sacas los papelitos y anotas el orden',
            elegida: _orden == OrdenSan.papelitos,
            alTocar: () => setState(() => _orden = OrdenSan.papelitos),
          ),
          _OpcionOrden(
            icono: IconoMiSan.persona,
            titulo: 'Lo acuerdan entre todos',
            detalle: 'Tú pones el orden a mano',
            elegida: _orden == OrdenSan.acuerdo,
            alTocar: () => setState(() => _orden = OrdenSan.acuerdo),
          ),
        ],
      ),
      if (_orden == OrdenSan.sorteo) ...<Widget>[
        const SizedBox(height: 12),
        Text(
          'Cuando estén todos, MiSan sortea y le manda a cada uno su número y su fecha.',
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ],
      const SizedBox(height: 24),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          MergeSemantics(
            child: Fila(
              titulo: 'Entran solos con el enlace',
              subtitulo: _entranSolos
                  ? 'Cada persona entra con el enlace o el código.'
                  : 'Tú apruebas a cada persona.',
              fin: Switch(
                value: _entranSolos,
                onChanged: (bool v) => setState(() => _entranSolos = v),
              ),
            ),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<Widget> hijos;
    if (_paso == 0) {
      hijos = _pasoSan(t);
    } else if (_paso == 1) {
      hijos = _pasoCuando(t);
    } else {
      hijos = _pasoOrden(t);
    }
    return PopScope(
      canPop: _paso == 0,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) setState(() => _paso--);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nuevo san'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Volver',
            onPressed: _atras,
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            CabezaRegistro(
              paso: _paso + 1,
              total: _pasos,
              titulo: _titulos[_paso],
            ),
            ...hijos,
          ],
        ),
        bottomNavigationBar: BarraInferior(
          hijos: <Widget>[
            Expanded(
              child: FilledButton(
                onPressed: _puedeSeguir ? _seguir : null,
                child: Text(_paso == _pasos - 1 ? 'Crear san' : 'Seguir'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
