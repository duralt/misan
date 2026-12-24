part of '../nuevo.dart';

/* tr() llega por las importaciones de ../nuevo.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// «Editar el san» (0.43.0): lo que tenía, lo que cambió, sus límites y guardarlo.
extension _EditarSan on _EstadoPantallaNuevoSan {
  bool get _modoEditar => widget.editar != null;

  String get _calendarioDeAhora => '${_frecuencia.name} $_dias';

  DateTime? get _primeroDelSan =>
      _primeroOriginal != null && _calendarioDeAhora == _calendarioOriginal ? _primeroOriginal : null;

  /// Con las fechas ya repartidas (ya hay cobros) solo se cambia el nombre.
  bool get _fechasRepartidas => widget.editar?.cobrosFijos?.any((List<Cobro> f) => f.isNotEmpty) ?? false;

  /// Las demás personas con cuenta, sin quien organiza. A todas les llega el aviso de un cambio, también a las
  /// invitadas que aún no aceptan.
  List<Participacion> get _conCuenta {
    final San san = widget.editar!;
    return <Participacion>[
      for (final Participacion p in san.participaciones)
        if (p.miembro != san.organizadora && !p.miembro.id.startsWith('miembro:')) p,
    ];
  }

  /// Cuántas de ellas ya entraron (aceptaron): las que nombra el recuadro.
  int get _otrosDentro =>
      _conCuenta.where((Participacion p) => !sanesReales.esInvitado(widget.editar!.id, p.miembro)).length;

  /// Lo más que lleva alguien (en unidades) y lo ya tomado.
  int get _maxLleva => widget.editar!.participaciones
      .fold(0, (int a, Participacion p) => p.numeros > a ? p.numeros : a);

  int get _minimoTope {
    if (!_modoEditar) return 1;
    final int escala = widget.editar!.escala;
    final int m = (_maxLleva + escala - 1) ~/ escala;
    return m < 1 ? 1 : m;
  }

  bool get _duracionSirve =>
      duracionesDe(_numeros).contains(_fechasPorNumeros) && _errorDe(_Q.porFecha) == null;

  /// Los límites contra lo que ya hay en el san: se ven antes de ir al servidor.
  String? _limiteDe(_Q q) {
    final San? san = widget.editar;
    if (san == null) return null;
    final int escala = san.escala;
    final int tomados = san.totalNumeros;
    switch (q) {
      case _Q.cuantas:
        if (_porNumeros && _numeros * escala < tomados) {
          return tr('Ya hay {cantidadTexto} {v1}: '
              'el san no puede tener menos.', {'cantidadTexto': cantidadTexto(tomados, escala), 'v1': tomados == escala ? tr('tomado') : tr('tomados')});
        }
        if (!_porNumeros && _participantes < tomados ~/ escala) {
          return tr('Ya son {contar}: el san no puede tener menos.', {'contar': contar(tomados ~/ escala, tr('persona'), tr('personas'))});
        }
        return null;
      case _Q.porFecha:
        // Con el sorteo de la app, cada quien cobra todos sus números el mismo día.
        if (_porNumeros && !_aMano && _porFecha > 0 && _porFecha * escala < _maxLleva) {
          return tr('Con esos cambios el san ya no cuadra con los números que ya tomaron.');
        }
        return null;
      case _Q.maximo:
        if (_porNumeros && !_sinTope && _topeUsado * escala < _maxLleva) {
          return tr('Alguien ya lleva {cantidadTexto}: el máximo no puede ser menor.', {'cantidadTexto': cantidadTexto(_maxLleva, escala)});
        }
        return null;
      default:
        return null;
    }
  }

  /// Llena las respuestas con lo que tiene el san y deja la pantalla en el resumen.
  void _ponerDeSan(San san) {
    final int escala = san.escala;
    _nombre.text = san.nombre;
    _modalidad = san.porNumeros ? ModalidadSan.porNumeros : ModalidadSan.igual;
    _medios = san.medios;
    _cuota.text = '${san.cuota}';
    _moneda = san.moneda;
    _valor.text = '${san.valorNumero}';
    final Calendario cal = san.calendario!;
    _frecuencia = cal.frecuencia;
    _frecTocada = true;
    switch (cal.frecuencia) {
      case Frecuencia.semanal:
        _diaSemana = cal.dias.first;
      case Frecuencia.mensual:
        _diaMes = cal.dias.first;
      case Frecuencia.quincenal:
        final List<int> d = cal.dias.length > 1 ? cal.dias : <int>[cal.dias.first, cal.dias.first];
        if (d[0] == 15 && d[1] == 30) {
          _preset = 0;
        } else if (d[0] == 12 && d[1] == 27) {
          _preset = 1;
        } else {
          _preset = 2;
          _otroA = d[0];
          _otroB = d[1];
        }
    }
    _primeroOriginal = san.primerPago;
    _calendarioOriginal = _calendarioDeAhora;
    _primero = _primeroOriginal == null ? 0 : _proximas.indexOf(_primeroOriginal!);
    if (san.porNumeros) {
      _numeros = san.numeros ~/ escala;
      final int porFecha = san.numerosPorFecha ~/ escala;
      _kFecha = porFecha < 1 ? 1 : porFecha;
      _kVarios = _kFecha > 1;
      _nFechas = _numeros ~/ _kFecha;
      _reparte.text = '${_valorNumero * _numeros}';
      _numCtl.text = '$_numeros';
      _kCtl.text = '$_kFecha';
    } else {
      _participantes = san.numeros ~/ escala;
      _cuantasCtl.text = '$_participantes';
    }
    _orden = san.orden;
    _pideFecha = san.pideFecha;
    if (san.porNumeros) {
      final int tope = san.topeNumeros ~/ escala < 1 ? 1 : san.topeNumeros ~/ escala;
      if (san.orden == OrdenSan.sorteo) {
        final int deFabrica = _kFecha > 10 ? 10 : _kFecha;
        final int usado = tope < _kFecha ? tope : _kFecha;
        _topeTocado = usado != deFabrica;
        _maxPongo = _topeTocado;
        _tope = usado;
      } else {
        _topeAMano = san.topeNumeros < san.numeros;
        _topeMano = tope;
      }
    }
    _topePers.text = san.topePersonas == null ? '' : '${san.topePersonas}';
    _gananciaOn = san.gananciaPct > 0;
    if (san.gananciaPct > 0) _gananciaPct = san.gananciaPct;
    _pagoVia = san.pagoVia;
    _gracia = san.gracia;
    _duracionTocada = true;
    _vistas.addAll(<String>[for (final _Q q in _Q.values) q.name]);
    _q = _Q.resumen;
    _inicio = _Q.resumen;
    _antes = datosEditables(_construirSan());
  }

  /// Lo que cambió, con las claves del servidor. Solo se calcula en el resumen (ahí las respuestas son válidas).
  Map<String, Object?> get _cambios => _q != _Q.resumen
      ? const <String, Object?>{}
      : cambiosDeEdicion(_antes, datosEditables(_construirSan()));

  /// Por qué «Guardar cambios» está apagado habiendo cambios (nulo si se puede).
  String? get _razonDeGuardar {
    if (_nombre.text.trim().isEmpty) return tr('Falta el nombre del san.');
    final Map<String, Object?> c = _cambios;
    if (c.length == 1 && c.containsKey('nombre')) return null;
    final String? limite = _errorDe(_Q.cuantas) ?? _errorDe(_Q.porFecha) ?? _errorDe(_Q.maximo) ?? _errorTopePersonas;
    if (limite != null) return limite;
    if (_porNumeros && _fechasPorNumeros < 2) {
      return tr('Así nadie ahorra: cada número cobraría lo mismo que paga. Elige cuántos cobran por fecha.');
    }
    return _paso1Ok && _diasOk ? null : tr('Revisa lo que falta antes de guardar.');
  }

  Future<void> _atrasAlEditar() async {
    if (_creando) return;
    if (_q != _Q.resumen) {
      _redibujar(() {
        final Map<String, Object?>? antes = _antesDeLaPregunta;
        if (antes != null) _aplicar(antes);
        _q = _Q.resumen;
        _editando = false;
      });
      return;
    }
    if (_cambios.isNotEmpty) {
      final bool? salir = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text(tr('¿Salir sin guardar los cambios?')),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Salir'))),
            FilledButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Seguir editando'))),
          ],
        ),
      );
      if (salir != true || !mounted) return;
    }
    volver(context, '/san/${widget.editar!.id}');
  }

  Future<void> _guardarCambios() async {
    if (_creando) return;
    final San san = widget.editar!;
    final Map<String, Object?> cambios = _cambios;
    if (cambios.isEmpty || _razonDeGuardar != null) return;
    final int otros = _conCuenta.length;
    if (otros > 0 && cambioQueAvisa(cambios)) {
      final bool? si = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          content: Text(
              tr('{v1}. '
              '¿Guardar los cambios?', {'v1': otros == 1 ? tr('Le llegará un aviso a 1 persona') : tr('Les llegará un aviso a {otros} personas', {'otros': otros})})),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Guardar'))),
          ],
        ),
      );
      if (si != true || !mounted || _creando) return;
    }
    _redibujar(() {
      _creando = true;
      _errorReal = null;
    });
    try {
      await editarSanReal(san.id, cambios);
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      _redibujar(() {
        _creando = false;
        _errorReal = e.sesionVencida ? null : e.mensaje;
      });
      if (e.funcionNoExiste) hojaProximaEntrega(context);
      return;
    } catch (_) {
      if (!mounted) return;
      _redibujar(() {
        _creando = false;
        _errorReal = tr('No pudimos guardar los cambios. Revisa tu conexión e inténtalo de nuevo.');
      });
      return;
    }
    if (!mounted) return;
    _terminado = true;
    // El aviso va después de volver: al cambiar de ruta se cierra el que esté a la vista.
    volver(context, '/san/${san.id}');
    avisar(context, tr('Cambios guardados.'));
  }

  List<Widget> _cuerpoEditar(ThemeData t) {
    final San san = widget.editar!;
    final ColoresMiSan k = context.col;
    final bool cerrado = _fechasRepartidas;
    final int otros = _otrosDentro;
    final String aviso = cerrado
        ? tr('Ya se repartieron las fechas: solo puedes cambiar el nombre.')
        : otros == 0
            ? tr('Todavía no ha entrado nadie más: puedes cambiar lo que quieras.')
            : otros == 1
                ? tr('Ya entró 1 persona. Si cambias la cuota o las fechas, le llega un aviso y puede salir si no está de acuerdo.')
                : tr('Ya entraron {otros} personas. Si cambias la cuota o las fechas, les llega un aviso y pueden salir si no están de acuerdo.', {'otros': otros});
    final DateTime? pp = _diasOk ? _primerPago : null;
    final int tomados = san.totalNumeros;
    final String yaHay = otros == 0 ? '' : tr(' · ya hay {cantidadSola} {v1}', {'cantidadSola': cantidadSola(tomados, san.escala), 'v1': tomados == san.escala ? tr('tomado') : tr('tomados')});
    // Un san con fechas a la medida no tiene calendario que cambiar.
    final bool aMedida = san.aMedida;
    Widget fija(String etiqueta, String valor) => Fila(
          titulo: etiqueta,
          estiloTitulo: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant, letterSpacing: 0),
          fin: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
            child: Text(valor, textAlign: TextAlign.end, style: t.textTheme.labelLarge!.copyWith(letterSpacing: 0)),
          ),
        );
    return <Widget>[
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: k.secundarioClaro, borderRadius: BorderRadius.circular(16)),
        child: Text(aviso, style: t.textTheme.bodyMedium!.copyWith(color: k.sobreSecundarioClaro)),
      ),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(tr('Toca una línea para cambiarla.'),
            style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          _filaResumen(tr('Nombre'), _nombre.text.trim(), _Q.nombre),
          if (!cerrado) ...<Widget>[
            _filaResumen(
                _porNumeros ? tr('Cada número') : tr('Cuota por persona'), _moneda.escribe(_porNumeros ? _valorNumero : _cuotaValor), _Q.cuota),
            if (aMedida)
              fija(tr('Se paga'), textoEnFechasAMedida(san.fechasCobro.length))
            else ...<Widget>[
              _filaResumen(tr('Se paga'), _cadaCuantoTexto, _Q.frecuencia),
              _filaResumen(tr('Primer pago'), pp == null ? '' : '${fechaCorta(pp)} ${pp.year}', _Q.primero),
            ],
            if (!aMedida)
              _filaResumen(_porNumeros ? tr('Números') : tr('Personas'),
                  _porNumeros ? '$_numeros$yaHay' : '$_participantes', _Q.cuantas),
            if (_porNumeros) ...<Widget>[
              if (!aMedida) _filaResumen(tr('Fechas'), '$_fechasPorNumeros', _Q.porFecha),
              if (!_aMano) _filaResumen(tr('Fecha preferida'), _pideFecha ? tr('Cada quien la dice') : tr('No se pregunta'), _Q.fechaPreferida),
              _filaResumen(tr('Máximo por persona'), _sinTope ? tr('Sin tope') : contar(_topeUsado, tr('número'), tr('números')), _Q.maximo),
              if (san.sabePersonas)
                _filaResumen(tr('Tope de personas'),
                    _topePersonas == null ? tr('Sin tope') : contar(_topePersonas!, tr('persona'), tr('personas')), _Q.topePersonas),
            ],
            if (!(_seRifa && _cuando == CuandoRifa.alReunir))
              _filaResumen(tr('Se le paga'), _pagoVia == PagoVia.organizadora ? tr('A ti') : tr('Directo a quien cobra'), _Q.aQuien),
            _filaResumen(tr('Comisión'), _gananciaOn ? '$_gananciaPct %' : tr('No'), _Q.comision),
          ],
        ],
      ),
      if (_errorReal != null) ...<Widget>[const SizedBox(height: 12), ErrorConIcono(_errorReal!)],
    ];
  }
}
