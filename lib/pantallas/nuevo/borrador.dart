part of '../nuevo.dart';

/* tr() llega por las importaciones de ../nuevo.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// Lo escrito en «Nuevo san»: guardarlo, recuperarlo y empezar con lo que trae la calculadora o Excel.
extension _BorradorNuevoSan on _EstadoPantallaNuevoSan {
  Map<String, Object?>? _excelAJson() {
    final DatosExcel? d = _excel;
    return d == null ? null : listaExcelAJson(d);
  }

  void _leerExcelDeCampos(Map<String, Object?> c) {
    if (widget.excel != null) return;
    if (c['conExcel'] != true) return;
    try {
      _excelRestaurado = listaExcelDeJson(c['excel']! as Map<String, Object?>, migrar: _migrar);
    } catch (_) {
      _listaPerdida = true;
    }
  }

  /// Todo lo escrito o elegido, para guardarlo y volver al punto exacto.
  Map<String, Object?> _campos() => <String, Object?>{
        'pregunta': _q.name,
        'editando': _editando,
        'saltar': _saltar,
        'vistas': _vistas.toList(),
        'frecTocada': _frecTocada,
        'maxPongo': _maxPongo,
        'topeAMano': _topeAMano,
        'topeMano': _topeMano,
        'kVarios': _kVarios,
        'duracionTocada': _duracionTocada,
        'pideFecha': _pideFecha,
        'llevoMitades': _llevoMitades,
        'codigo': _codigo,
        'nombre': _nombre.text,
        'cuota': _cuota.text,
        'moneda': _moneda.codigo,
        'valor': _valor.text,
        'reparte': _reparte.text,
        'topePers': _topePers.text,
        'participantes': _participantes,
        'modalidad': _modalidad.name,
        'tope': _tope,
        'topeTocado': _topeTocado,
        'asigna': _asigna.name,
        'empezar': _empezar,
        'nFechas': _nFechas,
        'medios': _medios,
        'pagoVia': _pagoVia.name,
        'frecuencia': _frecuencia.name,
        'preset': _preset,
        'otroA': _otroA,
        'otroB': _otroB,
        'diaSemana': _diaSemana,
        'diaMes': _diaMes,
        'primero': _primero,
        'primeroPuesto': _primeroPuesto,
        'gracia': _gracia,
        'gananciaOn': _gananciaOn,
        'gananciaPct': _gananciaPct,
        'orden': _orden.name,
        'cuando': _cuando.name,
        'diasAntes': _diasAntes,
        'entranSolos': _entranSolos,
        'hayExtras': _hayExtras,
        'migrar': _migrar,
        'conExcel': _excel != null || _listaPerdida,
        if (_excelAJson() != null) 'excel': _excelAJson(),
        'mesExtra': _mesExtra,
        'extras': <Map<String, Object?>>[
          for (final _ExtraEditable e in _extras) <String, Object?>{'dia': e.dia, 'nombre': e.nombre.text},
        ],
      };

  /// Lo escrito sin el paso ni la clave: lo que cuenta para saber si ya se tocó algo.
  String _huella() {
    final Map<String, Object?> c = _campos()
      ..remove('pregunta')
      ..remove('editando')
      ..remove('vistas')
      ..remove('codigo');
    return jsonEncode(c);
  }

  void _aplicar(Map<String, Object?> c) {
    _codigo = (c['codigo'] as String?) ?? _codigo;
    _migrar = (c['migrar'] as bool?) ?? _migrar;
    _leerExcelDeCampos(c);
    final Object? pr = c['pregunta'];
    // Un borrador de antes del paso a paso (con «paso») abre en el resumen.
    _q = pr is String ? valorPorNombre(_Q.values, pr, _Q.queHacer) : (c.containsKey('paso') ? _Q.resumen : _Q.queHacer);
    _editando = (c['editando'] as bool?) ?? false;
    _saltar = (c['saltar'] as bool?) ?? false;
    _vistas
      ..clear()
      ..addAll(<String>[
        if (c['vistas'] is List<Object?>) for (final Object? v in c['vistas']! as List<Object?>) '$v',
        // Un borrador de antes: todo lo respondido cuenta como visto.
        if (!c.containsKey('vistas') && c.containsKey('paso')) for (final _Q q in _Q.values) q.name,
      ]);
    _frecTocada = (c['frecTocada'] as bool?) ?? (c.containsKey('paso'));
    _maxPongo = (c['maxPongo'] as bool?) ?? false;
    _topeAMano = (c['topeAMano'] as bool?) ?? false;
    _topeMano = (c['topeMano'] as int?) ?? _topeMano;
    _kVarios = (c['kVarios'] as bool?) ?? false;
    _duracionTocada = (c['duracionTocada'] as bool?) ?? false;
    _pideFecha = (c['pideFecha'] as bool?) ?? false;
    _llevoMitades = c['llevoMitades'] as int?;
    _nombre.text = (c['nombre'] as String?) ?? '';
    _cuota.text = (c['cuota'] as String?) ?? '';
    _moneda = Moneda.deCodigo(c['moneda'] as String?);
    _valor.text = (c['valor'] as String?) ?? _valor.text;
    _reparte.text = (c['reparte'] as String?) ?? _reparte.text;
    _topePers.text = (c['topePers'] as String?) ?? '';
    _participantes = (c['participantes'] as int?) ?? _participantes;
    _modalidad = valorPorNombre(ModalidadSan.values, c['modalidad'], _modalidad);
    _tope = (c['tope'] as int?) ?? _tope;
    _topeTocado = (c['topeTocado'] as bool?) ?? _topeTocado;
    _asigna = valorPorNombre(AsignaNumeros.values, c['asigna'], _asigna);
    _empezar = (c['empezar'] as int?) ?? _empezar;
    _nFechas = (c['nFechas'] as int?) ?? _nFechas;
    _medios = (c['medios'] as bool?) ?? _medios;
    _pagoVia = valorPorNombre(PagoVia.values, c['pagoVia'], _pagoVia);
    _frecuencia = valorPorNombre(Frecuencia.values, c['frecuencia'], _frecuencia);
    _preset = (c['preset'] as int?) ?? _preset;
    _otroA = (c['otroA'] as int?) ?? _otroA;
    _otroB = (c['otroB'] as int?) ?? _otroB;
    _diaSemana = (c['diaSemana'] as int?) ?? _diaSemana;
    _diaMes = (c['diaMes'] as int?) ?? _diaMes;
    _primero = (c['primero'] as int?) ?? _primero;
    _primeroPuesto = (c['primeroPuesto'] as bool?) ?? _primeroPuesto;
    _gracia = (c['gracia'] as int?) ?? _gracia;
    _gananciaOn = (c['gananciaOn'] as bool?) ?? _gananciaOn;
    _gananciaPct = ((c['gananciaPct'] as int?) ?? _gananciaPct).clamp(1, 10).toInt();
    _orden = valorPorNombre(OrdenSan.values, c['orden'], _orden);
    _cuando = valorPorNombre(CuandoRifa.values, c['cuando'], _cuando);
    _diasAntes = (c['diasAntes'] as int?) ?? _diasAntes;
    _entranSolos = (c['entranSolos'] as bool?) ?? _entranSolos;
    _hayExtras = (c['hayExtras'] as bool?) ?? _hayExtras;
    _mesExtra = (c['mesExtra'] as int?) ?? _mesExtra;
    _extras.clear();
    final Object? ex = c['extras'];
    if (ex is List<Object?>) {
      for (final Object? e in ex) {
        if (e is Map<Object?, Object?>) {
          _extras.add(_ExtraEditable((e['dia'] as int?) ?? 1, (e['nombre'] as String?) ?? ''));
        }
      }
    }
    _derivar();
  }

  /// Saca de lo guardado (valor, lo que se reparte y las fechas) cuántos números hay y cuántos cobran por fecha;
  /// y escribe los campos de las preguntas.
  void _derivar() {
    final int v = _valorNumero;
    final int r = _reparteValor;
    if (v > 0 && r > 0 && r % v == 0) {
      _numeros = r ~/ v;
      _kFecha = _nFechas > 0 && _numeros % _nFechas == 0 ? _numeros ~/ _nFechas : 1;
    }
    _numCtl.text = '$_numeros';
    _kCtl.text = '$_kFecha';
    _cuantasCtl.text = '$_participantes';
    _maxPongo = _maxPongo || _topeTocado;
    // «Varios» solo viene marcado si ya se respondió esa pregunta: el valor por defecto no cuenta.
    _kVarios = _kVarios || (_vistas.contains(_Q.porFecha.name) && _kFecha > 1);
  }

  /// Empieza con lo que se calculó: todos iguales, con esa cuota, frecuencia, primer cobro y comisión.
  void _ponerDeCalculadora(DatosCalculadora d) {
    _modalidad = ModalidadSan.igual;
    _moneda = d.moneda;
    _participantes = d.numeros.clamp(modoReal ? 2 : 3, numerosMaximos).toInt();
    _cuota.text = '${d.cuota}';
    _frecuencia = d.frecuencia;
    final List<int> dias = calendarioDeCalculadora(d.frecuencia, d.primerCobro).dias;
    switch (d.frecuencia) {
      case Frecuencia.semanal:
        _diaSemana = dias.first;
      case Frecuencia.mensual:
        _diaMes = dias.first;
      case Frecuencia.quincenal:
        if (dias[0] == 15 && dias[1] == 30) {
          _preset = 0;
        } else if (dias[0] == 12 && dias[1] == 27) {
          _preset = 1;
        } else {
          _preset = 2;
          _otroA = dias[0];
          _otroB = dias[1];
        }
    }
    final List<DateTime> prox = _proximas;
    final int i = prox.indexWhere((DateTime f) => f == DateTime(d.primerCobro.year, d.primerCobro.month, d.primerCobro.day));
    _primero = i < 0 ? 0 : i;
    _gananciaOn = d.comision > 0;
    if (d.comision > 0) _gananciaPct = d.comision;
  }

  /// Si en la lista de Excel va quien organiza (por su nombre): sus números salen de esa fila.
  bool _organizaEnLista(DatosExcel d) => d.yoFila != null;

  /// Empieza con lo que trajo Excel: por números, lo reparte quien organiza, el valor del número, cuántas
  /// fechas y cuántos números por fecha; y, si trae fechas, su calendario y su primer cobro. Lo demás
  /// (cuota, frecuencia, primer cobro si no hay fechas) se pide aquí, en los pasos de siempre.
  void _ponerDeExcel(DatosExcel d) {
    final San m = sanDeImportacion(d.filas, d.valor);
    final int esc = m.escala;
    _modalidad = ModalidadSan.porNumeros;
    _asigna = AsignaNumeros.organizadora;
    _medios = esc == 2;
    _valor.text = '${m.valorNumero}';
    final bool hayFechas = d.filas.any((FilaImportada f) => f.fecha != null);
    // Quien organiza lleva por lo menos un número: si no va en la lista, el cupo lo cuenta.
    int unidades = m.numeros + (_organizaEnLista(d) ? 0 : (d.misUnidades ?? esc));
    int porFecha = m.numerosPorFecha;
    // El cupo debe cuadrar justo con lo que hay (nada sobra ni falta): los números por fecha dividen el total.
    if (porFecha <= 0 || unidades % porFecha != 0) {
      porFecha = unidades % esc == 0 ? esc * tamanoDeFecha(unidades ~/ esc) : tamanoDeFecha(unidades);
    }
    _nFechas = (porFecha <= 0 ? 1 : (unidades ~/ porFecha)).clamp(1, 60).toInt();
    _reparte.text = '${m.valorNumero * unidades ~/ esc}';
    _topeTocado = true;
    _tope = (m.topeNumeros ~/ esc).clamp(1, 10).toInt();
    if (hayFechas && m.calendario != null) {
      final Calendario c = m.calendario!;
      _frecuencia = c.frecuencia;
      switch (c.frecuencia) {
        case Frecuencia.semanal:
          _diaSemana = c.dias.first;
        case Frecuencia.mensual:
          _diaMes = c.dias.first;
        case Frecuencia.quincenal:
          _preset = 2;
          _otroA = c.dias[0];
          _otroB = c.dias[1];
      }
      final DateTime? p = m.primerPago;
      final int i = p == null ? -1 : _proximas.indexWhere((DateTime f) => f == DateTime(p.year, p.month, p.day));
      _primero = i < 0 ? 0 : i;
      _primeroPuesto = i >= 0;
    }
  }

  /// Modo real: devuelve lo escrito que quedó en el navegador antes de recargar la página (si tiene
  /// menos de 24 horas).
  void _restaurarLocal() {
    try {
      final String crudo = cajaNegra.almacen.leer(claveBorradorNuevo) ?? '';
      if (crudo.isEmpty) return;
      final Object? m = jsonDecode(crudo);
      if (m is! Map<String, Object?>) return;
      final Object? hora = m['hora'];
      final Object? campos = m['campos'];
      if (hora is! int || campos is! Map<String, Object?>) return;
      final Duration edad = cajaNegra.ahora().difference(DateTime.fromMillisecondsSinceEpoch(hora));
      if (edad.isNegative || edad > const Duration(hours: 24)) return;
      _aplicar(campos);
      _ultimoGuardado = jsonEncode(_campos());
    } catch (_) {
      // Lo guardado no se pudo leer: se empieza en blanco.
    }
  }

  /// Modo real: deja lo escrito en el navegador (solo en este teléfono, nada va al servidor) en cada
  /// cambio, para recuperarlo si se recarga la página. Se borra al crear el san o al salir a propósito.
  void _guardarLocal({bool forzar = false}) {
    if (!forzar && _huella() == _inicial) return;
    final String ahora = jsonEncode(_campos());
    if (ahora == _ultimoGuardado) return;
    _ultimoGuardado = ahora;
    try {
      cajaNegra.almacen.guardar(
        claveBorradorNuevo,
        jsonEncode(<String, Object?>{
          'hora': cajaNegra.ahora().millisecondsSinceEpoch,
          'campos': jsonDecode(ahora),
        }),
      );
    } catch (_) {}
  }

  /// Guarda solo, sin botón: nace al primer dato distinto de los iniciales y sigue con cada cambio.
  void _persistir() {
    if (!mounted || _terminado || _modoEditar) return;
    if (modoReal) {
      _guardarLocal();
      return;
    }
    final String id = 'nuevo-$_codigo';
    final SinTerminar? ya = sinTerminar.de(id);
    if (ya == null && _huella() == _inicial) return;
    final String ahora = jsonEncode(_campos());
    if (ahora == _ultimoGuardado) return;
    _ultimoGuardado = ahora;
    final SinTerminar st = ya ??
        SinTerminar(id: id, origen: OrigenSinTerminar.nuevo, tocado: sinTerminar.hoy);
    st.nombre = _nombre.text.trim();
    final int pos = _lista().indexOf(_q);
    st.paso = _q == _Q.resumen ? 99 : (pos < 0 ? 0 : pos + 1);
    st.campos = _campos();
    sinTerminar.guardar(st);
  }

  /// Lo que se pregunta cuando ya viene algo hecho (calculadora o Excel): se ve solo lo que falta.
  void _precargar() {
    if (widget.inicial != null) {
      _vistas.addAll(<String>[
        for (final _Q q in _EstadoPantallaNuevoSan._ordenCompleto)
          if (q != _Q.nombre) q.name,
      ]);
      _frecTocada = true;
    } else if (_excel != null) {
      // Si Excel trae fechas, trae también cada cuánto se paga y el primer pago; si no, se preguntan.
      final bool hayFechas = _excel!.filas.any((FilaImportada f) => f.fecha != null);
      _vistas.addAll(<String>[
        for (final _Q q in <_Q>[
          _Q.modalidad,
          _Q.cuota,
          _Q.cuantas,
          _Q.maximo,
          _Q.reparte,
          if (hayFechas) _Q.frecuencia,
          if (hayFechas) _Q.primero,
          // 0.34.0: si todas las filas traen fecha y cada fecha suma lo mismo, eso es lo que cobra cada fecha.
          if (porFechaDeFilas(_excel!.filas) != null) _Q.porFecha,
        ])
          q.name,
      ]);
      _frecTocada = hayFechas;
    }
    if (_precargado) {
      _saltar = true;
      _kVarios = _kVarios || (_marca(_Q.porFecha) && _kFecha > 1);
      _q = _q == _Q.queHacer ? _primeraSinVer() : _q;
      _inicio = _q;
    }
  }
}
