import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/grupo.dart';

/// Argumentos de la ruta /orden.
class ArgumentosOrden {
  const ArgumentosOrden({required this.titulo, required this.nombres});

  final String titulo;
  final List<String> nombres;
}

/// Vista previa de la ronda: solo los puestos que ya tienen número van en tinta.
class _PuestosVista extends StatelessWidget {
  const _PuestosVista({required this.total, required this.llenos});

  final int total;
  final Set<int> llenos;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Semantics(
      label: '${llenos.length} de $total puestos con número',
      child: ExcludeSemantics(
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (int i = 1; i <= total; i++)
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: llenos.contains(i) ? k.tinta : k.tarjeta,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: llenos.contains(i) ? k.tinta : k.contorno,
                  ),
                ),
                child: llenos.contains(i)
                    ? Text(
                        '$i',
                        softWrap: false,
                        style: TextStyle(
                          fontFamily: familiaLetra,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: k.superficie,
                        ),
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// La administradora anota el número que le salió a cada miembro.
class PantallaOrden extends StatefulWidget {
  const PantallaOrden({super.key, this.titulo = 'Pon el orden', this.nombres});

  final String titulo;

  /// Si es nulo, usa los nombres del San de la oficina.
  final List<String>? nombres;

  @override
  State<PantallaOrden> createState() => _EstadoPantallaOrden();
}

class _EstadoPantallaOrden extends State<PantallaOrden> {
  late final List<String> _nombres;
  late final List<TextEditingController> _controles;
  late List<String?> _errores;

  @override
  void initState() {
    super.initState();
    _nombres = widget.nombres ??
        oficina.turnos.map((Turno t) => t.miembro.nombre).toList();
    _controles = <TextEditingController>[
      for (int i = 0; i < _nombres.length; i++) TextEditingController(),
    ];
    _errores = List<String?>.filled(_nombres.length, null);
  }

  @override
  void dispose() {
    for (final TextEditingController c in _controles) {
      c.dispose();
    }
    super.dispose();
  }

  Set<int> get _llenos {
    final Set<int> s = <int>{};
    for (final TextEditingController c in _controles) {
      final int? v = int.tryParse(c.text.trim());
      if (v != null && v >= 1 && v <= _nombres.length) s.add(v);
    }
    return s;
  }

  void _guardar() {
    final int n = _nombres.length;
    final List<int?> valores = <int?>[
      for (final TextEditingController c in _controles) int.tryParse(c.text.trim()),
    ];
    final Map<int, int> veces = <int, int>{};
    for (final int? v in valores) {
      if (v != null && v >= 1 && v <= n) veces[v] = (veces[v] ?? 0) + 1;
    }
    final List<String?> errores = <String?>[];
    for (int i = 0; i < n; i++) {
      final int? v = valores[i];
      if (v == null) {
        errores.add('Falta el número');
      } else if (v < 1 || v > n) {
        errores.add('Del 1 al $n');
      } else if ((veces[v] ?? 0) > 1) {
        errores.add('El $v está repetido');
      } else {
        errores.add(null);
      }
    }
    setState(() => _errores = errores);
    if (errores.any((String? e) => e != null)) return;
    final NavigatorState nav = Navigator.of(context);
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    avisar(context, 'Orden guardado. Le avisamos a los miembros.');
  }

  Widget _caja(int i) {
    final bool error = _errores[i] != null;
    final ColoresMiSan k = context.col;
    final Color color = error ? k.error : k.contorno;
    final OutlineInputBorder borde = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: color, width: error ? 2 : 1),
    );
    return SizedBox(
      width: 56,
      child: Semantics(
        label: 'Número de ${_nombres[i]}',
        textField: true,
        child: TextField(
        controller: _controles[i],
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        textInputAction: i == _nombres.length - 1 ? TextInputAction.done : TextInputAction.next,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          border: borde,
          enabledBorder: borde,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: error ? k.error : k.secundario, width: 2),
          ),
        ),
        onChanged: (String _) => setState(() {
          _errores[i] = null;
        }),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo),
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Escribe en cada cajita el número que le salió en el papelito.',
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _PuestosVista(total: _nombres.length, llenos: _llenos),
          ),
          Grupo(
            hijos: <Widget>[
              for (int i = 0; i < _nombres.length; i++)
                Fila(
                  titulo: _nombres[i],
                  fin: _caja(i),
                  pie: _errores[i] == null
                      ? null
                      : Text(
                          _errores[i]!,
                          style: t.textTheme.labelMedium!.copyWith(color: context.col.error),
                        ),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: FilledButton(onPressed: _guardar, child: const Text('Guardar orden')),
          ),
        ],
      ),
    );
  }
}
