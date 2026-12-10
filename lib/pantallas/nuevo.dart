import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ayudas.dart';
import '../calculadora.dart';
import '../excel.dart' show DatosExcel, FilaImportada, miembroImportado, sanDeImportacion, tamanoDeFecha;
import '../datos.dart';
import '../real/acciones_reales.dart';
import '../real/caja_negra.dart' show cajaNegra, claveBorradorNuevo;
import '../real/conectado.dart';
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/ayuda.dart';
import '../widgets/barra.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/plus.dart';
import '../widgets/registro.dart';
import '../widgets/seleccion.dart';
import '../widgets/titulo_se_guarda.dart';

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
  /// [sinTerminarId]: el san sin terminar que se sigue; sin él, empieza uno en blanco.
  const PantallaNuevoSan({super.key, this.sinTerminarId, this.dentro = 1, this.restaurar = false, this.inicial, this.excel});

  /// Los números que se probaron en la calculadora: el san empieza con ellos (todos iguales).
  final DatosCalculadora? inicial;

  /// Modo real: la gente traída de Excel; el san se crea y se abre Armar con ella.
  final DatosExcel? excel;

  final String? sinTerminarId;

  /// Modo real: la página se recargó en medio de «Nuevo san»; se recupera lo escrito que quedó en el navegador.
  final bool restaurar;

  /// Cuánta gente está dentro (con quien organiza). Con más de una persona, la ganancia ya no se
  /// puede cambiar ([SanNuevo.puedeCambiarGanancia]).
  final int dentro;

  @override
  State<PantallaNuevoSan> createState() => _EstadoPantallaNuevoSan();
}

class _EstadoPantallaNuevoSan extends State<PantallaNuevoSan> {
  static const int _pasos = 3;
  static const List<String> _titulos = <String>['El san', 'Cuándo se paga', 'Orden y entrada'];
  static const List<String> _diasCorto = <String>['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

  final TextEditingController _nombre = TextEditingController();
  final TextEditingController _cuota = TextEditingController();
  final TextEditingController _valor = TextEditingController(text: '1000');
  final TextEditingController _reparte = TextEditingController(text: '100000');
  final TextEditingController _topePers = TextEditingController();
  int _paso = 0;
  int _participantes = 10;

  /// «Igual para todos» o «Por números».
  ModalidadSan _modalidad = ModalidadSan.igual;
  int _tope = 10;

  /// Mientras nadie toque el tope, vale lo que cobra una fecha (con máximo 10).
  bool _topeTocado = false;
  AsignaNumeros _asigna = AsignaNumeros.organizadora;

  /// 0 = en blanco, 1 = desde una plantilla (Plus).
  int _empezar = 0;
  int _nFechas = 10;
  bool _medios = false;
  PagoVia _pagoVia = PagoVia.directo;
  Frecuencia _frecuencia = Frecuencia.quincenal;

  /// 0 = «15 y 30», 1 = «12 y 27», 2 = «Otros días».
  int _preset = 0;
  int _otroA = 10;
  int _otroB = 25;
  int _diaSemana = 5;
  int _diaMes = 30;
  int _primero = 0;
  int _gracia = 2;
  bool _gananciaOn = false;
  int _gananciaPct = 5;
  OrdenSan _orden = OrdenSan.sorteo;
  CuandoRifa _cuando = CuandoRifa.alReunir;
  int _diasAntes = 2;
  bool _entranSolos = true;
  bool _hayExtras = false;
  int _mesExtra = 12;
  final List<_ExtraEditable> _extras = <_ExtraEditable>[];

  /// La clave del san que se crea; con ella nace su id «nuevo-<clave>».
  String _codigo = generarClave();
  late final String _inicial;
  String? _ultimoGuardado;
  bool _terminado = false;

  /// Modo real: «Crear san» ya llamó al servidor (un solo toque) y lo que respondió si falló.
  bool _creando = false;
  String? _errorReal;

  /// Modo real: crea el san en el servidor con UNA llamada y sigue a /armar o a la pantalla del san.
  Future<void> _crearReal(SanNuevo san) async {
    if (_creando) return;
    setState(() {
      _creando = true;
      _errorReal = null;
    });
    final NavigatorState nav = Navigator.of(context);
    try {
      final String id = await crearSanReal(san);
      _terminado = true;
      if (!mounted) return;
      final DatosExcel? ex = widget.excel;
      if (ex != null) {
        // Desde Excel: Armar se abre con esa gente puesta (lo que no cupo se dice).
        final List<String> avisos = <String>[];
        final Armado? a = armadoDeExcel(id, ex, avisos);
        if (a != null) {
          sanesReales.armadoPendiente[id] = a;
          nav.pushReplacementNamed('/armar', arguments: sanPorId(id));
          if (avisos.isNotEmpty) avisar(context, avisos.join(' '));
          return;
        }
      }
      // Por números (lo reparte quien organiza) y cuota igual: a poner la gente y las fechas.
      if (san.orden != OrdenSan.rifaCadaEntrega &&
          (!san.porNumeros || san.asignaNumeros == AsignaNumeros.organizadora)) {
        // Primero se elige cómo llenarlo: con un enlace o agregando a mano.
        nav.pushReplacementNamed('/llenar', arguments: sanPorId(id));
      } else {
        nav.pushReplacementNamed('/san/$id');
      }
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _creando = false;
        _errorReal = e.mensaje;
      });
    }
  }

  /// Todo lo escrito o elegido, para guardarlo y volver al punto exacto.
  Map<String, Object?> _campos() => <String, Object?>{
        'paso': _paso,
        'codigo': _codigo,
        'nombre': _nombre.text,
        'cuota': _cuota.text,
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
        'gracia': _gracia,
        'gananciaOn': _gananciaOn,
        'gananciaPct': _gananciaPct,
        'orden': _orden.name,
        'cuando': _cuando.name,
        'diasAntes': _diasAntes,
        'entranSolos': _entranSolos,
        'hayExtras': _hayExtras,
        'mesExtra': _mesExtra,
        'extras': <Map<String, Object?>>[
          for (final _ExtraEditable e in _extras) <String, Object?>{'dia': e.dia, 'nombre': e.nombre.text},
        ],
      };

  /// Lo escrito sin el paso ni la clave: lo que cuenta para saber si ya se tocó algo.
  String _huella() {
    final Map<String, Object?> c = _campos()
      ..remove('paso')
      ..remove('codigo');
    return jsonEncode(c);
  }

  T _enum<T extends Enum>(List<T> valores, Object? nombre, T otro) {
    for (final T v in valores) {
      if (v.name == nombre) return v;
    }
    return otro;
  }

  void _aplicar(Map<String, Object?> c) {
    _codigo = (c['codigo'] as String?) ?? _codigo;
    _paso = ((c['paso'] as int?) ?? 0).clamp(0, _pasos - 1);
    _nombre.text = (c['nombre'] as String?) ?? '';
    _cuota.text = (c['cuota'] as String?) ?? '';
    _valor.text = (c['valor'] as String?) ?? _valor.text;
    _reparte.text = (c['reparte'] as String?) ?? _reparte.text;
    _topePers.text = (c['topePers'] as String?) ?? '';
    _participantes = (c['participantes'] as int?) ?? _participantes;
    _modalidad = _enum(ModalidadSan.values, c['modalidad'], _modalidad);
    _tope = (c['tope'] as int?) ?? _tope;
    _topeTocado = (c['topeTocado'] as bool?) ?? _topeTocado;
    _asigna = _enum(AsignaNumeros.values, c['asigna'], _asigna);
    _empezar = (c['empezar'] as int?) ?? _empezar;
    _nFechas = (c['nFechas'] as int?) ?? _nFechas;
    _medios = (c['medios'] as bool?) ?? _medios;
    _pagoVia = _enum(PagoVia.values, c['pagoVia'], _pagoVia);
    _frecuencia = _enum(Frecuencia.values, c['frecuencia'], _frecuencia);
    _preset = (c['preset'] as int?) ?? _preset;
    _otroA = (c['otroA'] as int?) ?? _otroA;
    _otroB = (c['otroB'] as int?) ?? _otroB;
    _diaSemana = (c['diaSemana'] as int?) ?? _diaSemana;
    _diaMes = (c['diaMes'] as int?) ?? _diaMes;
    _primero = (c['primero'] as int?) ?? _primero;
    _gracia = (c['gracia'] as int?) ?? _gracia;
    _gananciaOn = (c['gananciaOn'] as bool?) ?? _gananciaOn;
    _gananciaPct = ((c['gananciaPct'] as int?) ?? _gananciaPct).clamp(1, 10).toInt();
    _orden = _enum(OrdenSan.values, c['orden'], _orden);
    _cuando = _enum(CuandoRifa.values, c['cuando'], _cuando);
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
  }

  @override
  void initState() {
    super.initState();
    final DatosCalculadora? calc = widget.inicial;
    if (calc != null) _ponerDeCalculadora(calc);
    if (widget.excel != null) _ponerDeExcel(widget.excel!);
    _inicial = _huella();
    if (modoReal && widget.restaurar) _restaurarLocal();
    // Lo que llegó ya puesto desde la calculadora se guarda de una vez: si la página se recarga antes de que la
    // persona toque algo, no se pierde (antes solo se guardaba lo distinto de lo inicial).
    if (modoReal && calc != null && !widget.restaurar) _guardarLocal(forzar: true);
    final String? id = widget.sinTerminarId;
    final SinTerminar? st = id == null ? null : sinTerminar.de(id);
    if (st != null && st.origen == OrigenSinTerminar.nuevo) {
      try {
        _aplicar(st.campos);
        _ultimoGuardado = jsonEncode(_campos());
        WidgetsBinding.instance.addPostFrameCallback((Duration _) {
          if (mounted) sinTerminar.abrir(st.id);
        });
      } catch (_) {
        // Lo guardado no se pudo leer: se empieza en blanco.
      }
    }
  }

  /// Empieza con lo que se calculó: todos iguales, con esa cuota, frecuencia, primer cobro y comisión.
  void _ponerDeCalculadora(DatosCalculadora d) {
    _modalidad = ModalidadSan.igual;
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
    if (!mounted || _terminado) return;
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
    st.paso = _paso;
    st.campos = _campos();
    sinTerminar.guardar(st);
  }

  @override
  void dispose() {
    // Salir de esta pantalla (a propósito o porque el san ya se creó) borra lo guardado para la recarga.
    if (modoReal) {
      try {
        cajaNegra.almacen.guardar(claveBorradorNuevo, '');
      } catch (_) {}
    }
    sinTerminar.cerrar();
    for (final _ExtraEditable e in _extras) {
      e.nombre.dispose();
    }
    _topePers.dispose();
    _nombre.dispose();
    _cuota.dispose();
    _valor.dispose();
    _reparte.dispose();
    super.dispose();
  }

  int get _cuotaValor => int.tryParse(_cuota.text.trim()) ?? 0;

  bool get _porNumeros => _modalidad == ModalidadSan.porNumeros;

  /// En un san por números el orden se arma después: por dentro es siempre el sorteo.
  OrdenSan get _ordenUsado => _porNumeros ? OrdenSan.sorteo : _orden;

  bool get _seRifa => _ordenUsado == OrdenSan.rifaCadaEntrega;

  /// Con la rifa al reunir el dinero, todos le pagan a la organizadora.
  PagoVia get _via =>
      _seRifa && _cuando == CuandoRifa.alReunir ? PagoVia.organizadora : _pagoVia;

  /// «De cada entrega de RD$20,000 se descuentan RD$1,000. En todo el san ganas RD$9,000.»
  String get _lineaGanancia {
    final int entrega =
        _porNumeros ? _valorNumero * _cantidad * _porFecha : _cuotaValor * _participantes;
    final int cada = entrega * _gananciaPct ~/ 100;
    final int fechas = _cantidad < 1 ? 1 : _cantidad;
    return 'De cada entrega de ${rd(entrega)} se descuentan ${rd(cada)}. '
        'En todo el san, tu comisión es ${rd(cada * (fechas - 1))}.';
  }

  int get _valorNumero => int.tryParse(_valor.text.trim()) ?? 0;

  int get _reparteValor => int.tryParse(_reparte.text.trim()) ?? 0;

  /// Las cuentas de «por números»: cuánto paga cada número, cuánto se reparte y cuántas fechas.
  CuentasPorNumeros get _cuentas => cuentasPorNumeros(
      _valorNumero, _reparteValor, _nFechas,
      medios: _medios);

  /// Una sola regla (la de [SanNuevo.puedeCambiarGanancia]): solo mientras no haya nadie dentro.
  bool get _puedeCambiarGanancia => puedeCambiarGananciaCon(widget.dentro);

  /// Números que cobran en cada fecha (0 si las cuentas no cuadran).
  int get _porFecha => _cuentas.porFecha;

  /// El tope que se usa: el que eligió la persona, o lo que cobra una fecha (con máximo 10).
  int get _topeUsado {
    final int f = _porFecha;
    // Nadie lleva más números de los que se cobran en una fecha.
    if (_topeTocado) return f >= 1 && _tope > f ? f : _tope;
    return f < 1 ? _tope : (f > 10 ? 10 : f);
  }

  /// Cuántas fechas y cuántas cuotas: en «por números» son las fechas de cobro.
  int get _cantidad => _porNumeros ? _nFechas : _participantes;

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

  /// El cupo (fechas × números por fecha) debe repartirse exacto; misma guarda que el modelo.
  bool get _paso1Ok =>
      _nombre.text.trim().isNotEmpty &&
      (_porNumeros ? _cuentas.cuadra && !_cupoGrande && _errorTopePersonas == null : _cuotaValor > 0);

  /// El tope de personas escrito (nulo si está vacío o no es número).
  int? get _topePersonas => int.tryParse(_topePers.text.trim());

  /// Hasta cuántas personas caben: una por número (dos con medios), y nunca más de 100.
  int get _maxPersonas {
    final int caben = _nFechas * _porFecha * (_medios ? 2 : 1);
    return caben < 100 ? caben : 100;
  }

  /// Solo en modo real y por números; vacío = sin tope.
  String? get _errorTopePersonas {
    if (!modoReal || !_porNumeros || !_cuentas.cuadra || _topePers.text.trim().isEmpty) return null;
    final int? v = _topePersonas;
    if (v == null || v < 2 || v > _maxPersonas) return 'El tope de personas va de 2 a $_maxPersonas';
    return null;
  }

  /// Por números: fechas × números de cada fecha pasa del tope de un san.
  bool get _cupoGrande => _porNumeros && _cuentas.cuadra && _nFechas * _porFecha > numerosMaximos;

  /// Las próximas fechas del calendario contando desde hoy.
  List<DateTime> get _proximas => fechasDePago(_calendario, hoy, 8);

  DateTime get _primerPago => _proximas[_primero.clamp(0, 7)];

  void _cambiarCalendario(VoidCallback cambio) {
    setState(() {
      cambio();
      _primero = 0;
    });
  }

  bool get _puedeSeguir {
    if (_paso == 0) return _empezar == 0 && _paso1Ok;
    if (_paso == 1) return _diasOk;
    return _paso1Ok && _diasOk;
  }

  /// Por qué «Seguir» está apagado: una sola razón, la primera que falta.
  String? get _razonDeNoSeguir {
    if (_puedeSeguir) return null;
    if (_paso == 1) return _dias.isEmpty ? 'Falta elegir los días de cobro.' : 'Revisa los días de cobro.';
    if (_nombre.text.trim().isEmpty) return 'Falta el nombre del san.';
    if (!_porNumeros && _cuotaValor <= 0) return 'Falta la cuota.';
    if (_paso == 0 && _empezar != 0) return null;
    if (_paso == 0 && _porNumeros && !_cuentas.cuadra) return 'Las cuentas todavía no cuadran.';
    return null;
  }

  void _seguir() {
    if (_paso < _pasos - 1) {
      setState(() => _paso++);
      return;
    }
    final SanNuevo san = SanNuevo(
      nombre: _nombre.text.trim(),
      cuota: _porNumeros ? _valorNumero : _cuotaValor,
      participantes: _cantidad,
      calendario: _calendario,
      primerPago: _primerPago,
      organiza: yo,
      orden: _ordenUsado,
      cuandoRifa: _cuando,
      diasAntesRifa: _diasAntes,
      entranSolos: _entranSolos,
      gracia: _gracia,
      codigo: _codigo,
      modalidad: _modalidad,
      pagoVia: _via,
      gananciaPct: _gananciaOn ? _gananciaPct : 0,
      dentro: widget.dentro,
      topeNumeros: _porNumeros ? _topeUsado * (_medios ? 2 : 1) : 1,
      numerosPorFecha: _porNumeros ? _porFecha * (_medios ? 2 : 1) : 1,
      asignaNumeros: _asigna,
      medios: _porNumeros && _medios,
      topePersonas: modoReal && _porNumeros ? _topePersonas : null,
    );
    if (modoReal) {
      _crearReal(san);
      return;
    }
    _terminado = true;
    if (_porNumeros && _asigna == AsignaNumeros.organizadora) {
      // Sigue como «sin terminar»: ahora lo guarda /armar, con el san en formación.
      final SinTerminar st = sinTerminar.de('nuevo-$_codigo') ??
          SinTerminar(id: 'nuevo-$_codigo', origen: OrigenSinTerminar.nuevo, tocado: sinTerminar.hoy);
      st.nombre = san.nombre;
      st.paso = _pasos - 1;
      st.campos = _campos();
      st.sanNuevo = sanNuevoAJson(san);
      sinTerminar.guardar(st);
      Navigator.of(context).pushReplacementNamed('/armar', arguments: sanEnFormacion(san));
      return;
    }
    sinTerminar.borrar('nuevo-$_codigo');
    Navigator.of(context).pushReplacementNamed('/invitar', arguments: san);
  }

  /// Crea el san desde una plantilla: con «La organizadora» abre /asignar; si no, /invitar.
  void _usarPlantilla(PlantillaSan p) {
    // Crear el san desde una plantilla también termina este borrador.
    _terminado = true;
    sinTerminar.borrar('nuevo-$_codigo');
    if (p.porNumeros && p.asigna == AsignaNumeros.organizadora) {
      Navigator.of(context)
          .pushReplacementNamed('/armar', arguments: estado.sanDesdePlantilla(p));
    } else {
      Navigator.of(context)
          .pushReplacementNamed('/invitar', arguments: estado.invitacionDesdePlantilla(p));
    }
  }

  void _atras() {
    if (_paso > 0) {
      setState(() => _paso--);
    } else {
      final bool podia = Navigator.of(context).canPop();
      final bool guardado = sinTerminar.de('nuevo-$_codigo') != null;
      volver(context, '/inicio');
      if (!podia && guardado) avisar(context, 'Quedó guardado. Lo sigues cuando quieras.');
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

  /// Una fila de «Las cuentas» con un monto en RD\$ que se escribe a la derecha.
  Widget _filaMonto(String titulo, TextEditingController c, Key llave) {
    return Fila(
      titulo: titulo,
      fin: SizedBox(
        width: 128,
        child: TextField(
          key: llave,
          controller: c,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.end,
          inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(prefixText: 'RD\$ ', isDense: true),
          onChanged: (String _) => setState(() {}),
        ),
      ),
    );
  }

  // ---------- Paso 1: el san ----------

  List<Widget> _pasoSan(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final DateTime ultimo = fechasDePago(_calendario, _primerPago, _cantidad).last;
    final String termina = 'termina el ${fechaCorta(ultimo)} ${ultimo.year}';
    final String linea;
    if (_porNumeros) {
      final CuentasPorNumeros cu = _cuentas;
      linea = cu.cuadra ? fraseDeCuentas(cu) : '';
    } else {
      final int entrega = _cuotaValor * _participantes;
      linea = entrega > 0 ? 'Cada turno recibe ${rd(entrega)} · $termina' : 'El san $termina';
    }
    final bool soloEnBlanco =
        modoReal && !entradaVisible('plantilla') && !entradaVisible('excel') && !entradaVisible('foto');
    final List<Widget> empezar = <Widget>[
      Semantics(
        header: true,
        child: Text('Empezar', style: t.textTheme.titleMedium),
      ),
      const SizedBox(height: 8),
      Grupo(
        margen: EdgeInsets.zero,
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.ronda,
            titulo: 'En blanco',
            elegida: _empezar == 0,
            alTocar: () => setState(() => _empezar = 0),
          ),
          if (entradaVisible('plantilla'))
          OpcionSeleccion(
            icono: IconoMiSan.libreta,
            titulo: 'Desde una plantilla',
            elegida: _empezar == 1,
            alTocar: () {
              if (modoReal) {
                hojaProximaEntrega(context);
              } else {
                setState(() => _empezar = 1);
              }
            },
          ),
          if (entradaVisible('excel'))
          OpcionSeleccion(
            icono: IconoMiSan.documento,
            titulo: 'Desde Excel',
            plus: true,
            elegida: false,
            alTocar: () {
              if (modoReal) {
                Navigator.of(context).pushNamed('/importar');
              } else {
                requierePlus(context, () => Navigator.of(context).pushNamed('/importar'), sanId: 'nuevo');
              }
            },
          ),
          if (entradaVisible('foto'))
          OpcionSeleccion(
            icono: IconoMiSan.comprobante,
            titulo: 'Desde una foto',
            plus: true,
            elegida: false,
            alTocar: () {
              if (modoReal) {
                hojaProximaEntrega(context);
              } else {
                requierePlus(context, () => Navigator.of(context).pushNamed('/foto'), sanId: 'nuevo');
              }
            },
          ),
        ],
      ),
    ];
    if (_empezar == 1) {
      final List<PlantillaSan> plantillas = estado.plantillas;
      return <Widget>[
        ...empezar,
        const SizedBox(height: 16),
        if (plantillas.isEmpty)
          Text(
            'Todavía no tienes plantillas. Guárdala desde el menú ⋮ de un san.',
            style: t.textTheme.bodyLarge,
          )
        else
          Grupo(
            margen: EdgeInsets.zero,
            hijos: <Widget>[
              for (final PlantillaSan p in plantillas)
                Fila(
                  titulo: p.nombre,
                  subtitulo: p.detalle,
                  flecha: true,
                  alTocar: () => _usarPlantilla(p),
                ),
            ],
          ),
      ];
    }
    return <Widget>[
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('Calcula el san antes de crearlo', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
      const SizedBox(height: 24),
      // Conectado y sin plantilla, Excel ni foto, «En blanco» es la única opción: no hay nada que decidir.
      if (!soloEnBlanco) ...<Widget>[
        ...empezar,
        const SizedBox(height: 24),
      ],
      Semantics(
        header: true,
        child: Text('¿Cómo es este san?', style: t.textTheme.titleMedium),
      ),
      const SizedBox(height: 8),
      Grupo(
        margen: EdgeInsets.zero,
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.persona,
            titulo: 'Igual para todos',
            detalle: 'Todos pagan la misma cuota y cada quien cobra en su fecha.',
            ayuda: Ayudas.igualParaTodos,
            elegida: !_porNumeros,
            alTocar: () => setState(() => _modalidad = ModalidadSan.igual),
          ),
          OpcionSeleccion(
            icono: IconoMiSan.sorteo,
            titulo: 'Por números',
            detalle:
                'Cada quien lleva los números que quiera; en una misma fecha pueden cobrar varios.',
            ayuda: Ayudas.porNumeros,
            elegida: _porNumeros,
            alTocar: () => setState(() => _modalidad = ModalidadSan.porNumeros),
          ),
        ],
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _nombre,
        textCapitalization: TextCapitalization.sentences,
        decoration: campo('Nombre del san'),
        inputFormatters: <TextInputFormatter>[LengthLimitingTextInputFormatter(60)], // límite del servidor
        textInputAction: TextInputAction.done,
        // Enter hace lo mismo que el botón de seguir.
        onSubmitted: (String _) {
          if (_puedeSeguir) _seguir();
        },
        onChanged: (String _) => setState(() {}),
      ),
      const SizedBox(height: 16),
      if (_porNumeros) ...<Widget>[
        Grupo(
          titulo: 'Las cuentas',
          margen: EdgeInsets.zero,
          hijos: <Widget>[
            _filaMonto('Cada número paga (por fecha)', _valor, const Key('cuota-numero')),
            _filaMonto('En cada fecha se reparten', _reparte, const Key('reparte-fecha')),
            Fila(
              titulo: 'Fechas de pago',
              fin: PasoContador(
                valor: _nFechas,
                minimo: 2,
                maximo: 60,
                alCambiar: (int v) => setState(() => _nFechas = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Lo mínimo que se puede llevar', style: t.textTheme.bodyLarge),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      key: const Key('minimo-numero'),
                      segments: const <ButtonSegment<bool>>[
                        ButtonSegment<bool>(value: false, label: Text('Un número')),
                        ButtonSegment<bool>(value: true, label: Text('Medio número')),
                      ],
                      selected: <bool>{_medios},
                      showSelectedIcon: false,
                      onSelectionChanged: (Set<bool> s) => setState(() => _medios = s.first),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_cupoGrande)
          const ErrorConIcono('Un san puede tener de 2 a $numerosMaximos números. Baja las fechas o lo que se reparte en cada una.')
        else if (_cuentas.error != null)
          ErrorConIcono(_cuentas.error!)
        else if (_cuentas.cuadra)
          Semantics(
            liveRegion: true,
            child: Text(linea, style: t.textTheme.bodyLarge!.copyWith(color: c.onSurface)),
          ),
        if (modoReal) ...<Widget>[
          const SizedBox(height: 16),
          TextField(
            key: const Key('tope-personas'),
            controller: _topePers,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo('Tope de personas (opcional)', errorText: _errorTopePersonas),
            onChanged: (String _) => setState(() {}),
          ),
          const SizedBox(height: 4),
          Text('Si lo dejas vacío, el san se llena cuando se repartan todos los números.',
              style: t.textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant)),
        ],
        const SizedBox(height: 16),
        Grupo(
          margen: EdgeInsets.zero,
          hijos: <Widget>[
            Fila(
              titulo: 'Tope de números por persona',
              fin: PasoContador(
                valor: _topeUsado,
                minimo: 1,
                maximo: _porFecha >= 1 && _porFecha < 10 ? _porFecha : 10,
                alCambiar: (int v) => setState(() {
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
              _topeTocado && _tope > _porFecha
                  ? 'El máximo por persona bajó a $_porFecha: es lo que se cobra en una fecha.'
                  : 'Una persona no puede llevar más números de los que se cobran en una fecha ($_porFecha).',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text('¿Quién decide cuántos números lleva cada quien?',
              style: t.textTheme.titleMedium),
        ),
        const SizedBox(height: 8),
        Grupo(
          margen: EdgeInsets.zero,
          sangria: 72,
          hijos: <Widget>[
            OpcionSeleccion(
              icono: IconoMiSan.persona,
              titulo: 'Quien organiza',
              detalle: 'Tú asignas los números de cada persona y MiSan te ayuda a cuadrar.',
              elegida: _asigna == AsignaNumeros.organizadora,
              alTocar: () => setState(() => _asigna = AsignaNumeros.organizadora),
            ),
            OpcionSeleccion(
              icono: IconoMiSan.invitacion,
              titulo: 'Cada quien al entrar',
              detalle: 'Cada invitado escoge cuántos lleva, hasta el tope.',
              elegida: _asigna == AsignaNumeros.cadaQuien,
              alTocar: () => setState(() => _asigna = AsignaNumeros.cadaQuien),
            ),
          ],
        ),
      ] else ...<Widget>[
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
              titulo: modoReal ? '¿Cuántas personas?' : 'Participantes',
              fin: PasoContador(
                valor: _participantes,
                // Conectado, el servidor admite desde 2; la maqueta sigue desde 3 (sus muestras y pruebas).
                minimo: modoReal ? 2 : 3,
                maximo: numerosMaximos,
                alCambiar: (int v) => setState(() => _participantes = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(modoReal ? 'De 2 a $numerosMaximos personas. Cada una lleva un número.' : 'De 3 a $numerosMaximos números',
            style: t.textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant)),
      ],
      if (!_porNumeros) ...<Widget>[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(linea, style: t.textTheme.bodyLarge!.copyWith(color: c.onSurface)),
        ),
      ],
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
      if (entradaVisible('pagosExtra')) ...<Widget>[
      const SizedBox(height: 24),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          MergeSemantics(
            child: Fila(
              titulo: 'Hay meses con pagos extra',
              // El servidor todavía no guarda los pagos extra: conectado, abre «llega en la próxima entrega».
              fin: Switch(
                value: _hayExtras,
                onChanged: modoReal ? (bool _) => hojaProximaEntrega(context) : _activarExtras,
              ),
            ),
          ),
        ],
      ),
      ],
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
            fin: PasoContador(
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
      const SizedBox(height: 24),
      Grupo(
        margen: EdgeInsets.zero,
        hijos: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: MergeSemantics(
                  child: Fila(
                    titulo: 'Quien organiza cobra una comisión',
                    subtitulo: !_puedeCambiarGanancia
                        ? 'Ya hay gente dentro: no se puede cambiar.'
                        : (_gananciaOn ? null : 'Sin comisión: nadie cobra por organizar.'),
                    fin: _puedeCambiarGanancia
                        ? Switch(
                            value: _gananciaOn,
                            onChanged: (bool v) => setState(() => _gananciaOn = v))
                        : Text(_gananciaOn ? '$_gananciaPct %' : 'Sin comisión',
                            style: t.textTheme.bodyLarge),
                  ),
                ),
              ),
              const BotonAyuda(Ayudas.ganancia),
              const SizedBox(width: 4),
            ],
          ),
          if (_gananciaOn && _puedeCambiarGanancia)
            Fila(
              titulo: 'Porcentaje de cada entrega',
              fin: PasoContador(
                valor: _gananciaPct,
                minimo: 1,
                maximo: 10,
                alCambiar: (int v) => setState(() => _gananciaPct = v),
              ),
            ),
        ],
      ),
      if (_gananciaOn) ...<Widget>[
        const SizedBox(height: 8),
        Text(_lineaGanancia, style: t.textTheme.bodyLarge),
        const SizedBox(height: 4),
        Text('Todo el mundo lo ve antes de entrar.', style: suave),
      ],
    ];
  }

  // ---------- Paso 3: orden y entrada ----------

  List<Widget> _pasoOrden(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    return <Widget>[
      if (_porNumeros) ...<Widget>[
        Semantics(header: true, child: Text('El orden', style: t.textTheme.titleMedium)),
        const SizedBox(height: 8),
        Text(
          _asigna == AsignaNumeros.organizadora
              ? 'El orden lo armas en el paso siguiente: pones a quien pidió turno y MiSan sortea a los demás.'
              : 'Cuando se llene el cupo, MiSan sortea las fechas y guarda una clave para comprobarlo.',
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ] else ...<Widget>[
        Text('¿Cómo se decide el orden?', style: t.textTheme.titleMedium),
        const SizedBox(height: 8),
        Grupo(
          margen: EdgeInsets.zero,
          sangria: 72,
          hijos: <Widget>[
            OpcionSeleccion(
              icono: IconoMiSan.sorteo,
              titulo: 'Sorteo en la app',
              detalle:
                  'Un solo sorteo al inicio: cada quien sabe su fecha desde el primer día. MiSan guarda una clave para comprobarlo.',
              elegida: _orden == OrdenSan.sorteo,
              alTocar: () => setState(() => _orden = OrdenSan.sorteo),
            ),
            OpcionSeleccion(
              icono: IconoMiSan.libreta,
              titulo: 'Ya tienen el orden',
              detalle: 'Con papelitos, de acuerdo o como lo decidan: tú lo anotas.',
              elegida: _orden == OrdenSan.acuerdo || _orden == OrdenSan.papelitos,
              alTocar: () => setState(() => _orden = OrdenSan.acuerdo),
            ),
            OpcionSeleccion(
              icono: IconoMiSan.ronda,
              titulo: 'Se rifa en cada entrega',
              detalle: 'No hay orden fijo: en cada fecha se rifa entre los que faltan por cobrar.',
              ayuda: Ayudas.seRifa,
              elegida: _seRifa,
              alTocar: () => setState(() => _orden = OrdenSan.rifaCadaEntrega),
            ),
          ],
        ),
      ],
      if (_seRifa) ...<Widget>[
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text('¿Cuándo se rifa?', style: t.textTheme.titleMedium),
        ),
        const SizedBox(height: 8),
        Grupo(
          margen: EdgeInsets.zero,
          sangria: 72,
          hijos: <Widget>[
            OpcionSeleccion(
              icono: IconoMiSan.cuenta,
              titulo: 'Cuando se reúna el dinero',
              detalle: 'Todos le pagan a quien organiza, que después de la rifa le entrega al que salió.',
              elegida: _cuando == CuandoRifa.alReunir,
              alTocar: () => setState(() => _cuando = CuandoRifa.alReunir),
            ),
            if (entradaVisible('rifaDiasAntes'))
            OpcionSeleccion(
              icono: IconoMiSan.recordatorio,
              titulo: 'Unos días antes de cada fecha',
              detalle: 'Así cada quien le paga directo al que salió.',
              elegida: _cuando == CuandoRifa.diasAntes,
              // El servidor todavía no guarda cuándo se rifa: conectado, se queda «Cuando se reúna».
              alTocar: modoReal
                  ? () => hojaProximaEntrega(context)
                  : () => setState(() => _cuando = CuandoRifa.diasAntes),
            ),
            if (_cuando == CuandoRifa.diasAntes)
              Fila(
                titulo: 'Días antes',
                fin: PasoContador(
                  valor: _diasAntes,
                  minimo: 1,
                  maximo: 7,
                  alCambiar: (int v) => setState(() => _diasAntes = v),
                ),
              ),
          ],
        ),
      ],
      if (!_porNumeros && _orden == OrdenSan.sorteo) ...<Widget>[
        const SizedBox(height: 12),
        Text(
          'Cuando estén todos, MiSan sortea y le manda a cada uno su número y su fecha.',
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ],
      const SizedBox(height: 24),
      Semantics(
        header: true,
        child: Text('¿A quién se le paga?', style: t.textTheme.titleMedium),
      ),
      const SizedBox(height: 8),
      if (_seRifa && _cuando == CuandoRifa.alReunir) ...<Widget>[
        Grupo(
          margen: EdgeInsets.zero,
          sangria: 72,
          hijos: <Widget>[
            OpcionSeleccion(
              icono: IconoMiSan.persona,
              titulo: 'A quien organiza',
              detalle: 'Todos te pagan a ti y tú le pagas a quien cobra.',
              elegida: true,
              alTocar: () {},
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Con la rifa al reunir el dinero, todos le pagan a quien organiza',
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ] else
      Grupo(
        margen: EdgeInsets.zero,
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.cuenta,
            titulo: 'Directo a quien cobra',
            detalle: 'MiSan dice a cada quien a quién transferir.',
            elegida: _pagoVia == PagoVia.directo,
            alTocar: () => setState(() => _pagoVia = PagoVia.directo),
          ),
          OpcionSeleccion(
            icono: IconoMiSan.persona,
            titulo: 'A quien organiza',
            detalle: 'Todos te pagan a ti y tú le pagas a quien cobra.',
            elegida: _pagoVia == PagoVia.organizadora,
            alTocar: () => setState(() => _pagoVia = PagoVia.organizadora),
          ),
        ],
      ),
      // Conectado, cómo se llena el san se pregunta una sola vez, al crearlo («Con un enlace» / «Las agrego yo»).
      if (!modoReal) ...<Widget>[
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
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _persistir());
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
        if (!didPop) {
          setState(() => _paso--);
        } else if (!_terminado && sinTerminar.de('nuevo-$_codigo') != null) {
          avisar(context, 'Quedó guardado. Lo sigues cuando quieras.');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const TituloSeGuarda('Nuevo san'),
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
            if (_errorReal != null) ErrorConIcono(_errorReal!),
            ...hijos,
          ],
        ),
        bottomNavigationBar: BarraInferior(
          hijos: <Widget>[
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_razonDeNoSeguir != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_razonDeNoSeguir!,
                          textAlign: TextAlign.center,
                          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    ),
                  FilledButton(
                    onPressed: _puedeSeguir && !_creando ? _seguir : null,
                    child: Text(_paso == _pasos - 1 ? 'Crear san' : 'Seguir'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
