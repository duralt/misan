part of '../nuevo.dart';

/* tr() llega por las importaciones de ../nuevo.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// «Así queda tu san»: el resumen con cada respuesta y «Más opciones».
extension _ResumenNuevoSan on _EstadoPantallaNuevoSan {
  void _activarExtras(bool v) {
    _redibujar(() {
      _hayExtras = v;
      _primero = 0;
      _primeroPuesto = false;
      if (v && _extras.isEmpty) {
        // Ejemplo: diciembre con la regalía y el bono.
        _extras.add(_ExtraEditable(5, tr('Regalía')));
        _extras.add(_ExtraEditable(18, tr('Bono')));
      }
    });
  }

  Widget _filaExtra(int i) {
    final _ExtraEditable e = _extras[i];
    return FilaDiaExtra(
      key: e.llave,
      dia: e.dia,
      nombre: e.nombre,
      alCambiarDia: (int v) => _cambiarCalendario(() => e.dia = v),
      alEscribir: () => _redibujar(() {}),
      alSugerir: (String sugerencia) => _redibujar(() => e.nombre.text = sugerencia),
      alQuitar: _extras.length > 1
          ? () => _cambiarCalendario(() {
                _extras.removeAt(i).nombre.dispose();
              })
          : null,
    );
  }

  Widget _filaResumen(String etiqueta, String valor, _Q q) {
    final ThemeData t = Theme.of(context);
    // Etiqueta menor y suave, valor en negrita y sin espaciado entre letras: así «¿Quién cobra primero?» y
    // «Reparte los números» caben en un renglón en un teléfono de 390 px.
    return Fila(
      titulo: etiqueta,
      estiloTitulo: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant, letterSpacing: 0),
      alTocar: () => _abrir(q),
      flecha: true,
      fin: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
        child: Text(valor, textAlign: TextAlign.end, style: t.textTheme.labelLarge!.copyWith(letterSpacing: 0)),
      ),
    );
  }

  String get _ordenTexto => _seRifa
      ? tr('Se rifa en cada entrega')
      : (_orden == OrdenSan.sorteo ? tr('Lo sortea la app') : tr('Tú pones las fechas'));

  /// G10: lo que más importa antes de «Crear san», arriba y grande: lo que cobra cada turno (o número) y hasta cuándo dura.
  List<Widget> _cifraDelResumen(ThemeData t) {
    if (!_diasOk) return const <Widget>[];
    final List<DateTime> fechas = _fechasSan;
    if (fechas.isEmpty) return const <Widget>[];
    String f(DateTime d) => '${fechaCorta(d)} ${d.year}';
    final String grande;
    final String debajo;
    if (_porNumeros) {
      final CuentasPorNumeros cu = _cuentas;
      if (!cu.cuadra) return const <Widget>[];
      grande = tr('Cada número cobra {dinero}', {'dinero': _moneda.escribe(cu.cadaNumeroCobra)});
      debajo = tr('{contar} · termina el {f}.', {'contar': contar(fechas.length, tr('fecha'), tr('fechas')), 'f': f(fechas.last)});
    } else {
      final int entrega = _cuotaValor * _participantes;
      if (entrega <= 0) return const <Widget>[];
      grande = tr('Cada turno cobra {dinero}', {'dinero': _moneda.escribe(entrega)});
      debajo = tr('Empieza el {f} y termina el {f2}.', {'f': f(fechas.first), 'f2': f(fechas.last)});
    }
    return <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 16),
        child: Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(grande, style: t.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(debajo, style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              if (_porNumeros && _cuentas.medios) ...<Widget>[
                const SizedBox(height: 4),
                Text(tr('Medio número paga {dinero} por fecha y cobra {dinero2}.', {'dinero': _moneda.escribe(_cuentas.pagaMedio), 'dinero2': _moneda.escribe(_cuentas.cobraMedio)}),
                    style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _cuerpoResumen(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final TextStyle suave = t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant);
    final DateTime? pp = _diasOk ? _primerPago : null;
    return <Widget>[
      ..._cifraDelResumen(t),
      if (_excelVarios)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_avisoExcelVarios, style: t.textTheme.bodyLarge),
        ),
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(tr('Toca una línea para cambiarla.'), style: suave)),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          _filaResumen(tr('Nombre'), _nombre.text.trim(), _Q.nombre),
          _filaResumen(tr('Tipo de san'), _porNumeros ? tr('Por números') : tr('Igual para todos'), _Q.modalidad),
          _filaResumen(_porNumeros ? tr('Cada número') : tr('Cuota por persona'), _moneda.escribe(_porNumeros ? _valorNumero : _cuotaValor), _Q.cuota),
          if (_medida != null) ...<Widget>[
            Fila(
              titulo: tr('Se paga'),
              alTocar: () => verFechasAMedida(context, _medida!),
              flecha: true,
              fin: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                child: Text(textoEnFechasAMedida(_medida!.length),
                    textAlign: TextAlign.end, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
              ),
            ),
            Fila(
              titulo: tr('Primer pago'),
              fin: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                child: Text('${fechaCorta(_medida!.first)} ${_medida!.first.year}',
                    textAlign: TextAlign.end, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
              ),
            ),
            Fila(titulo: tr('¿Quién cobra primero?'), subtitulo: tr('Las fechas las trae tu lista.')),
          ] else ...<Widget>[
            _filaResumen(tr('Se paga'), _cadaCuantoTexto, _Q.frecuencia),
            _filaResumen(_migrar ? tr('Primera entrega') : tr('Primer pago'), pp == null ? '' : '${fechaCorta(pp)} ${pp.year}', _Q.primero),
          ],
          _filaResumen(_porNumeros ? tr('Números') : tr('Personas'), '${_porNumeros ? _numeros : _participantes}', _Q.cuantas),
          if (_porNumeros) ...<Widget>[
            _filaResumen(tr('Fechas'), '${_fechasPorNumeros}', _Q.porFecha),
            _filaResumen(tr('Cobran por fecha'), '${_porFecha > 0 ? _porFecha : _kFecha}', _Q.porFecha),
            if (_preguntaOrdenNumeros)
              _filaResumen(tr('¿Quién cobra primero?'), _aMano ? tr('Tú pones las fechas') : tr('Lo sortea la app'), _Q.orden),
            if (_preguntaOrdenNumeros && !_aMano)
              _filaResumen(tr('Fecha preferida'), _pideFecha ? tr('Cada quien la dice') : tr('No se pregunta'), _Q.orden),
            _filaResumen(tr('Máximo por persona'), _sinTope ? tr('Sin tope') : contar(_topeUsado, tr('número'), tr('números')), _Q.maximo),
            if (_ofreceLlevo) _filaResumen(tr('Tú llevas'), cantidadTexto(_llevo, _escalaLlevo), _Q.misNumeros),
            _filaResumen(tr('Reparte los números'), _asigna == AsignaNumeros.organizadora ? tr('Tú') : tr('Cada quien al entrar'), _Q.reparte),
          ] else ...<Widget>[
            if (_migrar)
              Fila(titulo: tr('¿Quién cobra primero?'), subtitulo: tr('Tú pones a cada quien en su fecha.'))
            else
              _filaResumen(tr('¿Quién cobra primero?'), _ordenTexto, _Q.orden),
            if (_seRifa && _rifaTieneOpciones)
              _filaResumen(tr('¿Cuándo se rifa?'), _cuando == CuandoRifa.alReunir ? tr('Al reunir el dinero') : tr('{diasAntes} días antes', {'diasAntes': _diasAntes}), _Q.cuandoRifa)
            else if (_seRifa)
              Fila(
                titulo: tr('¿Cuándo se rifa?'),
                subtitulo: tr('Cuando se reúna el dinero: todos le pagan a quien organiza, que después de la rifa le entrega al que salió.'),
              ),
          ],
          if (!(_seRifa && _cuando == CuandoRifa.alReunir))
            _filaResumen(tr('Se le paga'), _pagoVia == PagoVia.organizadora ? tr('A ti') : tr('Directo a quien cobra'), _Q.aQuien),
          if (_puedeCambiarGanancia)
            _filaResumen(tr('Comisión'), _gananciaOn ? '$_gananciaPct %' : tr('No'), _Q.comision)
          else
            Fila(
              titulo: tr('Comisión'),
              subtitulo: tr('Ya hay gente dentro: no se puede cambiar.'),
              fin: Text(_gananciaOn ? '$_gananciaPct %' : tr('Sin comisión'), style: t.textTheme.bodyLarge),
            ),
        ],
      ),
      if (_errorDe(_Q.cuota) != null) ...<Widget>[
        const SizedBox(height: 12),
        ErrorConIcono(_errorDe(_Q.cuota)!),
      ],
      const SizedBox(height: 16),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          Fila(
            titulo: tr('Más opciones'),
            fin: Icon(_mas ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            alTocar: () => _redibujar(() => _mas = !_mas),
          ),
        ],
      ),
      if (_mas) ...<Widget>[
        const SizedBox(height: 8),
        Grupo(
          margen: EdgeInsets.zero,
          hijos: <Widget>[
            Fila(
              titulo: tr('Días de gracia'),
              subtitulo: tr('Días después de la fecha antes de marcar a alguien como atrasado. 0 es sin gracia.'),
              fin: PasoContador(valor: _gracia, minimo: 0, maximo: 7, alCambiar: (int v) => _redibujar(() => _gracia = v)),
            ),
            if (_porNumeros)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(tr('Lo mínimo que se puede llevar'), style: t.textTheme.bodyLarge),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<bool>(
                        key: const Key('minimo-numero'),
                        segments: <ButtonSegment<bool>>[
                          ButtonSegment<bool>(value: false, label: Text(tr('Un número'))),
                          ButtonSegment<bool>(value: true, label: Text(tr('Medio número'))),
                        ],
                        selected: <bool>{_medios},
                        showSelectedIcon: false,
                        onSelectionChanged: (Set<bool> s) => _redibujar(() => _medios = s.first),
                      ),
                    ),
                  ],
                ),
              ),
            if (!modoReal)
              MergeSemantics(
                child: Fila(
                  titulo: tr('Entran solos con el enlace'),
                  subtitulo: _entranSolos ? tr('Cada persona entra con el enlace o el código.') : tr('Tú apruebas a cada persona.'),
                  fin: Switch(value: _entranSolos, onChanged: (bool v) => _redibujar(() => _entranSolos = v)),
                ),
              ),
            if (entradaVisible('pagosExtra'))
              MergeSemantics(
                child: Fila(
                  titulo: tr('Hay meses con pagos extra'),
                  // El servidor todavía no guarda los pagos extra: conectado, abre «llega en la próxima entrega».
                  fin: Switch(
                    value: _hayExtras,
                    onChanged: modoReal ? (bool _) => hojaProximaEntrega(context) : _activarExtras,
                  ),
                ),
              ),
          ],
        ),
        if (_porNumeros && modoReal) ...<Widget>[
          const SizedBox(height: 16),
          ..._campoTopePersonas(t),
        ],
        if (_hayExtras) ...<Widget>[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _mesExtra,
            isExpanded: true,
            decoration: campo(tr('Mes')),
            items: <DropdownMenuItem<int>>[
              for (int m = 1; m <= 12; m++) DropdownMenuItem<int>(value: m, child: Text(tr(_meses[m - 1]))),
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
              onPressed: _extras.length >= 6 ? null : () => _cambiarCalendario(() => _extras.add(_ExtraEditable(10, ''))),
              icon: const Icon(Icons.add_rounded),
              label: Text(tr('Agregar otro día extra')),
            ),
          ),
          if (_errorExtras != null) ErrorConIcono(_errorExtras!),
          const SizedBox(height: 4),
          Text(tr('Cada pago extra es una cuota más del mismo monto y un turno más.'), style: suave),
        ],
      ],
      if (_errorReal != null) ErrorConIcono(_errorReal!),
    ];
  }
}
