part of '../armar.dart';

/* tr() llega por las importaciones de ../armar.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

// ---------- Hoja «Para que cuadre» ----------

/// Quienes no caben completos en ninguna fecha: tres salidas, ninguna parte a nadie. Cada persona
/// cobra todos sus números en una sola fecha.
class _HojaParaQueCuadre extends StatefulWidget {
  const _HojaParaQueCuadre({
    required this.resultado,
    required this.armado,
    required this.alCambiar,
    required this.alCambiarNumeros,
  });

  final ResultadoAcomodo resultado;
  final ValueGetter<Armado> armado;
  final ValueChanged<Armado> alCambiar;

  /// Abre la hoja de la persona (por id) para cambiar sus números.
  final ValueChanged<String> alCambiarNumeros;

  @override
  State<_HojaParaQueCuadre> createState() => _EstadoHojaParaQueCuadre();
}

class _EstadoHojaParaQueCuadre extends State<_HojaParaQueCuadre> {
  /// Las personas que ya se resolvieron o se dejaron para después.
  final Set<String> _resueltas = <String>{};

  /// Esa persona ya se resolvió o se dejó para después; con todas resueltas, la hoja se cierra.
  void _resolver(String id) {
    setState(() => _resueltas.add(id));
    if (widget.resultado.sinLugar.every((PersonaArmada x) => _resueltas.contains(x.id))) {
      cerrarUnaVez(context);
    }
  }

  String _juntar(List<String> partes, String union) => partes.length == 1
      ? partes.first
      : '${partes.sublist(0, partes.length - 1).join(', ')} $union ${partes.last}';

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final Armado a = widget.armado();
    final List<PersonaArmada> pendientes = <PersonaArmada>[
      for (final PersonaArmada p in widget.resultado.sinLugar)
        if (!_resueltas.contains(p.id) && a.noCabeCompleto(p.id)) p,
    ];
    final TextStyle suave =
        t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                      header: true, child: Text(tr('Para que cuadre'), style: t.textTheme.titleLarge)),
                ),
                const BotonAyuda(Ayudas.paraQueCuadre),
              ],
            ),
            const SizedBox(height: 12),
            for (final PersonaArmada p in pendientes) ...<Widget>[
              Builder(builder: (BuildContext _) {
                final int n = a.numerosDe(p.id);
                final String corto = p.miembro.corto;
                final CambioPropuesto? cambio = a.cambioMasPequeno(p.id);
                final List<int> caben = a.cantidadesQueCaben(p.id);
                final String? libres = a.lineaPuestosLibres;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(tr('A {corto} no le caben sus {cantidadTexto} juntos.', {'corto': corto, 'cantidadTexto': cantidadTexto(n, a.escala)}),
                          style: t.textTheme.bodyLarge),
                      if (libres != null) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(libres, style: suave),
                      ],
                      if (cambio != null) ...<Widget>[
                        const SizedBox(height: 12),
                        Text(tr('Mover a alguien que pidió turno'),
                            style: t.textTheme.titleSmall),
                        Text(
                          tr('Si {corto} pasa del {fechaCorta} '
                          'al {fechaCorta2}, {corto2} cabe completo el {fechaCorta3}.', {'corto': a.persona(cambio.quien).miembro.corto, 'fechaCorta': fechaCorta(a.fechas[cambio.desde]), 'fechaCorta2': fechaCorta(a.fechas[cambio.hasta]), 'corto2': corto, 'fechaCorta3': fechaCorta(a.fechas[cambio.fechaParaQuien])}),
                          style: suave,
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: () {
                            widget.alCambiar(a.aplicarCambio(cambio));
                            _resolver(p.id);
                          },
                          child: Text(tr('Hacer el cambio')),
                        ),
                      ],
                      if (caben.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: () {
                              if (!cerrarUnaVez(context)) return;
                              widget.alCambiarNumeros(p.id);
                            },
                            child: Text(tr('Cambiar los números de {corto}', {'corto': corto})),
                          ),
                        ),
                        Text(
                            tr('Caben {juntar}.', {'juntar': _juntar(<String>[for (final int c in caben) cantidadSola(c, a.escala)], tr('o'))}),
                            style: suave),
                      ],
                      if (libres != null) ...<Widget>[
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: () => _resolver(p.id),
                            child: Text(tr('Dejar esos puestos abiertos')),
                          ),
                        ),
                        Text(
                            tr('{corto} sigue sin fecha. Llena los puestos con “Agregar persona” o “Que la gente elija”.', {'corto': corto}),
                            style: suave),
                      ],
                    ],
                  ),
                );
              }),
            ],
            TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Ahora no'))),
          ],
        ),
      ),
    );
  }
}

// ---------- Hoja «Que la gente elija» ----------

class _HojaEleccion extends StatefulWidget {
  const _HojaEleccion({
    required this.armado,
    required this.san,
    required this.alAbrir,
    required this.alCerrar,
    required this.clave,
  });

  /// La clave del enlace de este san.
  final String Function() clave;
  final ValueGetter<Armado> armado;
  final San san;
  final void Function(Set<int> fechas, DateTime hasta) alAbrir;
  final VoidCallback alCerrar;

  @override
  State<_HojaEleccion> createState() => _EstadoHojaEleccion();
}

class _EstadoHojaEleccion extends State<_HojaEleccion> {
  late final Set<int> _marcadas = <int>{...widget.armado().abiertas};
  late DateTime _hasta = widget.armado().eligenHasta ?? _porDefecto;

  /// Ya está abierta y se muestra el enlace.
  late bool _abierta = widget.armado().eleccionAbierta;

  Armado get _a => widget.armado();

  DateTime get _primera => _a.fechas.first;

  DateTime get _hoy => DateTime(hoy.year, hoy.month, hoy.day);

  /// Siete días desde hoy, sin pasarse del día antes del primer pago.
  DateTime get _porDefecto {
    final DateTime siete = _hoy.add(const Duration(days: 7));
    final DateTime tope = _primera.subtract(const Duration(days: 1));
    return siete.isAfter(tope) ? tope : siete;
  }

  String? get _error {
    final DateTime h = DateTime(_hasta.year, _hasta.month, _hasta.day);
    final DateTime p = DateTime(_primera.year, _primera.month, _primera.day);
    if (h.isBefore(_hoy)) return tr('Tiene que ser de hoy en adelante.');
    if (!h.isBefore(p)) {
      return tr('Tiene que ser antes del primer pago ({fechaCorta}).', {'fechaCorta': fechaCorta(_primera)});
    }
    return null;
  }

  String get _enlace => 'misan.do/u/${widget.clave().replaceAll('-', '')}';

  String get _mensaje =>
      tr('Entra a {nombre} en MiSan y pide tus números: {enlace}. '
      'Se puede hasta el {fechaCorta}.', {'nombre': widget.san.nombre, 'enlace': _enlace, 'fechaCorta': fechaCorta(_hasta)});

  List<int> get _conLugar => <int>[
        for (int i = 0; i < _a.fechas.length; i++)
          if (_a.faltanEn(i) > 0) i,
      ];

  Future<void> _elegirDia() async {
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _hasta.isBefore(_hoy) ? _hoy : _hasta,
      firstDate: _hoy.subtract(const Duration(days: 365)),
      lastDate: DateTime(2040),
      helpText: tr('Se puede elegir hasta'),
    );
    if (d != null && mounted) setState(() => _hasta = d);
  }

  void _guardar() {
    if (_error != null) return;
    widget.alAbrir(<int>{
      for (final int f in _marcadas)
        if (_conLugar.contains(f)) f,
    }, DateTime(_hasta.year, _hasta.month, _hasta.day));
    setState(() => _abierta = true);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final Armado a = _a;
    final String? error = _error;
    final bool yaAbierta = a.eleccionAbierta;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                      header: true,
                      child: Text(tr('Que la gente elija'), style: t.textTheme.titleLarge)),
                ),
                const BotonAyuda(Ayudas.queLaGenteElija),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tr('Mandas el enlace y cada quien pide sus números. Tú aceptas a cada persona.'),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(tr('Fechas que se pueden elegir'), style: t.textTheme.titleMedium),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _marcadas
                      ..clear()
                      ..addAll(_conLugar);
                  }),
                  child: Text(tr('Todas')),
                ),
                TextButton(
                  onPressed: () => setState(_marcadas.clear),
                  child: Text(tr('Ninguna')),
                ),
              ],
            ),
            for (final int i in _conLugar)
              CheckboxListTile(
                key: ValueKey<String>('abrir-$i'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(_opcionFecha(a, i, a.faltanEn(i))),
                value: _marcadas.contains(i),
                onChanged: (bool? v) => setState(() {
                  if (v == true) {
                    _marcadas.add(i);
                  } else {
                    _marcadas.remove(i);
                  }
                }),
              ),
            Text(
              tr('Las que no abras se reparten por sorteo.'),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Semantics(header: true, child: Text(tr('Se puede elegir hasta'), style: t.textTheme.titleMedium)),
            const SizedBox(height: 4),
            OutlinedButton(
              onPressed: _elegirDia,
              child: Text('${fechaCorta(_hasta)} ${_hasta.year}'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(error, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.error)),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: error == null ? _guardar : null,
              child: Text(yaAbierta ? tr('Guardar cambios') : tr('Abrir y compartir')),
            ),
            if (_abierta && yaAbierta) ...<Widget>[
              const SizedBox(height: 16),
              Semantics(header: true, child: Text(tr('El enlace'), style: t.textTheme.titleMedium)),
              const SizedBox(height: 4),
              SelectableText(_enlace, style: t.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(_mensaje, style: t.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  FilledButton.tonal(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: true,
                      useSafeArea: true,
                      builder: (BuildContext hoja) => HojaWhatsApp(mensaje: _mensaje),
                    ),
                    child: Text(tr('Compartir por WhatsApp')),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _enlace));
                      avisar(context, tr('Enlace copiado'));
                    },
                    child: Text(tr('Copiar enlace')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: widget.alCerrar,
                  child: Text(tr('Cerrar ahora y sortear')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
