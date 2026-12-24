part of '../armar.dart';

/* tr() llega por las importaciones de ../armar.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Un − y un + con nombre propio para el lector de pantalla.
/// Una casilla de la tira: llena, con su mitad izquierda pintada (medio número) o vacía.
class _Casilla extends StatelessWidget {
  const _Casilla({
    required this.llena,
    required this.media,
    required this.relleno,
    required this.borde,
    this.apartada = false,
  });

  /// Apartada por un pedido sin aceptar: borde punteado y un tono intermedio.
  final bool apartada;

  final bool llena;
  final bool media;
  final Color relleno;
  final Color borde;

  @override
  Widget build(BuildContext context) {
    if (apartada && !llena) {
      return CustomPaint(
        painter: _BordePunteado(borde),
        child: SizedBox(
          width: 22,
          height: 22,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: relleno.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(5),
            ),
            child: media
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 9.5,
                      decoration: BoxDecoration(
                        color: relleno,
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(3.5)),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: llena ? relleno : null,
        border: Border.all(color: llena ? relleno : borde, width: 1.5),
        borderRadius: BorderRadius.circular(5),
      ),
      child: media
          ? Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 9.5,
                decoration: BoxDecoration(
                  color: relleno,
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(3.5)),
                ),
              ),
            )
          : null,
    );
  }
}

/// El borde punteado de una casilla apartada.
class _BordePunteado extends CustomPainter {
  const _BordePunteado(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final Path path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5),
        const Radius.circular(5),
      ));
    for (final PathMetric m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 3), trazo);
        d += 6;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BordePunteado viejo) => viejo.color != color;
}

class _Pasos extends StatelessWidget {
  const _Pasos({
    required this.valor,
    required this.minimo,
    required this.maximo,
    required this.alCambiar,
    this.quitar,
    this.agregar,
    this.escala = 1,
  });

  /// Con 2, el contador va ½ → 1 → 2 → 3… (nunca 1½) y muestra «½», «1», «2».
  final int escala;
  final int valor;
  final int minimo;
  final int maximo;
  final ValueChanged<int> alCambiar;
  final String? quitar;
  final String? agregar;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          icon: const Icon(Icons.remove_rounded),
          tooltip: quitar ?? tr('Quitar un número'),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: anteriorCantidad(valor, escala) >= minimo && valor > minimo
              ? () => alCambiar(anteriorCantidad(valor, escala))
              : null,
        ),
        SizedBox(
          width: escala == 2 ? 40 : 28,
          child: Text(
            cantidadCorta(valor, escala),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add_rounded),
          tooltip: agregar ?? tr('Agregar un número'),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: siguienteCantidad(valor, escala) <= maximo
              ? () => alCambiar(siguienteCantidad(valor, escala))
              : null,
        ),
      ],
    );
  }
}

/// «1 · jue 17 dic · caben 5».
String _opcionFecha(Armado a, int f, int caben) =>
    tr('{v1} · {fechaCorta} · caben {cantidadSola}', {'v1': f + 1, 'fechaCorta': fechaCorta(a.fechas[f]), 'cantidadSola': cantidadSola(caben, a.escala)});

/// «¿Qué turno pidió?»: «Ninguno» · «El primero» · «El último» · «Otro» (una lista de fechas).
/// [cabe] dice cuántos números caben hoy en cada fecha (contando los de quien se edita);
/// una fecha donde no caben [minimo] sale apagada. [alElegir] recibe la fecha (nulo: ninguno).
class _PreguntaTurno extends StatefulWidget {
  const _PreguntaTurno({
    required this.armado,
    required this.fecha,
    required this.minimo,
    required this.cabe,
    required this.alElegir,
  });

  final Armado armado;
  final int? fecha;
  final int minimo;
  final int Function(int fecha) cabe;
  final ValueChanged<int?> alElegir;

  @override
  State<_PreguntaTurno> createState() => _EstadoPreguntaTurno();
}

enum _Turno { ninguno, primero, ultimo, otro }

class _EstadoPreguntaTurno extends State<_PreguntaTurno> {
  late bool _otro = _esOtra(widget.fecha);

  int get _ultima => widget.armado.fechas.length - 1;

  bool _esOtra(int? f) => f != null && f != 0 && f != _ultima;

  _Turno get _actual {
    final int? f = widget.fecha;
    if (_otro) return _Turno.otro;
    if (f == null) return _Turno.ninguno;
    if (f == 0) return _Turno.primero;
    if (f == _ultima) return _Turno.ultimo;
    return _Turno.otro;
  }

  String _motivo(int f) {
    final int c = widget.cabe(f);
    if (c <= 0) return tr('La fecha {v1} está completa.', {'v1': f + 1});
    final int e = widget.armado.escala;
    if (e == 2 && c == 1) return tr('En la fecha {v1} solo cabe medio número.', {'v1': f + 1});
    return tr('En la fecha {v1} solo caben {cantidadSola}.', {'v1': f + 1, 'cantidadSola': cantidadSola(c, e)});
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final Armado a = widget.armado;
    final _Turno sel = _actual;
    final bool primeroLibre = widget.cabe(0) >= widget.minimo;
    final bool ultimoLibre = widget.cabe(_ultima) >= widget.minimo;
    final TextStyle ayuda =
        t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant);
    Widget chip(_Turno o, String texto, {bool activo = true, required VoidCallback alTocar}) =>
        FilterChip(
          label: Text(texto),
          selected: sel == o,
          showCheckmark: false,
          onSelected: activo ? (bool _) => alTocar() : null,
        );
    final List<String> notas = <String>[
      if (!primeroLibre) _motivo(0),
      if (!ultimoLibre && _ultima != 0) _motivo(_ultima),
    ];
    final int? f = widget.fecha;
    final String ayudaActual = switch (sel) {
      _Turno.ninguno => tr('MiSan le da turno por sorteo, con los demás que no pidieron.'),
      _Turno.otro => '',
      _ => f == null
          ? ''
          : tr('Cobra el {fechaCorta} {year} · caben {cantidadSola}', {'fechaCorta': fechaCorta(a.fechas[f]), 'year': a.fechas[f].year, 'cantidadSola': cantidadSola(widget.cabe(f), a.escala)}),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(header: true, child: Text(tr('¿Qué turno pidió?'), style: t.textTheme.titleSmall)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            chip(_Turno.ninguno, tr('Ninguno'), alTocar: () {
              setState(() => _otro = false);
              widget.alElegir(null);
            }),
            chip(_Turno.primero, tr('El primero'), activo: primeroLibre || sel == _Turno.primero, alTocar: () {
              setState(() => _otro = false);
              widget.alElegir(0);
            }),
            chip(_Turno.ultimo, tr('El último'), activo: ultimoLibre || sel == _Turno.ultimo, alTocar: () {
              setState(() => _otro = false);
              widget.alElegir(_ultima);
            }),
            chip(_Turno.otro, tr('Otro'), alTocar: () => setState(() => _otro = true)),
          ],
        ),
        for (final String n in notas)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(n, style: ayuda)),
        if (ayudaActual.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(ayudaActual, style: ayuda)),
        if (sel == _Turno.otro) ...<Widget>[
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            key: ValueKey<String>('otro-$f'),
            initialValue: f,
            isExpanded: true,
            decoration: campo(tr('Fecha')),
            items: <DropdownMenuItem<int?>>[
              for (int i = 0; i < a.fechas.length; i++)
                if (i == f || widget.cabe(i) >= widget.minimo)
                  DropdownMenuItem<int?>(
                    value: i,
                    child: Text(_opcionFecha(a, i, widget.cabe(i)), overflow: TextOverflow.ellipsis),
                  ),
            ],
            onChanged: (int? v) {
              if (v != null) widget.alElegir(v);
            },
          ),
        ],
      ],
    );
  }
}
