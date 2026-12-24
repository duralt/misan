part of '../armar.dart';

/* tr() llega por las importaciones de ../armar.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

// ---------- Hoja de la persona ----------

class _HojaPersona extends StatefulWidget {
  const _HojaPersona({
    required this.moneda,
    required this.armado,
    required this.personaId,
    required this.fecha,
    required this.alCambiar,
    required this.alQuitar,
    this.seSortea = false,
  });

  final Moneda moneda;
  final ValueGetter<Armado> armado;
  final String personaId;

  /// El san se sortea en la app: nadie lleva más de lo que cobra una fecha (0.33.0, PASO 1).
  final bool seSortea;

  /// La fecha del puesto que se tocó (nula: sin fecha).
  final int? fecha;
  final ValueChanged<Armado> alCambiar;
  final void Function(Armado antes, String nombre) alQuitar;

  @override
  State<_HojaPersona> createState() => _EstadoHojaPersona();
}

class _EstadoHojaPersona extends State<_HojaPersona> {
  late final ControladorCelular _telefono =
      ControladorCelular(celular: widget.armado().persona(widget.personaId).telefono);
  late int? _fecha = widget.fecha;
  String? _errorExcepcion;

  /// El teléfono escrito es válido pero repetido (o el propio): no se aplica.
  String? _errorTel;
  final FocusNode _focoTel = FocusNode();

  Armado get _a => widget.armado();

  @override
  void dispose() {
    _telefono.dispose();
    _focoTel.dispose();
    super.dispose();
  }

  int get _indice {
    final int i = _a.puestos.indexWhere((Puesto p) => p.personaId == widget.personaId && p.fecha == _fecha);
    return i >= 0 ? i : _a.puestos.indexWhere((Puesto p) => p.personaId == widget.personaId);
  }

  /// Sus turnos, de la fecha más cercana a la más lejana, y al final lo que no tiene fecha.
  List<int> _suyos(Armado a) => <int>[
        for (int k = 0; k < a.puestos.length; k++)
          if (a.puestos[k].personaId == widget.personaId) k,
      ]..sort((int x, int y) => (a.puestos[x].fecha ?? 1 << 20).compareTo(a.puestos[y].fecha ?? 1 << 20));

  /// Lleva más de un turno (o más números de los que cobra una fecha): se ve la lista de sus turnos.
  bool _varios(Armado a) => _suyos(a).length > 1 || a.numerosDe(widget.personaId) > a.porFecha;

  /// La lista «Cobra el 17 dic · 1 número» / «1 sin fecha», cada turno con su fecha para cambiar.
  List<Widget> _turnos(ThemeData t, Armado a) {
    final List<Widget> filas = <Widget>[];
    final Set<int> propias = a.fechasDe(widget.personaId).toSet();
    for (final int k in _suyos(a)) {
      final Puesto p = a.puestos[k];
      final int? f = p.fecha;
      final List<int> destinos = <int>[
        for (int x = 0; x < a.fechas.length; x++)
          if (x == f || (!propias.contains(x) && a.faltanEn(x) >= (f == null ? 1 : p.numeros))) x,
      ];
      filas.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                f == null
                    ? tr('{cantidadCorta} sin fecha', {'cantidadCorta': cantidadCorta(p.numeros, a.escala)})
                    : tr('Cobra el {diaMes} · {numerosTexto}', {'diaMes': diaMes(a.fechas[f]), 'numerosTexto': _numerosTexto(p.numeros, a.escala)}),
                style: t.textTheme.bodyLarge,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 150,
              child: DropdownButtonFormField<int>(
                key: ValueKey<String>('turno-$k-$f-${p.numeros}'),
                initialValue: f ?? -1,
                isExpanded: true,
                decoration: campo(f == null ? tr('Elegir fecha') : tr('Fecha')),
                items: <DropdownMenuItem<int>>[
                  DropdownMenuItem<int>(value: -1, child: Text(f == null ? tr('Sin fecha') : tr('Quitarle la fecha'))),
                  for (final int x in destinos)
                    DropdownMenuItem<int>(value: x, child: Text(fechaCorta(a.fechas[x]), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (int? v) {
                  if (v == null || v == (f ?? -1)) return;
                  if (f == null) {
                    final int cabe = a.faltanEn(v) < a.porFecha ? a.faltanEn(v) : a.porFecha;
                    _cambiar(a.colocar(widget.personaId, v, numeros: cabe, pedido: true));
                  } else {
                    _cambiar(a.moverTurno(k, v < 0 ? null : v));
                  }
                },
              ),
            ),
          ],
        ),
      ));
    }
    return filas;
  }

  void _cambiar(Armado nuevo) {
    widget.alCambiar(nuevo);
    setState(() {});
  }

  String? _llegan(Armado a) => a.lineaLleganDe(widget.personaId, moneda: widget.moneda);

  /// «Guardar»: lo demás ya se aplicó en vivo. Con el teléfono mal escrito o repetido no cierra:
  /// deja el error a la vista y lleva el foco al campo.
  void _guardar() {
    final String? ok = _telefono.e164;
    final String? repetido = ok == null ? null : _errorDeTelefonoArmado(_a, widget.personaId, ok);
    if (_telefono.malo || repetido != null) {
      setState(() => _errorTel = repetido);
      _focoTel.requestFocus();
      return;
    }
    cerrarUnaVez(context);
  }

  String _resumen(Armado a) {
    final List<Puesto> suyos = <Puesto>[
      for (final Puesto p in a.puestos)
        if (p.personaId == widget.personaId) p,
    ]..sort((Puesto x, Puesto y) => (x.fecha ?? 999).compareTo(y.fecha ?? 999));
    final int total = a.numerosDe(widget.personaId);
    if (suyos.length == 1) {
      final Puesto p = suyos.first;
      return p.fecha == null
          ? tr('{numerosTexto} · sin fecha todavía', {'numerosTexto': _numerosTexto(total, a.escala)})
          : tr('{numerosTexto} · cobra {dinero} el {fechaCorta}', {'numerosTexto': _numerosTexto(total, a.escala), 'dinero': widget.moneda.escribe(a.montoDe(total)), 'fechaCorta': fechaCorta(a.fechas[p.fecha!])});
    }
    final List<String> partes = <String>[
      for (final Puesto p in suyos)
        p.fecha == null
            ? tr('{cantidadCorta} sin fecha', {'cantidadCorta': cantidadCorta(p.numeros, a.escala)})
            : tr('{cantidadCorta} el {diaMes}', {'cantidadCorta': cantidadCorta(p.numeros, a.escala), 'diaMes': diaMes(a.fechas[p.fecha!])}),
    ];
    return tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    final Armado a = _a;
    final int i = _indice;
    if (i < 0) return const SizedBox.shrink();
    final Puesto p = a.puestos[i];
    final PersonaArmada persona = a.persona(widget.personaId);
    final bool varios = _varios(a);
    final int total = a.numerosDe(widget.personaId);
    // «Números» es el TOTAL de la persona (0.33.0). Hasta lo que cobra una fecha, como siempre (un solo turno,
    // con el sitio de su fecha); con fechas a mano y un máximo mayor, lo de más queda sin fecha y cobra en varias.
    final int techo = persona.excepcion ? a.cupo : a.tope;
    final bool puedeVarios = techo > a.porFecha && !widget.seSortea;
    int maximo = techo;
    if (total + a.sinDueno < maximo) maximo = total + a.sinDueno;
    if (!puedeVarios) {
      if (!varios && p.fecha != null && p.numeros + a.faltanEn(p.fecha!) < maximo) {
        maximo = p.numeros + a.faltanEn(p.fecha!);
      }
      if (maximo > a.porFecha) maximo = a.porFecha;
    }
    if (maximo < total) maximo = total;
    final bool telMal = _telefono.malo;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: tr('Volver'),
                  onPressed: () => cerrarUnaVez(context),
                ),
                Expanded(
                  child: Semantics(header: true, child: Text(persona.nombre, style: t.textTheme.titleLarge)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _resumen(a),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
            if (_llegan(a) != null)
              Text(
                _llegan(a)!,
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(child: Text(tr('Números'), style: t.textTheme.bodyLarge)),
                _Pasos(
                  valor: total,
                  minimo: 1,
                  maximo: maximo,
                  escala: a.escala,
                  quitar: a.escala == 2 ? tr('Quitar medio número') : tr('Quitar un número'),
                  agregar: a.escala == 2 ? tr('Agregar medio número') : tr('Agregar un número'),
                  alCambiar: (int v) {
                    final bool cabeAhi = p.fecha == null || v - p.numeros <= a.faltanEn(p.fecha!);
                    if (!varios && v <= a.porFecha && cabeAhi) {
                      _cambiar(a.cambiarPuesto(i, numeros: v, fecha: p.fecha));
                    } else {
                      _cambiar(a.cambiarTotal(widget.personaId, v));
                    }
                  },
                ),
              ],
            ),
            if (widget.seSortea && total >= a.porFecha)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(textoTopeConSorteo(a.porFecha, a.escala),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              )
            else if (!puedeVarios && total >= a.porFecha)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(textoTopePorFecha(a.porFecha, a.escala),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              )
            else if (varios)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(tr('Cobra en varias fechas: hasta {cantidadTexto} en cada una.', {'cantidadTexto': cantidadTexto(a.porFecha, a.escala)}),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ),
            if (varios) ..._turnos(t, a),
            const SizedBox(height: 12),
            if (!varios)
            _PreguntaTurno(
              armado: a,
              fecha: p.fecha,
              minimo: p.numeros,
              cabe: (int f) => a.faltanEn(f) + (f == p.fecha ? p.numeros : 0),
              alElegir: (int? f) {
                if (f == p.fecha) return;
                final Armado nuevo = a.cambiarPuesto(i, numeros: p.numeros, fecha: f);
                setState(() => _fecha = f);
                widget.alCambiar(nuevo);
              },
            ),
            const SizedBox(height: 16),
            if (widget.personaId == a.organizaId)
              Text(
                tr('Tu celular se pone en Perfil.'),
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              )
            else
              CampoCelular(
                controlador: _telefono,
                foco: _focoTel,
                decoracion: campo(tr('Teléfono'), errorText: telMal ? _telefono.textoDeError : _errorTel).copyWith(
                  helperText:
                      tr('Al terminar de armar el san podrás enviarle su invitación por WhatsApp con un toque.'),
                  helperMaxLines: 3,
                ),
                alCambiar: (String v) {
                  final String? ok = _telefono.e164;
                  if (v.trim().isEmpty) {
                    _errorTel = null;
                    _cambiar(a.conPersona(persona.copiar(miembro: miembroConTelefono(persona.miembro, ''))));
                  } else if (ok != null) {
                    final String? repetido = _errorDeTelefonoArmado(a, widget.personaId, ok);
                    if (repetido != null) {
                      // Repetido: no se aplica; el error sale bajo el campo.
                      setState(() => _errorTel = repetido);
                    } else {
                      _errorTel = null;
                      _cambiar(a.conPersona(persona.copiar(miembro: miembroConTelefono(persona.miembro, ok))));
                    }
                  } else {
                    setState(() => _errorTel = null);
                  }
                },
              ),
            // H13: con sorteo nadie puede llevar más de lo que cobra una fecha: el interruptor no se ofrece.
            if (!widget.seSortea)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Dejar que lleve más del máximo')),
              subtitle: Text(tr('Para cuando sobran números y alguien quiere otro.')),
              value: persona.excepcion,
              onChanged: (bool v) {
                if (!v && a.numerosDe(widget.personaId) > a.tope) {
                  setState(() => _errorExcepcion =
                      tr('Bájale a {cantidadTexto} antes de quitar la excepción.', {'cantidadTexto': cantidadTexto(a.tope, a.escala)}));
                  return;
                }
                _errorExcepcion = null;
                _cambiar(a.conPersona(persona.copiar(excepcion: v)));
              },
            ),
            if (_errorExcepcion != null)
              Text(_errorExcepcion!,
                  style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.error)),
            const SizedBox(height: 8),
            FilledButton(onPressed: _guardar, child: Text(tr('Guardar'))),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: col.error),
                onPressed: () => widget.alQuitar(a, persona.miembro.corto),
                child: Text(tr('Quitar del san')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
