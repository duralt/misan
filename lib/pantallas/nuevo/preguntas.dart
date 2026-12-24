part of '../nuevo.dart';

/* tr() llega por las importaciones de ../nuevo.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Cada pregunta del paso a paso: su título, su ayuda y su cuerpo.
extension _PreguntasNuevoSan on _EstadoPantallaNuevoSan {
  Widget _opcion(String titulo, String detalle, bool elegida, VoidCallback alTocar,
      {TextoAyuda? ayuda, bool flecha = false}) {
    return Fila(
      titulo: titulo,
      subtitulo: detalle,
      flecha: flecha,
      alTocar: alTocar,
      fin: elegida || ayuda != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (ayuda != null) BotonAyuda(ayuda),
                if (elegida) Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary),
              ],
            )
          : null,
    );
  }

  Widget _grupoOpciones(List<Widget> filas) => Grupo(margen: EdgeInsets.zero, hijos: filas);

  /// «Lo que llevas»: las respuestas ya dadas antes de la pregunta de ahora (no se tocan; el resumen sigue igual).
  List<(String, String)> _filasDeLoQueLlevas() {
    final List<(String, String)> filas = <(String, String)>[];
    final List<_Q> l = _lista();
    final int aqui = l.indexOf(_q);
    bool antes(_Q q) => l.indexOf(q) >= 0 && l.indexOf(q) < aqui && _vistas.contains(q.name);
    if (antes(_Q.nombre) && _nombre.text.trim().isNotEmpty) filas.add((tr('Nombre'), _nombre.text.trim()));
    if (antes(_Q.modalidad)) {
      filas.add((tr('Todos llevan'), _porNumeros ? tr('Los números que quieran') : tr('Lo mismo')));
    }
    if (antes(_Q.cuota)) {
      final int c = _porNumeros ? _valorNumero : _cuotaValor;
      if (c > 0) filas.add((_porNumeros ? tr('Cada número') : tr('Cuota'), _moneda.escribe(c)));
    }
    if (antes(_Q.frecuencia)) {
      filas.add((tr('Se paga'), _medida != null ? textoFechasAMedida(_medida!.length) : _frecuenciaTexto));
    }
    if (antes(_Q.primero) && _diasOk) {
      final DateTime pp = _primerPago;
      filas.add((tr('Primera fecha'), '${fechaCorta(pp)} ${pp.year}'));
    }
    if (antes(_Q.cuantas)) {
      filas.add((_porNumeros ? tr('Números') : tr('Personas'), '${_porNumeros ? _numeros : _participantes}'));
    }
    return filas;
  }

  /// «¿Cómo se decide quién cobra primero?» en un san por números (conectado, 0.33.0).
  ({String titulo, String? ayuda, List<Widget> cuerpo, bool seguir}) _preguntaOrdenPorNumeros() => (
        titulo: tr('¿Cómo se decide quién cobra primero?'),
        ayuda: null,
        seguir: _marca(_Q.orden),
        cuerpo: <Widget>[
          _grupoOpciones(<Widget>[
            // El interruptor es parte del sorteo: va pegado a esa opción, sin raya y con sangría, no en una caja
            // aparte debajo de las dos (ahí no se sabía a cuál pertenecía). Con las fechas a mano no aplica.
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _opcion(tr('Que lo sortee la app'), textoSubtituloSorteo(_porFecha),
                    !_aMano && _marca(_Q.orden), () {
                  // Solo marca: se sigue con «Seguir», para que se vea el interruptor de abajo antes de pasar.
                  _redibujar(() {
                    _orden = OrdenSan.sorteo;
                    _vistas.add(_Q.orden.name);
                  });
                }),
                if (!(_marca(_Q.orden) && _aMano))
                  Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: _filaPideFecha(),
                  ),
              ],
            ),
            _opcion(tr('Yo pongo las fechas'), textoSubtituloAMano, _aMano && _marca(_Q.orden), () {
              _orden = OrdenSan.acuerdo;
              _avanzar();
            }),
          ]),
        ],
      );

  Widget _filaPideFecha() => MergeSemantics(
        child: Fila(
          titulo: tr('Dejar que cada quien diga cuándo prefiere cobrar'),
          subtitulo: tr('No es seguro: si varios piden la misma fecha, se sortea entre ellos.'),
          alTocar: () => _redibujar(() => _pideFecha = !_pideFecha),
          fin: Switch(value: _pideFecha, onChanged: (bool v) => _redibujar(() => _pideFecha = v)),
        ),
      );

  List<Widget> _campoTopePersonas(ThemeData t) => <Widget>[
        TextField(
          key: const Key('tope-personas'),
          controller: _topePers,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
          decoration: campo(tr('Tope de personas (opcional)'), errorText: _errorTopePersonas),
          onChanged: (String _) => _redibujar(() {}),
        ),
        const SizedBox(height: 4),
        Text(tr('Si lo dejas vacío, el san se llena cuando se repartan todos los números.'),
            style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ];

  /// 0.42.0 (maquetas 3 y 4): «−» y «+» saltan solo entre las duraciones que reparten parejo; debajo, lo que sale.
  List<Widget> _cuerpoDuracion(ThemeData t) {
    final ColoresMiSan k = context.col;
    final List<int> v = duracionesDe(_numeros);
    if (v.isEmpty) {
      return <Widget>[
        ErrorConIcono(
            tr('Con {numeros} números no se puede repartir parejo en varias fechas. Cambia cuántos números tiene el san.', {'numeros': _numeros})),
      ];
    }
    final int d = _fechasPorNumeros;
    final int i = v.indexOf(d);
    final String? error = _errorDe(_Q.porFecha);
    final CuentasPorNumeros cu = _cuentas;
    final DateTime? ultimo = _diasOk && cu.cuadra ? _fechasSan.last : null;

    void elegir(int fechas) => _redibujar(() {
          _duracionTocada = true;
          _ponerDuracion(fechas);
        });

    final List<(String, String)> filas = <(String, String)>[
      (tr('En cada fecha se reúnen'), _moneda.escribe(_reparteValor)),
      (tr('Cobran en cada fecha'), contar(_porFecha, tr('número'), tr('números'))),
      (tr('Cada número cobra'), _moneda.escribe(cu.cadaNumeroCobra)),
      if (ultimo != null) (tr('Termina'), tr('{diaDelMesLargo} de {year}', {'diaDelMesLargo': diaDelMesLargo(ultimo), 'year': ultimo.year})),
    ];
    return <Widget>[
      ContadorDeFechas(
        fechas: d,
        menos: i > 0 ? v[i - 1] : null,
        mas: i >= 0 && i + 1 < v.length ? v[i + 1] : null,
        alElegir: elegir,
      ),
      if (error != null) ...<Widget>[
        const SizedBox(height: 12),
        ErrorConIcono(error),
      ] else if (cu.cuadra) ...<Widget>[
        const SizedBox(height: 12),
        CuentasDeDuracion(
          titulo: tr('Tu san de {contar} de {dinero}', {'contar': contar(_numeros, tr('número'), tr('números')), 'dinero': _moneda.escribe(_valorNumero)}),
          filas: filas,
        ),
      ],
      const SizedBox(height: 12),
      Text(notaDeDuraciones(_numeros, v), style: t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
    ];
  }

  /// «¿Cuántos números puede llevar una persona?» con fechas a mano (0.33.0): sin tope por defecto.
  ({String titulo, String? ayuda, List<Widget> cuerpo, bool seguir}) _preguntaMaximoAMano(ThemeData t, ColorScheme c) {
    final int todos = _numeros < 1 ? 1 : _numeros;
    return (
      titulo: tr('¿Cuántos números puede llevar una persona?'),
      ayuda: null,
      seguir: _topeAMano || _marca(_Q.maximo),
      cuerpo: <Widget>[
        _grupoOpciones(<Widget>[
          _opcion(tr('Sin tope'), textoSubtituloSinTope, !_topeAMano && _marca(_Q.maximo), () {
            _topeAMano = false;
            _avanzar();
          }),
          _opcion(tr('Pongo un máximo'), textoSubtituloMaximo, _topeAMano, () {
            _redibujar(() {
              _topeAMano = true;
              if (_topeMano > todos) _topeMano = todos;
            });
          }),
        ]),
        if (_topeAMano) ...<Widget>[
          const SizedBox(height: 16),
          Grupo(
            margen: EdgeInsets.zero,
            hijos: <Widget>[
              Fila(
                titulo: tr('Tope de números por persona'),
                fin: PasoContador(
                  valor: _topeUsado,
                  minimo: _minimoTope,
                  maximo: todos,
                  alCambiar: (int v) => _redibujar(() => _topeMano = v),
                ),
              ),
            ],
          ),
          if (_porFecha >= 1 && _topeUsado > _porFecha)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                tr('Quien lleve más de {contar} cobra en varias fechas.', {'contar': contar(_porFecha, tr('número'), tr('números'))}),
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              ),
            ),
        ],
      ],
    );
  }

  /// Lo que lleva cada pregunta: título, ayuda, el cuerpo y si lleva «Seguir».
  ({String titulo, String? ayuda, List<Widget> cuerpo, bool seguir}) _contenido(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    switch (_q) {
      case _Q.queHacer:
        return (
          titulo: tr('¿Qué quieres hacer?'),
          ayuda: null,
          seguir: false,
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Crear un san'), tr('Te pregunto lo necesario, paso a paso'), false, () => _redibujar(() => _q = _Q.nombre), flecha: true),
              if (modoReal)
                Fila(
                  titulo: tr('Pasar un san que ya empezó'),
                  etiquetaTitulo: etiquetaNuevoVisible(hoy) ? const EtiquetaNuevo() : null,
                  flecha: true,
                  subtitulo: tr('Libreta, Excel o WhatsApp'),
                  alTocar: () => _redibujar(() {
                    _migrar = true;
                    _q = _Q.dondeLoLlevas;
                  }),
                ),
              _opcion(tr('Calcular un san primero'), tr('Pruebas números sin crear nada'), false,
                  () => Navigator.of(context).pushNamed('/calculadora'), flecha: true),
              if (entradaVisible('excel'))
                _opcion(tr('Traerlo de Excel'), tr('Subes tu lista con nombres y números'), false, () => _redibujar(() => _q = _Q.excel),
                    flecha: true),
              if (entradaVisible('plantilla'))
                _opcion(tr('Desde una plantilla'), tr('Un san que ya guardaste'), false, () {
                  if (modoReal) {
                    hojaProximaEntrega(context);
                  } else {
                    _redibujar(() {
                      _empezar = 1;
                      _q = _Q.plantillas;
                    });
                  }
                }, flecha: true),
              if (entradaVisible('foto'))
                _opcion(tr('Desde una foto'), tr('Sacas los datos de una foto'), false, () {
                  if (modoReal) {
                    hojaProximaEntrega(context);
                  } else {
                    requierePlus(context, () => Navigator.of(context).pushNamed('/foto'), sanId: 'nuevo');
                  }
                }, flecha: true),
            ]),
          ],
        );
      case _Q.dondeLoLlevas:
        return (
          titulo: tr('¿Dónde lo llevas hoy?'),
          ayuda: null,
          seguir: false,
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('En Excel'), tr('Subes o pegas tu lista'), false,
                  () => Navigator.of(context).pushNamed('/importar', arguments: argumentoMigrar), flecha: true),
              _opcion(tr('En libreta o WhatsApp'), tr('Te pregunto paso a paso'), false, () => _redibujar(() => _q = _Q.nombre),
                  flecha: true),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: RondaConFrase(fuerte: tr('Tu san sigue por donde va.'), suave: tr('No empiezas de cero.')),
            ),
          ],
        );
      case _Q.plantillas:
        final List<PlantillaSan> plantillas = estado.plantillas;
        return (
          titulo: tr('Desde una plantilla'),
          ayuda: null,
          seguir: false,
          cuerpo: <Widget>[
            if (plantillas.isEmpty)
              Text(tr('Todavía no tienes plantillas. Guárdala desde el menú ⋮ de un san.'), style: t.textTheme.bodyLarge)
            else
              Grupo(
                margen: EdgeInsets.zero,
                hijos: <Widget>[
                  for (final PlantillaSan p in plantillas)
                    Fila(titulo: p.nombre, subtitulo: p.detalle, flecha: true, alTocar: () => _usarPlantilla(p)),
                ],
              ),
          ],
        );
      case _Q.excel:
        return (
          titulo: tr('¿Ya tienes tu lista en Excel?'),
          ayuda: null,
          seguir: false,
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Sí, la subo ahora'), tr('Subes el archivo con tu lista'), false, () {
                if (modoReal) {
                  Navigator.of(context).pushNamed('/importar');
                } else {
                  requierePlus(context, () => Navigator.of(context).pushNamed('/importar'), sanId: 'nuevo');
                }
              }),
              _opcion(tr('Todavía no: descargar la plantilla'), tr('Un archivo de ejemplo para llenar'), _modeloBajado, _descargarModelo),
            ]),
            if (_modeloBajado)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  tr('Llénalo con Nombre, Números, Teléfono y Fecha de cobro. Cuando lo tengas, toca “Sí, la subo ahora”.'),
                  style: t.textTheme.bodyLarge,
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/importar'),
                child: Text(tr('Pegar desde Excel')),
              ),
            ),
            const Padding(padding: EdgeInsets.only(top: 24), child: MuestraDeLista()),
          ],
        );
      case _Q.nombre:
        return (
          titulo: tr('¿Cómo se llama tu san?'),
          ayuda: tr('Así lo verá la gente que invites.'),
          seguir: true,
          cuerpo: <Widget>[
            CampoGrande(
              controlador: _nombre,
              etiqueta: tr('Nombre del san'),
              alEnviar: () => _enviar(_Q.nombre),
              alCambiar: (String _) => _redibujar(() {}),
            ),
            Sugeridos(rotulo: tr('Nombres sugeridos'), opciones: <String>[
              tr('San de la oficina'),
              tr('San de la familia'),
              tr('San del barrio'),
              tr('San de {tr}', {'tr': tr(_meses[cajaNegra.ahora().month - 1])}),
            ], alTocar: (String s) {
              _nombre.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
              _redibujar(() {});
            }),
          ],
        );
      case _Q.modalidad:
        return (
          titulo: tr('¿Todos llevan lo mismo?'),
          ayuda: null,
          seguir: _marca(_Q.modalidad),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Sí, todos pagan y cobran igual'), tr('Una persona, un turno'), !_porNumeros && _marca(_Q.modalidad), () {
                _modalidad = ModalidadSan.igual;
                _avanzar();
              }, ayuda: Ayudas.igualParaTodos),
              _opcion(tr('No, cada quien lleva los números que quiera'), tr('Quien lleva 2 números paga doble y cobra doble'),
                  _porNumeros && _marca(_Q.modalidad), () {
                _modalidad = ModalidadSan.porNumeros;
                _avanzar();
              }, ayuda: Ayudas.porNumeros),
            ]),
          ],
        );
      case _Q.cuota:
        return (
          titulo: _porNumeros ? tr('¿De cuánto es cada número?') : tr('¿De cuánto es la cuota de cada persona?'),
          ayuda: tr('Lo que se paga en cada fecha.'),
          seguir: true,
          cuerpo: <Widget>[
            SelectorMoneda(moneda: _moneda, alCambiar: (Moneda m) => _redibujar(() => _moneda = m)),
            if (_moneda == Moneda.usd)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(textoTodoEnDolares,
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ),
            const SizedBox(height: 16),
            CampoGrande(
              llave: _porNumeros ? const Key('cuota-numero') : null,
              controlador: _porNumeros ? _valor : _cuota,
              etiqueta: _porNumeros ? tr('Cada número paga ({simbolo})', {'simbolo': _moneda.simbolo}) : tr('Cuota en {simbolo}', {'simbolo': _moneda.simbolo}),
              numero: true,
              error: _errorDe(_Q.cuota),
              alEnviar: () => _enviar(_Q.cuota),
              alCambiar: (String _) {
                if (_porNumeros) _sincronizar();
                _redibujar(() {});
              },
            ),
            Sugeridos(rotulo: tr('Montos sugeridos'), opciones: <String>[for (final int n in montosSugeridos(_moneda)) _moneda.escribe(n)], alTocar: (String s) {
              final String monto = s.replaceAll(RegExp(r'\D'), '');
              final TextEditingController ctl = _porNumeros ? _valor : _cuota;
              ctl.value = TextEditingValue(text: monto, selection: TextSelection.collapsed(offset: monto.length));
              if (_porNumeros) _sincronizar();
              _redibujar(() {});
            }),
          ],
        );
      case _Q.frecuencia:
        return (
          titulo: tr('¿Cada cuánto se paga?'),
          ayuda: null,
          seguir: _frecTocada,
          cuerpo: _cuerpoFrecuencia(t),
        );
      case _Q.primero:
        final List<DateTime> proximas = _proximas;
        final bool sinElegir = !_primeroListo;
        // Al pasar un san que ya empezó: sin fecha puesta; debajo, las fechas desde la que se elija hasta hoy, para cotejar.
        final List<DateTime> fechas = _migrar
            ? (sinElegir
                ? const <DateTime>[]
                : <DateTime>[
                    for (final DateTime d in fechasDePago(_calendario, _primerPago, 60))
                      if (!d.isAfter(hoy)) d
                  ])
            : fechasDePago(_calendario, _primerPago, _hayExtras ? 6 : 4);
        final String listaFechas = fechas.map((DateTime d) {
          final String? extra = etiquetaExtra(_calendario, d);
          return extra == null ? fechaCorta(d) : '${fechaCorta(d)} ($extra)';
        }).join(', ');
        return (
          titulo: _migrar ? tr('¿Cuándo fue la primera entrega?') : tr('¿Cuándo es el primer pago?'),
          ayuda: _migrar ? tr('Búscala en tu libreta.') : null,
          seguir: true,
          cuerpo: <Widget>[
            DropdownButtonFormField<int>(
              key: ValueKey<String>('primero-$_frecuencia-$_dias-$_primero-$sinElegir'),
              initialValue: sinElegir ? null : _primero.clamp(0, proximas.length - 1).toInt(),
              isExpanded: true,
              decoration: campo(_migrar ? tr('Primera entrega') : tr('Primer pago')),
              hint: sinElegir ? Text(tr('Elige la fecha')) : null,
              items: <DropdownMenuItem<int>>[
                for (int i = 0; i < proximas.length; i++)
                  DropdownMenuItem<int>(value: i, child: Text('${fechaCorta(proximas[i])} ${proximas[i].year}')),
              ],
              onChanged: (int? v) {
                if (v != null) {
                  _redibujar(() {
                    _primero = v;
                    _primeroPuesto = true;
                  });
                }
              },
            ),
            const SizedBox(height: 8),
            if (_migrar && !sinElegir && fechas.isNotEmpty)
              Text(tr('Fechas: {listaFechas} (hoy va por la {fechas}).', {'listaFechas': listaFechas, 'fechas': fechas.length}), style: t.textTheme.bodyMedium)
            else if (!_migrar)
              Text(tr('Fechas: {listaFechas}…', {'listaFechas': listaFechas}), style: t.textTheme.bodyMedium),
          ],
        );
      case _Q.cuantas:
        return (
          titulo: _porNumeros ? tr('¿Cuántos números tiene el san?') : tr('¿Cuántas personas son?'),
          ayuda: _porNumeros ? tr('De {minNumeros} a {numerosMaximos}.', {'minNumeros': _minNumeros, 'numerosMaximos': numerosMaximos}) : tr('Contándote a ti. De {minNumeros} a {numerosMaximos}.', {'minNumeros': _minNumeros, 'numerosMaximos': numerosMaximos}),
          seguir: true,
          cuerpo: <Widget>[
            CampoGrande(
              controlador: _porNumeros ? _numCtl : _cuantasCtl,
              etiqueta: _porNumeros ? tr('Números') : tr('Personas'),
              numero: true,
              error: _errorDe(_Q.cuantas),
              alEnviar: () => _enviar(_Q.cuantas),
              alCambiar: (String v) {
                final int n = int.tryParse(v.trim()) ?? 0;
                if (_porNumeros) {
                  _numeros = n;
                  _sincronizar();
                } else {
                  _participantes = n;
                }
                _redibujar(() {});
              },
            ),
          ],
        );
      case _Q.porFecha:
        _asegurarDuracion();
        return (
          titulo: tr('¿Cuántas fechas dura el san?'),
          ayuda: tr('La app te propone una. Cámbiala si quieres.'),
          seguir: true,
          cuerpo: _cuerpoDuracion(t),
        );
      case _Q.maximo:
        if (_aMano) return _preguntaMaximoAMano(t, c);
        final int tope = _porFecha >= 1 && _porFecha < 10 ? _porFecha : 10;
        return (
          titulo: tr('¿Cuántos números puede llevar una persona?'),
          ayuda: null,
          seguir: _maxPongo || _marca(_Q.maximo),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Hasta {contar}', {'contar': contar(_topeUsado, tr('número'), tr('números'))}), _porFecha > 10 ? tr('El máximo que se permite') : (modoReal ? tr('Con sorteo, cada persona lleva hasta {contar}.', {'contar': contar(_topeUsado, tr('número'), tr('números'))}) : tr('Lo que cobra una fecha')), !_maxPongo && !_topeTocado && _marca(_Q.maximo), () {
                _maxPongo = false;
                _topeTocado = false;
                _avanzar();
              }),
              _opcion(tr('Pongo otro máximo'), tr('Tú decides hasta cuántos'), _maxPongo, () {
                _redibujar(() {
                  _maxPongo = true;
                  _topeTocado = true;
                  if (_tope > tope) _tope = tope;
                });
              }),
            ]),
            if (_errorDe(_Q.maximo) != null) ErrorConIcono(_errorDe(_Q.maximo)!),
            if (_maxPongo) ...<Widget>[
              const SizedBox(height: 16),
              Grupo(
                margen: EdgeInsets.zero,
                hijos: <Widget>[
                  Fila(
                    titulo: tr('Tope de números por persona'),
                    fin: PasoContador(
                      valor: _topeUsado,
                      minimo: _minimoTope < tope ? _minimoTope : tope,
                      maximo: tope,
                      alCambiar: (int v) => _redibujar(() {
                        _tope = v;
                        _topeTocado = true;
                      }),
                    ),
                  ),
                ],
              ),
              if (_porFecha >= 1 && _topeUsado >= _porFecha)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    modoReal
                        ? tr('Con sorteo, cada persona lleva hasta {contar}. Para que alguien lleve más, el san tiene que ser con fechas a mano.', {'contar': contar(_porFecha, tr('número'), tr('números'))})
                        : tr('Una persona no puede llevar más números de los que se cobran en una fecha ({porFecha}).', {'porFecha': _porFecha}),
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
            ],
          ],
        );
      case _Q.reparte:
        return (
          titulo: tr('¿Quién reparte los números?'),
          ayuda: null,
          seguir: _marca(_Q.reparte),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Yo los asigno'), tr('Tú decides cuántos lleva cada quien'), _asigna == AsignaNumeros.organizadora && _marca(_Q.reparte), () {
                _asigna = AsignaNumeros.organizadora;
                _avanzar();
              }),
              _opcion(tr('Cada quien elige al entrar'), tr('Con el enlace del san'), _asigna == AsignaNumeros.cadaQuien && _marca(_Q.reparte), () {
                _asigna = AsignaNumeros.cadaQuien;
                _avanzar();
              }),
            ]),
          ],
        );
      case _Q.orden:
        if (_porNumeros) return _preguntaOrdenPorNumeros();
        return (
          titulo: tr('¿Cómo se decide quién cobra primero?'),
          ayuda: null,
          seguir: _marca(_Q.orden),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Que lo sortee la app'), tr('Automático y parejo para todos'), _orden == OrdenSan.sorteo && _marca(_Q.orden), () {
                _orden = OrdenSan.sorteo;
                _avanzar();
              }),
              _opcion(tr('Yo pongo las fechas'), tr('Ya tienen el orden hablado'),
                  _orden == OrdenSan.acuerdo || _orden == OrdenSan.papelitos, () {
                _orden = OrdenSan.acuerdo;
                _avanzar();
              }),
              _opcion(tr('Se rifa en cada entrega'), tr('No hay orden fijo: en cada fecha se rifa entre los que faltan'), _seRifa, () {
                _orden = OrdenSan.rifaCadaEntrega;
                _avanzar();
              }, ayuda: Ayudas.seRifa),
            ]),
          ],
        );
      case _Q.cuandoRifa:
        return (
          titulo: tr('¿Cuándo se rifa?'),
          ayuda: null,
          seguir: _marca(_Q.cuandoRifa) || (_cuando == CuandoRifa.diasAntes && !modoReal),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('Cuando se reúna el dinero'), tr('Todos le pagan a quien organiza, que después de la rifa le entrega al que salió'),
                  _cuando == CuandoRifa.alReunir && _marca(_Q.cuandoRifa), () {
                _cuando = CuandoRifa.alReunir;
                _avanzar();
              }),
              if (entradaVisible('rifaDiasAntes'))
                _opcion(tr('Unos días antes de cada fecha'), tr('Así cada quien le paga directo al que salió'),
                    _cuando == CuandoRifa.diasAntes, () {
                  // El servidor todavía no guarda cuándo se rifa: conectado, se queda «Cuando se reúna».
                  if (modoReal) {
                    hojaProximaEntrega(context);
                  } else {
                    _redibujar(() => _cuando = CuandoRifa.diasAntes);
                  }
                }),
            ]),
            if (_cuando == CuandoRifa.diasAntes && !modoReal) ...<Widget>[
              const SizedBox(height: 16),
              Grupo(
                margen: EdgeInsets.zero,
                hijos: <Widget>[
                  Fila(
                    titulo: tr('Días antes'),
                    fin: PasoContador(
                      valor: _diasAntes,
                      minimo: 1,
                      maximo: 7,
                      alCambiar: (int v) => _redibujar(() => _diasAntes = v),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      case _Q.aQuien:
        return (
          titulo: tr('¿A quién se le paga la cuota?'),
          ayuda: null,
          seguir: _marca(_Q.aQuien),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('A mí, y yo entrego'), tr('Tú recibes y le das a quien cobra'), _pagoVia == PagoVia.organizadora && _marca(_Q.aQuien), () {
                _pagoVia = PagoVia.organizadora;
                _avanzar();
              }),
              _opcion(tr('Directo a quien cobra'), tr('Cada quien le paga a la persona del turno'), _pagoVia == PagoVia.directo && _marca(_Q.aQuien), () {
                _pagoVia = PagoVia.directo;
                _avanzar();
              }),
            ]),
          ],
        );
      case _Q.comision:
        return (
          titulo: tr('¿Cobras comisión por organizar?'),
          ayuda: tr('Todo el mundo lo ve antes de entrar.'),
          seguir: _gananciaOn || _marca(_Q.comision),
          cuerpo: <Widget>[
            _grupoOpciones(<Widget>[
              _opcion(tr('No'), tr('Nadie cobra por organizar'), !_gananciaOn && _marca(_Q.comision), () {
                _gananciaOn = false;
                _avanzar();
              }),
              _opcion(tr('Sí'), tr('Un porcentaje de cada entrega'), _gananciaOn, () => _redibujar(() => _gananciaOn = true),
                  ayuda: Ayudas.ganancia),
            ]),
            if (_gananciaOn) ...<Widget>[
              const SizedBox(height: 16),
              Grupo(
                margen: EdgeInsets.zero,
                hijos: <Widget>[
                  Fila(
                    titulo: tr('Porcentaje de cada entrega'),
                    fin: PasoContador(
                      valor: _gananciaPct,
                      minimo: 1,
                      maximo: 10,
                      alCambiar: (int v) => _redibujar(() => _gananciaPct = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(_lineaGanancia, style: t.textTheme.bodyLarge),
            ],
          ],
        );
      case _Q.topePersonas:
        return (
          titulo: tr('Cambiar el tope de personas'),
          ayuda: null,
          seguir: true,
          cuerpo: _campoTopePersonas(t),
        );
      case _Q.fechaPreferida:
        return (
          titulo: tr('Cambiar la fecha preferida'),
          ayuda: null,
          seguir: true,
          cuerpo: <Widget>[_grupoOpciones(<Widget>[_filaPideFecha()])],
        );
      case _Q.misNumeros:
        return _preguntaMisNumeros();
      case _Q.resumen:
        return (
          titulo: _modoEditar ? tr('Editar el san') : tr('Así queda tu san'),
          ayuda: null,
          seguir: false,
          cuerpo: _modoEditar ? _cuerpoEditar(t) : _cuerpoResumen(t)
        );
    }
  }

  /// 0.43.0: «¿Cuántos números llevas tú?», con «Guardar y volver».
  ({String titulo, String? ayuda, List<Widget> cuerpo, bool seguir}) _preguntaMisNumeros() {
    final int escala = _escalaLlevo;
    final int llevo = _llevo;
    final int menos = anteriorCantidad(llevo, escala);
    final int mas = siguienteCantidad(llevo, escala);
    void poner(int u) => _redibujar(() => _llevoMitades = u * 2 ~/ escala);
    return (
      titulo: tr('¿Cuántos números llevas tú?'),
      ayuda: tr('Lo que pagas y lo que cobras sale de aquí. Podrás cambiarlo mientras no se haya hecho la rifa.'),
      seguir: true,
      cuerpo: <Widget>[
        CajaTuLlevas(
          child: BotonesContador(
            texto: cantidadCorta(llevo, escala),
            escala: escala,
            unidad: llevo <= escala ? tr('número') : tr('números'),
            tooltipMenos: tr('Uno menos'),
            tooltipMas: tr('Uno más'),
            alMenos: menos >= 1 ? () => poner(menos) : null,
            alMas: mas <= _maxLlevo ? () => poner(mas) : null,
          ),
        ),
        const SizedBox(height: 12),
        CuentasDeMisNumeros(
          moneda: _moneda,
          periodo: periodoDeCobro(_frecuencia.name, aMedida: _medida != null),
          unidades: llevo,
          valorNumero: _valorNumero,
          escala: escala,
          fechas: _cantidad,
        ),
      ],
    );
  }

  /// «Cambiar el nombre», «Cambiar la cuota»…: el título de una pregunta abierta desde el resumen.
  String _tituloDeCambio(_Q q, String propio) {
    switch (q) {
      case _Q.nombre:
        return tr('Cambiar el nombre');
      case _Q.modalidad:
        return tr('Cambiar el tipo de san');
      case _Q.cuota:
        return tr('Cambiar la cuota');
      case _Q.frecuencia:
        return tr('Cambiar cada cuánto se paga');
      case _Q.primero:
        return _migrar ? tr('Cambiar la primera entrega') : tr('Cambiar el primer pago');
      case _Q.cuantas:
        return _porNumeros ? tr('Cambiar cuántos números') : tr('Cambiar cuántas personas');
      case _Q.porFecha:
        return tr('Cambiar cuántas fechas dura');
      case _Q.maximo:
        return tr('Cambiar el máximo por persona');
      case _Q.reparte:
        return tr('Cambiar quién reparte los números');
      case _Q.orden:
        return tr('Cambiar quién cobra primero');
      case _Q.aQuien:
        return tr('Cambiar a quién se le paga');
      case _Q.comision:
        return tr('Cambiar la comisión');
      default:
        return propio;
    }
  }

  /// Baja la plantilla; solo si de verdad se descargó (no si falló o se cerró el diálogo «Guardar») se da por bajada.
  Future<void> _descargarModelo() async {
    final bool listo = modoReal
        ? await descargarConAviso(context, nombreDePlantilla, plantillaXlsx(), tipo: _tipoXlsx)
        : await descargarConAviso(context, 'Modelo MiSan.xlsx', modeloXlsx(), tipo: _tipoXlsx); // idiomas: no
    if (listo && mounted) _redibujar(() => _modeloBajado = true);
  }

  /// Semanal · Quincenal · Mensual; al elegir, aparece el control del día.
  List<Widget> _cuerpoFrecuencia(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final TextStyle suave = t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant);
    Widget chip(String texto, bool elegido, VoidCallback alTocar) => FilterChip(
          label: Text(texto),
          selected: elegido,
          showCheckmark: false,
          onSelected: (bool _) => alTocar(),
        );
    void elegir(Frecuencia f) => _cambiarCalendario(() {
          _frecuencia = f;
          _frecTocada = true;
        });
    return <Widget>[
      _grupoOpciones(<Widget>[
        _opcion(tr('Semanal'), tr('Un día fijo de la semana'), _frecTocada && _frecuencia == Frecuencia.semanal,
            () => elegir(Frecuencia.semanal)),
        _opcion(tr('Quincenal'), tr('Dos días fijos al mes'), _frecTocada && _frecuencia == Frecuencia.quincenal,
            () => elegir(Frecuencia.quincenal)),
        _opcion(tr('Mensual'), tr('Un día fijo del mes'), _frecTocada && _frecuencia == Frecuencia.mensual,
            () => elegir(Frecuencia.mensual)),
      ]),
      if (_frecTocada) ...<Widget>[
        const SizedBox(height: 24),
        if (_frecuencia == Frecuencia.quincenal) ...<Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              chip(tr('15 y 30'), _preset == 0, () => _cambiarCalendario(() => _preset = 0)),
              chip(tr('12 y 27'), _preset == 1, () => _cambiarCalendario(() => _preset = 1)),
              chip(tr('Otros días'), _preset == 2, () => _cambiarCalendario(() => _preset = 2)),
            ],
          ),
          if (_preset == 2) ...<Widget>[
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(child: DropdownDia(etiqueta: tr('Primer día'), valor: _otroA, alCambiar: (int v) => _cambiarCalendario(() => _otroA = v))),
                const SizedBox(width: 12),
                Expanded(child: DropdownDia(etiqueta: tr('Segundo día'), valor: _otroB, alCambiar: (int v) => _cambiarCalendario(() => _otroB = v))),
              ],
            ),
            if (!_diasOk) ErrorConIcono(tr('Los dos días deben ser distintos.')),
          ],
          const SizedBox(height: 8),
          Text(tr('Si el mes no tiene ese día, se paga el último día del mes.'), style: suave),
        ] else if (_frecuencia == Frecuencia.semanal)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (int d = 1; d <= 7; d++)
                chip(trx('día', _EstadoPantallaNuevoSan._diasCorto[d - 1]), _diaSemana == d, () => _cambiarCalendario(() => _diaSemana = d)),
            ],
          )
        else ...<Widget>[
          DropdownDia(etiqueta: tr('Día del mes'), valor: _diaMes, alCambiar: (int v) => _cambiarCalendario(() => _diaMes = v)),
          const SizedBox(height: 8),
          Text(tr('Si el mes no tiene ese día, se paga el último día del mes.'), style: suave),
        ],
      ],
    ];
  }
}
