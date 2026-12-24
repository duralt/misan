import '../archivos/descarga.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ayudas.dart';
import '../calculadora.dart';
import '../excel.dart'
    show DatosExcel, FilaImportada, fechasAMedida, modeloXlsx, nombreDePlantilla, plantillaXlsx, porFechaDeFilas,
        sanDeImportacion, tamanoDeFecha;
import '../idioma.dart';
import 'importar.dart' show argumentoMigrar, verFechasAMedida;
import 'real/tu_llevas_real.dart' show CajaTuLlevas, CuentasDeMisNumeros, periodoDeCobro;
import '../datos.dart';
import '../real/acciones_reales.dart';
import '../real/caja_negra.dart' show cajaNegra, claveBorradorNuevo;
import '../real/conectado.dart';
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/selector_moneda.dart';
import '../widgets/ayuda.dart';
import '../widgets/cerrar_hoja.dart';
import '../widgets/grupo.dart';
import '../widgets/muestra_de_lista.dart';
import '../widgets/plus.dart';
import '../widgets/registro.dart';
import '../widgets/seleccion.dart';
import '../widgets/titulo_se_guarda.dart';
import 'nuevo/duraciones_y_textos.dart';
import 'nuevo/etiqueta_nuevo.dart';
import 'nuevo/logica_nuevo.dart';
import 'nuevo/piezas_nuevo.dart';

export 'nuevo/duraciones_y_textos.dart';
export 'nuevo/etiqueta_nuevo.dart';

part 'nuevo/borrador.dart';
part 'nuevo/crear.dart';
part 'nuevo/editar.dart';
part 'nuevo/preguntas.dart';
part 'nuevo/resumen.dart';

/// Un día extra que se está editando: su día, su nombre opcional y una llave estable.
class _ExtraEditable {
  _ExtraEditable(this.dia, String nombre) : nombre = TextEditingController(text: nombre);

  int dia;
  final TextEditingController nombre;
  final Key llave = UniqueKey();
}

// idiomas: claves
const List<String> _meses = <String>[
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
  'octubre', 'noviembre', 'diciembre',
];
// idiomas: dentro

/// Las pantallas del paso a paso: una pregunta cada una.
enum _Q {
  queHacer,
  dondeLoLlevas,
  plantillas,
  excel,
  nombre,
  modalidad,
  cuota,
  frecuencia,
  primero,
  cuantas,
  porFecha,
  maximo,
  reparte,
  orden,
  cuandoRifa,
  aQuien,
  comision,
  /// Solo en «Editar el san»: el tope de personas y la fecha preferida, cada uno en su pregunta.
  topePersonas,
  fechaPreferida,
  /// Solo al crear por números, desde la fila «Tú llevas» del resumen: no es una pregunta numerada.
  misNumeros,
  resumen,
}

const String _tipoXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

class PantallaNuevoSan extends StatefulWidget {
  /// [sinTerminarId]: el san sin terminar que se sigue; sin él, empieza uno en blanco.
  const PantallaNuevoSan(
      {super.key,
      this.sinTerminarId,
      this.dentro = 1,
      this.restaurar = false,
      this.inicial,
      this.excel,
      this.pasar = false,
      this.editar});

  /// 0.43.0 (modo real): «Editar el san»: un san en formación, precargado; se muestra directo el resumen y solo se
  /// manda a `editar_san` lo que cambie. No guarda borrador ni crea nada.
  final San? editar;

  /// Modo real: se abre directo en «¿Dónde lo llevas hoy?» (el san ya empezó): lo pide «Pasar un san que ya empezó»
  /// de Inicio. Atrás sale de «Nuevo san».
  final bool pasar;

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
  /// [setState] para las extensiones de `lib/pantallas/nuevo/`, que no pueden llamarlo directamente.
  void _redibujar(VoidCallback cambio) => setState(cambio);

  static const List<String> _diasCorto = <String>['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom']; // idiomas: clave (día)

  final TextEditingController _nombre = TextEditingController();
  final TextEditingController _cuota = TextEditingController();
  final TextEditingController _valor = TextEditingController(text: '1000');
  final TextEditingController _reparte = TextEditingController(text: '100000');
  final TextEditingController _topePers = TextEditingController();
  int _participantes = 10;

  /// La pregunta de ahora, si se vino del resumen a corregir, y cuáles ya se respondieron.
  _Q _q = _Q.queHacer;
  _Q _inicio = _Q.queHacer;
  bool _editando = false;
  final Set<String> _vistas = <String>{};
  bool _frecTocada = false;

  /// La moneda del san (0.44.0). Todavía no se elige en pantalla: sale de lo guardado o del san que se edita.
  Moneda _moneda = Moneda.dop;

  /// 0.40.0: «Pasar un san que ya empezó»: un san que ya empezó. Acepta una primera fecha pasada, no pregunta el orden (queda a
  /// mano) y no ofrece la rifa en cada entrega.
  bool _migrar = false;
  bool _modeloBajado = false;
  bool _mas = false;
  bool _kVarios = false;
  bool _maxPongo = false;

  /// 0.42.0: se tocó «−» o «+» en «¿Cuántas fechas dura el san?»: esa duración se respeta.
  bool _duracionTocada = false;

  /// 0.42.0: «Dejar que cada quien diga cuándo prefiere cobrar» (por números con sorteo).
  bool _pideFecha = false;

  /// 0.43.0: «Tú llevas» al crear (por números), en MITADES de número, para que no cambie de sentido al poner o quitar
  /// «Medio número»; nulo = sin elegir.
  int? _llevoMitades;

  /// Por números con fechas a mano (0.33.0): «Pongo un máximo» (si no, «Sin tope») y ese máximo.
  bool _topeAMano = false;
  int _topeMano = 2;

  /// «Por números»: cuántos números tiene el san y cuántos cobran en cada fecha. De aquí salen
  /// `_reparte` (lo que se reparte en cada fecha) y `_nFechas`, lo que usa todo lo demás.
  int _numeros = 100;
  int _kFecha = 10;
  final TextEditingController _cuantasCtl = TextEditingController(text: '10');
  final TextEditingController _numCtl = TextEditingController(text: '100');
  final TextEditingController _kCtl = TextEditingController(text: '10');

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

  /// F6: al pasar un san que ya empezó no hay fecha preseleccionada: la persona busca la suya en su libreta.
  bool _primeroPuesto = false;
  bool get _primeroListo => !_migrar || _primeroPuesto || _medida != null;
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
  /// La lista de Excel de la que viene este san: la que llegó, o la que se guardó en el borrador para la recarga.
  DatosExcel? _excelRestaurado;
  DatosExcel? get _excel => widget.excel ?? _excelRestaurado;

  /// El borrador decía que venía de una lista de Excel pero no se pudo leer: no se deja crear un san vacío creyendo
  /// que tiene gente.
  bool _listaPerdida = false;

  /// Los sanes que había antes del primer intento de crear: si el intento no respondió, así se sabe si el servidor
  /// lo creó (y no se crea dos veces).
  Set<String>? _sanesAntes;

  static String get _noCreo => tr('No pudimos crear el san. Revisa tu conexión e inténtalo de nuevo.');

  /// 0.34.0: lo que se dice si el servidor todavía no conoce las fechas a la medida (no se crea nada).
  static String get textoSinAMedida =>
      tr('Todavía no se pueden crear sanes con fechas a la medida. Actualiza en unos minutos.');

  /// Lo que se reparte en cada fecha y cuántas fechas salen de los números, el valor y los que cobran por fecha.
  void _sincronizar() {
    _reparte.text = '${_valorNumero * (_numeros < 0 ? 0 : _numeros)}';
    if (_kFecha > 0 && _numeros > 0 && _numeros % _kFecha == 0) _nFechas = _numeros ~/ _kFecha;
  }

  @override
  void initState() {
    super.initState();
    final San? san = widget.editar;
    if (san != null) {
      _ponerDeSan(san);
      _inicial = _huella();
      return;
    }
    final DatosCalculadora? calc = widget.inicial;
    _migrar = widget.excel?.migrar ?? false;
    if (widget.pasar && calc == null && widget.excel == null) {
      _migrar = true;
      _q = _Q.dondeLoLlevas;
      _inicio = _Q.dondeLoLlevas;
    }
    if (calc != null) _ponerDeCalculadora(calc);
    if (widget.excel != null) _ponerDeExcel(widget.excel!);
    _derivar();
    _precargar();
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

  @override
  void dispose() {
    // Salir de esta pantalla (a propósito o porque el san ya se creó) borra lo guardado para la recarga.
    // Editar un san no toca lo guardado de «Nuevo san».
    if (!_modoEditar) {
      if (modoReal) {
        try {
          cajaNegra.almacen.guardar(claveBorradorNuevo, '');
        } catch (_) {}
      }
      sinTerminar.cerrar();
    }
    for (final _ExtraEditable e in _extras) {
      e.nombre.dispose();
    }
    _cuantasCtl.dispose();
    _numCtl.dispose();
    _kCtl.dispose();
    _topePers.dispose();
    _nombre.dispose();
    _cuota.dispose();
    _valor.dispose();
    _reparte.dispose();
    super.dispose();
  }

  int get _cuotaValor => int.tryParse(_cuota.text.trim()) ?? 0;

  bool get _porNumeros => _modalidad == ModalidadSan.porNumeros;

  /// En un san por números: el sorteo de la app, o (0.33.0, conectado) fechas a mano si quien organiza lo
  /// eligió o si la lista de Excel trae a alguien con más números de los que cobra una fecha. Sin conexión
  /// (maqueta) sigue siendo siempre el sorteo.
  OrdenSan get _ordenUsado {
    // 0.40.0: un san que se migra lleva el orden a mano: quien organiza pone a cada quien en su fecha.
    if (_migrar && modoReal) return OrdenSan.acuerdo;
    if (!_porNumeros) return _orden;
    if (!modoReal) return OrdenSan.sorteo;
    if (_excelVarios || _medida != null) return OrdenSan.acuerdo;
    if (_excel != null || _listaPerdida) return OrdenSan.sorteo;
    return _orden == OrdenSan.acuerdo || _orden == OrdenSan.papelitos ? OrdenSan.acuerdo : OrdenSan.sorteo;
  }

  /// Por números con fechas a mano (conectado): quien lleva varios números cobra en varias fechas.
  bool get _aMano => _porNumeros && _ordenUsado == OrdenSan.acuerdo;

  /// Conectado y por números: se pregunta «¿Cómo se decide quién cobra primero?» (desde Excel no: lo decide la lista).
  bool get _preguntaOrdenNumeros => modoReal && _porNumeros && _excel == null && !_listaPerdida && !_migrar;

  /// La lista de Excel trae a alguien con más números de los que cobra una fecha (0.33.0): el san va con fechas a mano.
  bool get _excelVarios => _filasConVarios.isNotEmpty;

  /// Las filas de Excel de quien lleva más números de los que cobra una fecha.
  List<FilaImportada> get _filasConVarios {
    final DatosExcel? ex = _excel;
    if (ex == null || !modoReal || !_porNumeros) return const <FilaImportada>[];
    final int caben = _porFecha;
    if (caben < 1) return const <FilaImportada>[];
    return <FilaImportada>[for (final FilaImportada f in ex.filas) if (((f.unidades ?? 0) + 1) ~/ 2 > caben) f];
  }

  /// El aviso del resumen, con los nombres de quienes cobran en varias fechas.
  String get _avisoExcelVarios {
    final int caben = _porFecha < 1 ? 1 : _porFecha;
    final List<FilaImportada> v = _filasConVarios;
    final List<int> n = <int>[for (final FilaImportada f in v) ((f.unidades ?? 0) + 1) ~/ 2];
    return textoExcelVarios(<String>[for (final FilaImportada f in v) f.nombre.trim()], n,
        <int>[for (final int x in n) (x + caben - 1) ~/ caben]);
  }

  /// «Sin tope» de números por persona: con fechas a mano, salvo que quien organiza ponga un máximo.
  bool get _sinTope => _aMano && (_excelVarios || !_topeAMano);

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
    return tr('De cada entrega de {dinero} se descuentan {dinero2}. '
        'En todo el san, tu comisión es {dinero3}.', {'dinero': _moneda.escribe(entrega), 'dinero2': _moneda.escribe(cada), 'dinero3': _moneda.escribe(cada * (fechas - 1))});
  }

  int get _valorNumero => int.tryParse(_valor.text.trim()) ?? 0;

  int get _reparteValor => int.tryParse(_reparte.text.trim()) ?? 0;

  /// Las cuentas de «por números»: cuánto paga cada número, cuánto se reparte y cuántas fechas.
  CuentasPorNumeros get _cuentas => cuentasPorNumeros(
      _valorNumero, _reparteValor, _nFechas,
      medios: _medios, moneda: _moneda);

  /// Una sola regla (la de [SanNuevo.puedeCambiarGanancia]): solo mientras no haya nadie dentro.
  bool get _puedeCambiarGanancia => _modoEditar || puedeCambiarGananciaCon(widget.dentro);

  /// Números que cobran en cada fecha (0 si las cuentas no cuadran).
  int get _porFecha => _cuentas.porFecha;

  /// El tope que se usa: el que eligió la persona, o lo que cobra una fecha (con máximo 10). Con fechas a
  /// mano (0.33.0) no se ata a lo que cobra una fecha: sin tope son todos los números del san.
  int get _topeUsado {
    if (_aMano) {
      final int todos = _numeros < 1 ? 1 : _numeros;
      if (_sinTope) return todos;
      return _topeMano < 1 ? 1 : (_topeMano > todos ? todos : _topeMano);
    }
    final int f = _porFecha;
    // Nadie lleva más números de los que se cobran en una fecha.
    if (_topeTocado) return f >= 1 && _tope > f ? f : _tope;
    return f < 1 ? _tope : (f > 10 ? 10 : f);
  }

  /// 0.43.0: se ofrece «Tú llevas» al crear por números. Desde Excel no: mis números ya salen de la lista.
  bool get _ofreceLlevo => modoReal && !_modoEditar && _porNumeros && _excel == null && !_listaPerdida;

  int get _escalaLlevo => _medios ? 2 : 1;

  /// Lo más que puedo llevar (en unidades): los números del san, el máximo por persona y, con sorteo, lo que cobra
  /// una fecha (cada persona cobra todo el mismo día).
  int get _maxLlevo {
    int m = _numeros;
    if (!_sinTope && _topeUsado < m) m = _topeUsado;
    if (!_aMano && _porFecha > 0 && _porFecha < m) m = _porFecha;
    return (m < 1 ? 1 : m) * _escalaLlevo;
  }

  /// Lo que llevo (en unidades): lo elegido, o un número; recortado a [_maxLlevo] si otra respuesta lo dejó fuera.
  int get _llevo {
    final int? mitades = _llevoMitades;
    final int u = mitades == null ? _escalaLlevo : mitades * _escalaLlevo ~/ 2;
    return u < 1 ? 1 : (u > _maxLlevo ? _maxLlevo : u);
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
    if (v == null || v < 2 || v > _maxPersonas) return tr('El tope de personas va de 2 a {maxPersonas}', {'maxPersonas': _maxPersonas});
    return null;
  }

  /// Por números: fechas × números de cada fecha pasa del tope de un san.
  bool get _cupoGrande => _porNumeros && _cuentas.cuadra && _nFechas * _porFecha > numerosMaximos;

  /// Las próximas fechas del calendario contando desde hoy.
  /// 0.40.0: al migrar un san, las fechas ya pasadas del calendario (hasta año y medio atrás), la más reciente primero:
  /// la primera es la de antes de hoy más cercana.
  List<DateTime> get _proximas {
    if (!_migrar) {
      final List<DateTime> l = fechasDePago(_calendario, hoy, 8);
      // Al editar, con el calendario de siempre, el primer pago que tiene el san también se puede dejar.
      final DateTime? suyo = _primeroDelSan;
      if (suyo == null || l.contains(suyo)) return l;
      return <DateTime>[...l, suyo]..sort();
    }
    final DateTime desde = hoy.subtract(const Duration(days: 550));
    final List<DateTime> todas = fechasDePago(_calendario, desde, 130);
    return <DateTime>[for (final DateTime f in todas.reversed) if (!f.isAfter(hoy)) f];
  }

  DateTime get _primerPago {
    final DateTime? m = _medida?.first;
    if (m != null) return m;
    final List<DateTime> p = _proximas;
    return p[_primero.clamp(0, p.length - 1).toInt()];
  }

  /// 0.34.0 (conectado, desde Excel): las fechas exactas si no siguen un calendario parejo; nulo si sí.
  List<DateTime>? get _medida {
    final DatosExcel? ex = _excel;
    if (ex == null || !modoReal || !_porNumeros) return null;
    final List<DateTime>? f = fechasAMedida(ex.filas);
    return f != null && f.length == _cantidad ? f : null;
  }

  /// Las fechas del san: las de la lista (a la medida) o las del calendario.
  List<DateTime> get _fechasSan => _medida ?? fechasDePago(_calendario, _primerPago, _cantidad);

  void _cambiarCalendario(VoidCallback cambio) {
    setState(() {
      cambio();
      _primero = 0;
      _primeroPuesto = false;
      final DateTime? suyo = _primeroDelSan;
      if (suyo != null) _primero = _proximas.indexOf(suyo);
    });
  }

  void _atras() {
    if (_modoEditar) {
      _atrasAlEditar();
      return;
    }
    if (_q == _inicio) {
      final bool podia = Navigator.of(context).canPop();
      final bool guardado = sinTerminar.de('nuevo-$_codigo') != null;
      volver(context, '/inicio');
      if (!podia && guardado) avisar(context, tr('Quedó guardado. Lo sigues cuando quieras.'));
      return;
    }
    setState(() {
      if (_q == _Q.dondeLoLlevas) {
        _q = _Q.queHacer;
        _migrar = false;
      } else if (_q == _Q.excel || _q == _Q.plantillas) {
        _q = _Q.queHacer;
        _empezar = 0;
      } else if (_editando && _q != _Q.resumen) {
        // Volver de corregir una respuesta: el resumen, con lo que ya estaba.
        _q = _Q.resumen;
        _editando = false;
      } else if (_q == _Q.resumen) {
        final List<_Q> l = _lista();
        _q = l.isEmpty ? _Q.queHacer : l.last;
      } else if (_q == _Q.nombre) {
        _q = _migrar ? _Q.dondeLoLlevas : _Q.queHacer;
      } else {
        final List<_Q> l = _lista();
        final int i = l.indexOf(_q);
        if (i > 0) {
          _q = l[i - 1];
        } else {
          // La pregunta ya no aplica a la rama de ahora: la anterior en el orden que sí aplica.
          final int j = _ordenCompleto.indexOf(_q);
          _Q previa = _Q.nombre;
          for (int k = 0; k < j; k++) {
            if (l.contains(_ordenCompleto[k])) previa = _ordenCompleto[k];
          }
          _q = previa;
        }
      }
    });
  }

  // ---------- Paso a paso: una pregunta por pantalla ----------

  /// Las preguntas que aplican a lo respondido, en orden (sin «¿Qué quieres hacer?» ni el resumen).
  List<_Q> _lista() => <_Q>[
        _Q.nombre,
        _Q.modalidad,
        _Q.cuota,
        _Q.frecuencia,
        _Q.primero,
        _Q.cuantas,
        if (_porNumeros) ...<_Q>[_Q.porFecha, if (_preguntaOrdenNumeros) _Q.orden, _Q.maximo, _Q.reparte] else if (!_migrar) _Q.orden,
        // En modo real (o sin «unos días antes») solo hay una opción: no se pregunta; va en el resumen.
        if (_seRifa && _rifaTieneOpciones) _Q.cuandoRifa,
        if (!(_seRifa && _cuando == CuandoRifa.alReunir)) _Q.aQuien,
        if (_puedeCambiarGanancia) _Q.comision,
      ];

  /// «¿Cuándo se rifa?» solo se pregunta si hay más de una opción (en real, «unos días antes» no está disponible).
  bool get _rifaTieneOpciones => !modoReal && entradaVisible('rifaDiasAntes');

  /// Una opción lleva ✓ solo si la persona ya respondió esa pregunta: un valor por defecto no se pinta marcado.
  bool _marca(_Q q) => _vistas.contains(q.name);

  /// Cada pregunta con su orden fijo, para ir hacia atrás aunque la rama haya cambiado.
  static const List<_Q> _ordenCompleto = <_Q>[
    _Q.nombre, _Q.modalidad, _Q.cuota, _Q.frecuencia, _Q.primero, _Q.cuantas, _Q.porFecha, _Q.maximo,
    _Q.reparte, _Q.orden, _Q.cuandoRifa, _Q.aQuien, _Q.comision,
  ];

  /// Verdadero si la persona ya respondió lo que traía el san (calculadora o Excel): solo se pregunta lo que falta.
  bool get _precargado => widget.inicial != null || _excel != null;

  /// Vino con datos (calculadora o Excel): solo se pregunta lo que falta, también tras recargar la página.
  bool _saltar = false;

  /// La primera pregunta aún sin ver (o el resumen).
  _Q _primeraSinVer() {
    for (final _Q q in _lista()) {
      if (!_vistas.contains(q.name)) return q;
    }
    return _Q.resumen;
  }

  /// Se respondió la pregunta de ahora: sigue la que toca (o vuelve al resumen si se estaba editando).
  void _avanzar() {
    _vistas.add(_q.name);
    // Al editar: si con lo nuevo la duración ya no sirve, se pregunta enseguida.
    if (_modoEditar && _porNumeros && _q != _Q.porFecha && !_fechasRepartidas && !widget.editar!.aMedida && !_duracionSirve) _vistas.remove(_Q.porFecha.name);
    setState(() {
      if (_editando || _saltar) {
        final _Q sig = _primeraSinVer();
        _q = sig;
        if (sig == _Q.resumen) _editando = false;
        return;
      }
      final List<_Q> l = _lista();
      final int i = l.indexOf(_q);
      _q = i >= 0 && i + 1 < l.length ? l[i + 1] : _Q.resumen;
    });
  }

  void _abrir(_Q q) => setState(() {
        if (_modoEditar) _antesDeLaPregunta = _campos();
        _q = q;
        _editando = true;
        _errorReal = null;
      });

  String get _frecuenciaTexto => switch (_frecuencia) {
        Frecuencia.semanal => tr('Semanal'),
        Frecuencia.quincenal => tr('Quincenal'),
        Frecuencia.mensual => tr('Mensual'),
      };

  /// «Quincenal · 15 y 30», «Semanal · vie», «Mensual · día 30».
  String get _cadaCuantoTexto => switch (_frecuencia) {
        Frecuencia.semanal => tr('Semanal · {tr}', {'tr': trx('día', _diasCorto[_diaSemana - 1])}),
        Frecuencia.quincenal => tr('Quincenal · {dias} y {dias2}', {'dias': _dias[0], 'dias2': _dias[1]}),
        Frecuencia.mensual => tr('Mensual · día {diaMes}', {'diaMes': _diaMes}),
      };

  /// El total del san en una línea (lo que cobra cada turno).
  String get _lineaCuentas {
    final DateTime ultimo = _fechasSan.last;
    final String termina = tr('termina el {fechaCorta} {year}', {'fechaCorta': fechaCorta(ultimo), 'year': ultimo.year});
    if (_porNumeros) {
      final CuentasPorNumeros cu = _cuentas;
      return cu.cuadra ? fraseDeCuentas(cu) : '';
    }
    final int entrega = _cuotaValor * _participantes;
    return entrega > 0 ? tr('Cada turno recibe {dinero} · {termina}', {'dinero': _moneda.escribe(entrega), 'termina': termina}) : tr('El san {termina}', {'termina': termina});
  }

  // ---------- Qué validar en cada pregunta ----------

  int get _minPersonas => modoReal ? 2 : 3;

  String? _errorDe(_Q q) {
    final String? limite = _limiteDe(q);
    if (limite != null) return limite;
    switch (q) {
      case _Q.cuantas:
        if (_porNumeros) {
          return _numeros >= 2 && _numeros <= numerosMaximos ? null : tr('De 2 a {numerosMaximos} números.', {'numerosMaximos': numerosMaximos});
        }
        return _participantes >= _minPersonas && _participantes <= numerosMaximos
            ? null
            : tr('De {minPersonas} a {numerosMaximos} personas.', {'minPersonas': _minPersonas, 'numerosMaximos': numerosMaximos});
      case _Q.porFecha:
        if (_kFecha < 1 || _numeros % _kFecha != 0) {
          return _kFecha < 1 ? tr('Escribe cuántos números cobran en cada fecha.') : textoNoParejo(_numeros, _kFecha);
        }
        if (_numeros ~/ _kFecha < 2) return tr('Tiene que haber al menos 2 fechas: baja los números de cada fecha.');
        if (_cupoGrande) {
          return tr('Un san puede tener de 2 a {numerosMaximos} números. Baja las fechas o lo que se reparte en cada una.', {'numerosMaximos': numerosMaximos});
        }
        return _cuentas.error;
      case _Q.cuota:
        if (_porNumeros && _medios && _valorNumero.isOdd) return tr('Con medio número, lo que paga cada número tiene que ser par.');
        return null;
      default:
        return null;
    }
  }

  /// 0.42.0: la duración que se enseña: la ya elegida si sirve para estos números; si no, la que propone la app.
  void _asegurarDuracion() {
    final List<int> v = duracionesDe(_numeros);
    if (v.isEmpty) return;
    final bool puesta = (_duracionTocada || _marca(_Q.porFecha)) && v.contains(_fechasPorNumeros);
    if (!puesta) _ponerDuracion(duracionPropuesta(v));
  }

  /// El san dura [fechas]: de ahí salen los números que cobran en cada una.
  void _ponerDuracion(int fechas) {
    _kFecha = _numeros ~/ fechas;
    _kVarios = _kFecha > 1;
    _kCtl.text = '$_kFecha';
    _sincronizar();
  }

  /// Las fechas que tendría el san por números con lo respondido (0 si no cuadra).
  int get _fechasPorNumeros => _kFecha > 0 && _numeros > 0 && _numeros % _kFecha == 0 ? _numeros ~/ _kFecha : 0;

  bool _okDe(_Q q) {
    switch (q) {
      case _Q.nombre:
        return _nombre.text.trim().isNotEmpty;
      case _Q.cuota:
        return (_porNumeros ? _valorNumero : _cuotaValor) > 0 && _errorDe(q) == null;
      case _Q.frecuencia:
        return _diasOk;
      case _Q.primero:
        return _diasOk && _primeroListo;
      case _Q.cuantas:
        return _errorDe(q) == null;
      case _Q.porFecha:
        return _errorDe(q) == null && duracionesDe(_numeros).contains(_fechasPorNumeros);
      case _Q.maximo:
      case _Q.topePersonas:
        return _errorDe(q) == null && (q != _Q.topePersonas || _errorTopePersonas == null);
      default:
        return true;
    }
  }

  /// Por qué «Seguir» está apagado: una sola razón.
  String? _razonDe(_Q q) {
    if (_okDe(q)) return null;
    switch (q) {
      case _Q.nombre:
        return tr('Falta el nombre del san.');
      case _Q.cuota:
        return _errorDe(q) ?? (_porNumeros ? tr('Falta lo que paga cada número.') : tr('Falta la cuota.'));
      case _Q.frecuencia:
        return _dias.isEmpty ? tr('Falta elegir los días de cobro.') : tr('Revisa los días de cobro.');
      case _Q.primero:
        if (_diasOk && !_primeroListo) return tr('Elige la fecha de la primera entrega.');
        return _dias.isEmpty ? tr('Falta elegir los días de cobro.') : tr('Revisa los días de cobro.');
      default:
        return _errorDe(q);
    }
  }

  /// Todo lo que hace falta para crear (lo de siempre).
  /// Por qué «Crear san» está apagado (nulo si se puede): siempre se dice, junto al botón.
  String? get _razonDeCrear {
    if (_puedeCrear) return null;
    if (_listaPerdida) return tr('Se perdió tu lista: súbela otra vez.');
    if (_filaSinLugar != null) return _filaSinLugar;
    if (_porNumeros && _fechasPorNumeros < 2 && _paso1Ok && _diasOk) {
      return tr('Así nadie ahorra: cada número cobraría lo mismo que paga. Elige cuántos cobran por fecha.');
    }
    final _Q falta = _primeraSinVer();
    if (falta != _Q.resumen && _errorDe(falta) == null) return tr('Falta responder una pregunta: vuelve con la flecha y termina las preguntas.');
    if (_nombre.text.trim().isEmpty) return tr('Falta el nombre del san.');
    if (!_diasOk) return tr('Revisa los días de pago.');
    if (!_primeroListo) return tr('Elige la fecha de la primera entrega.');
    if (_errorDe(_Q.cuota) != null) return tr('Corrige la cuota para poder crear el san.');
    return _errorDe(_Q.cuantas) ?? _errorDe(_Q.porFecha) ?? tr('Revisa lo que falta antes de crear el san.');
  }

  /// Antes de crear: la primera fila de Excel que no tiene lugar en este san (su fecha no es de su calendario);
  /// nulo si todo se puede colocar. Se dice aquí y no después, para no crear un san a medias.
  String? get _filaSinLugar {
    final DatosExcel? ex = _excel;
    if (ex == null || !_diasOk) return null;
    // 0.33.0: quien lleva más números de los que se cobran en una fecha ya no bloquea: el san va con fechas
    // a mano y esa persona cobra en varias fechas ([_excelVarios]).
    final List<DateTime> fechas = _fechasSan;
    if (fechas.isEmpty) return null;
    return textoFilaSinLugar(ex.filas, fechas);
  }

  bool get _puedeCrear => !_listaPerdida && _filaSinLugar == null && _paso1Ok && _diasOk && _primeroListo && (!_porNumeros || _fechasPorNumeros >= 2);

  // ---------- Cada pregunta ----------

  int get _minNumeros => _porNumeros ? 2 : _minPersonas;

  /// «Seguir» de una pregunta de escribir o de elegir con control: si está bien, sigue.
  void _enviar(_Q q) {
    if (!_okDe(q)) return;
    if (q == _Q.cuantas && _porNumeros) _sincronizar();
    _avanzar();
  }

  // ---------- «Editar el san» (0.43.0) ----------

  /// Lo que tenía el san al abrir, para saber qué cambió.
  late final Map<String, Object?> _antes;

  /// El primer pago que tiene el san y su calendario de entonces.
  DateTime? _primeroOriginal;
  String _calendarioOriginal = '';

  /// Lo que había antes de abrir la pregunta: la flecha de volver lo repone (solo «Guardar y volver» guarda).
  Map<String, Object?>? _antesDeLaPregunta;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _persistir());
    final ({String titulo, String? ayuda, List<Widget> cuerpo, bool seguir}) k = _contenido(t);
    final List<_Q> l = _lista();
    final int n = l.indexOf(_q);
    final bool numerada = n >= 0;
    // G9: al cambiar una respuesta desde el resumen no hay barra ni «Pregunta n de N».
    final bool cambiando = _modoEditar ? _q != _Q.resumen : _editando && _q != _Q.resumen && (numerada || _q == _Q.misNumeros);
    // 0.41.1: desde la segunda pregunta, «Atrás» a la izquierda de la barra (no al cambiar desde el resumen).
    // Si «Nuevo san» abrió en esta pregunta (calculadora, Excel), no hay anterior: «Atrás» saldría de la pantalla.
    final bool conAtras = numerada && n >= 1 && !cambiando && _q != _inicio;
    final bool hayCambios = _modoEditar && _cambios.isNotEmpty;
    // G8 (barato): mientras no se sabe si todos llevan lo mismo, el total aún no es fijo: no se dice.
    final bool totalFijo = _vistas.contains(_Q.modalidad.name);
    final Widget? barra;
    if (_q == _Q.resumen && _modoEditar) {
      barra = BarraSeguir(
          texto: _creando ? tr('Guardando…') : tr('Guardar cambios'),
          puede: hayCambios && _razonDeGuardar == null,
          ocupado: _creando,
          alTocar: _guardarCambios,
          razon: _creando || !hayCambios ? null : _razonDeGuardar);
    } else if (_q == _Q.resumen) {
      barra = BarraSeguir(
          texto: _creando ? tr('Creando tu san…') : tr('Crear san'),
          puede: _puedeCrear,
          ocupado: _creando,
          alTocar: _crear,
          razon: _creando ? null : _razonDeCrear,
          );
    } else if (k.seguir) {
      barra = BarraSeguir(
          texto: cambiando ? tr('Guardar y volver') : tr('Seguir'),
          puede: _okDe(_q),
          alTocar: () => _enviar(_q),
          // El error de un campo ya se ve bajo el campo: no se repite junto al botón.
          razon: _errorDe(_q) != null ? null : _razonDe(_q),
          alVolver: conAtras ? _atras : null);
    } else if (conAtras) {
      barra = BarraSeguir(texto: tr('Seguir'), puede: false, alTocar: () {}, alVolver: _atras, conSeguir: false);
    } else {
      barra = null;
    }
    return PopScope(
      canPop: _q == _inicio && !hayCambios,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) {
          _atras();
        } else if (!_modoEditar && !_terminado && sinTerminar.de('nuevo-$_codigo') != null) {
          avisar(context, tr('Quedó guardado. Lo sigues cuando quieras.'));
        }
      },
      child: Scaffold(
        appBar: AppBar(
          // F38: donde solo se elige («¿Qué quieres hacer?», «¿Dónde lo llevas hoy?»…) no hay nada que guardar.
          title: _modoEditar
              ? Text(tr('Editar el san'))
              : _q == _Q.queHacer || _q == _Q.dondeLoLlevas || _q == _Q.excel || _q == _Q.plantillas
              ? Text(tr('Nuevo san'))
              : TituloSeGuarda(tr('Nuevo san')),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: tr('Volver'),
            onPressed: _atras,
          ),
        ),
        body: ListView(
          // Cada pregunta empieza arriba: sin esto, la nueva se abre con el desplazamiento de la anterior.
          key: ValueKey<_Q>(_q),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: <Widget>[
            // Al editar, el resumen va sin encabezado: el título ya está en la barra.
            if (!(_modoEditar && _q == _Q.resumen))
            CabezaRegistro(
              paso: numerada ? n + 1 : l.length,
              total: l.isEmpty ? 1 : l.length,
              etiqueta: numerada && !cambiando ? (totalFijo ? tr('Pregunta {v1} de {l}', {'v1': n + 1, 'l': l.length}) : tr('Pregunta {v1}', {'v1': n + 1})) : null,
              progreso: numerada && !cambiando && totalFijo,
              titulo: cambiando ? _tituloDeCambio(_q, k.titulo) : k.titulo,
              detalle: k.ayuda,
              espacioAbajo: 16,
              grande: _q == _Q.queHacer || _q == _Q.dondeLoLlevas || _q == _Q.excel || _q == _Q.plantillas,
            ),
            ...k.cuerpo,
            if (_errorReal != null && _q != _Q.resumen) ErrorConIcono(_errorReal!),
            if (conAtras) LoQueLlevas(filas: _filasDeLoQueLlevas()),
          ],
        ),
        bottomNavigationBar: barra,
      ),
    );
  }
}
