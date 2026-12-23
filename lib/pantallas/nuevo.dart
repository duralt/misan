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
import '../widgets/barra.dart';
import '../widgets/cerrar_hoja.dart';
import '../widgets/grupo.dart';
import '../widgets/muestra_de_lista.dart';
import '../widgets/plus.dart';
import '../widgets/registro.dart';
import '../widgets/seleccion.dart';
import '../widgets/titulo_se_guarda.dart';

/// El argumento de la ruta `/nuevo` para abrir directo «¿Dónde lo llevas hoy?» (Inicio: «Pasar un san que ya empezó»).
const String argumentoPasarSan = 'pasar_un_san';

/// F40: la etiqueta «NUEVO» solo sale unas semanas después de la 0.41.0; luego la fila queda sin etiqueta.
bool etiquetaNuevoVisible(DateTime hoy) => hoy.isBefore(DateTime(2027, 2, 1));

/// La etiqueta «NUEVO» junto a «Pasar un san que ya empezó» (maqueta 1).
class EtiquetaNuevo extends StatelessWidget {
  const EtiquetaNuevo({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(8)),
      child: Text(tr('NUEVO'),
          style: Theme.of(context)
              .textTheme
              .labelSmall!
              .copyWith(color: c.onPrimary, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
    );
  }
}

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

  Map<String, Object?>? _excelAJson() {
    final DatosExcel? d = _excel;
    if (d == null) return null;
    return <String, Object?>{
      'valor': d.valor,
      'conEnlace': d.conEnlace,
      'yoFila': d.yoFila,
      'misUnidades': d.misUnidades,
      'filas': <Map<String, Object?>>[
        for (final FilaImportada f in d.filas)
          <String, Object?>{
            'n': f.nombre,
            't': f.telefono,
            'u': f.numeros,
            'm': f.medio,
            'fr': f.fraccion,
            'to': f.total,
            'f': f.fechaTexto,
          },
      ],
    };
  }

  FilaImportada _filaDeJson(Map<String, Object?> x) => FilaImportada(
        nombre: x['n']! as String,
        telefono: x['t']! as String,
        numeros: x['u'] as int?,
        medio: x['m']! as bool,
        fraccion: x['fr']! as bool,
        total: x['to'] as int?,
        fechaTexto: x['f']! as String,
      );

  void _leerExcelDeCampos(Map<String, Object?> c) {
    if (widget.excel != null) return;
    if (c['conExcel'] != true) return;
    try {
      final Map<String, Object?> e = c['excel']! as Map<String, Object?>;
      _excelRestaurado = DatosExcel(
        valor: e['valor']! as int,
        conEnlace: e['conEnlace']! as bool,
        yoFila: e['yoFila'] as int?,
        misUnidades: e['misUnidades'] as int?,
        migrar: _migrar,
        filas: <FilaImportada>[
          for (final Object? x in e['filas']! as List<Object?>) _filaDeJson(x! as Map<String, Object?>),
        ],
      );
    } catch (_) {
      _listaPerdida = true;
    }
  }

  /// Los sanes que había antes del primer intento de crear: si el intento no respondió, así se sabe si el servidor
  /// lo creó (y no se crea dos veces).
  Set<String>? _sanesAntes;

  static String get _noCreo => tr('No pudimos crear el san. Revisa tu conexión e inténtalo de nuevo.');

  /// 0.34.0: lo que se dice si el servidor todavía no conoce las fechas a la medida (no se crea nada).
  static String get textoSinAMedida =>
      tr('Todavía no se pueden crear sanes con fechas a la medida. Actualiza en unos minutos.');

  /// El servidor viejo rechaza `frecuencia: 'a_medida'` como dato malo (o la función no lo acepta).
  static bool _noConoceAMedida(ErrorDeServidor e) =>
      e.funcionNoExiste ||
      e.original.contains('Revisa los datos del san') ||
      e.original.contains('frecuencia_san') ||
      e.original.contains('a_medida');

  Future<void> _crearReal(SanNuevo san) async {
    if (_creando) return;
    setState(() {
      _creando = true;
      _errorReal = null;
    });
    final NavigatorState nav = Navigator.of(context);
    String? id;
    try {
      final Set<String>? antes = _sanesAntes;
      if (antes != null) {
        // Un intento anterior no respondió: ¿sí llegó al servidor?
        id = await sanCreadoSinRespuesta(antes, san.nombre);
      }
      if (id == null) {
        _sanesAntes ??= <String>{for (final San x in sanesTodos) x.id};
        id = await crearSanReal(san).timeout(const Duration(seconds: 20));
      }
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _creando = false;
        _errorReal = san.aMedida && _noConoceAMedida(e) ? textoSinAMedida : e.mensaje;
      });
      return;
    } catch (_) {
      // Sin respuesta en 20 s, o la conexión falló: el botón vuelve a servir y dice qué pasó.
      if (!mounted) return;
      setState(() {
        _creando = false;
        _errorReal = _noCreo;
      });
      return;
    }
    _terminado = true;
    if (!mounted) return;
    try {
      await _despuesDeCrear(nav, id, san);
    } catch (_) {
      // El san ya existe: nunca se queda el botón apagado. Se abre con lo que haya.
      if (mounted) {
        nav.pushReplacementNamed('/san/$id');
        avisar(context, tr('Creamos tu san. Revisa su gente desde aquí.'));
      }
    }
  }

  /// Lo que falta para cerrar solo el armado de Excel (nulo si está completo y válido para el servidor).
  String? _faltaParaCerrar(Armado a, bool sorteo) {
    if (a.sinDueno > 0) {
      final int n = a.sinDueno;
      return tr('Faltan {cantidadTexto} por repartir entre las personas.', {'cantidadTexto': cantidadTexto(n, a.escala)});
    }
    final List<String> r = <String>[
      for (final (TipoRazon tipo, String x) in a.razonesConTipo)
        if (!(sorteo && (tipo == TipoRazon.sinFecha || tipo == TipoRazon.fechaIncompleta))) x,
    ];
    if (r.isEmpty) return null;
    final int sin = a.personasSinFecha;
    if (!sorteo && sin > 0) {
      return tr('Faltan {sin} {v1} por colocar en una fecha.', {'sin': sin, 'v1': sin == 1 ? tr('persona') : tr('personas')});
    }
    return '${r.first}.';
  }

  Future<void> _despuesDeCrear(NavigatorState nav, String id, SanNuevo san) async {
    final DatosExcel? ex = _excel;
    if (ex != null) {
      // Desde Excel: Armar se abre con esa gente puesta (lo que no cupo se dice).
      final List<String> avisos = <String>[];
      Armado? a;
      try {
        a = armadoDeExcel(id, ex, avisos, aMano: san.orden != OrdenSan.sorteo, fechas: san.fechasAMedida);
      } catch (_) {
        a = null;
      }
      if (a == null) {
        // Todavía no llegó el san a lo leído: se vuelve a leer una vez.
        try {
          await recargarTrasGuardar().timeout(const Duration(seconds: 10));
        } catch (_) {}
        try {
          a = armadoDeExcel(id, ex, avisos, aMano: san.orden != OrdenSan.sorteo, fechas: san.fechasAMedida);
        } catch (_) {
          a = null;
        }
      }
      if (a != null) {
        sanesReales.armadoPendiente[id] = a;
        final bool sorteo = san.orden == OrdenSan.sorteo;
        final String? falta = avisos.isNotEmpty ? avisos.join(' ') : _faltaParaCerrar(a, sorteo);
        if (falta == null) {
          // Armado completo: se hace «Listo» aquí mismo y se aterriza en «Invitaciones».
          try {
            await armarSanReal(id, a, soloPedidos: sorteo, cupoAnterior: sanPorId(id)?.numeros);
            sanesReales.armadoPendiente.remove(id);
            List<PorInvitar> porInvitar = const <PorInvitar>[];
            try {
              porInvitar = await porInvitarDelSan(id);
            } on ErrorDeServidor {
              // Sin la lista no se abre «Invitaciones»: el san queda con sus personas.
            }
            if (!mounted) return;
            nav.pushReplacementNamed('/san/$id');
            if (porInvitar.isNotEmpty) {
              nav.pushNamed('/invitaciones/$id');
              avisar(context, tr('Tu san quedó creado con {personas} personas. Mándale a cada una su invitación.', {'personas': a.personas.length}));
            } else {
              avisar(context, tr('Tu san quedó creado con {personas} personas.', {'personas': a.personas.length}));
            }
            return;
          } on ErrorDeServidor catch (e) {
            sanesReales.franjaArmar[id] = tr('{mensaje} Resuélvelo y toca “Listo: enviar las invitaciones”.', {'mensaje': e.mensaje});
          }
        } else if (avisos.isNotEmpty) {
          sanesReales.franjaArmar[id] = tr('{falta} Revísalo y toca “Listo: enviar las invitaciones”.', {'falta': falta});
        } else {
          sanesReales.franjaArmar[id] = tr('{falta} Resuélvelo y toca “Listo: enviar las invitaciones”.', {'falta': falta});
        }
        nav.pushReplacementNamed('/armar', arguments: sanPorId(id));
        return;
      }
      // No se pudo poner la gente de la lista: se dice, y se abre Armar vacío (nunca «Invita con el enlace»).
      sanesReales.franjaArmar[id] =
          tr('Creamos el san, pero no pudimos poner a la gente de tu lista. Agrégala desde aquí y toca “Listo: enviar las invitaciones”.');
      nav.pushReplacementNamed('/armar', arguments: sanPorId(id));
      return;
    }
    // Por números (lo reparte quien organiza) y cuota igual: a poner la gente y las fechas.
    if (san.orden != OrdenSan.rifaCadaEntrega &&
        (!san.porNumeros || san.asignaNumeros == AsignaNumeros.organizadora)) {
      // Primero se elige cómo llenarlo: con un enlace o agregando a mano.
      nav.pushReplacementNamed('/llenar', arguments: sanPorId(id));
    } else {
      nav.pushReplacementNamed('/san/$id');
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

  T _enum<T extends Enum>(List<T> valores, Object? nombre, T otro) {
    for (final T v in valores) {
      if (v.name == nombre) return v;
    }
    return otro;
  }

  void _aplicar(Map<String, Object?> c) {
    _codigo = (c['codigo'] as String?) ?? _codigo;
    _migrar = (c['migrar'] as bool?) ?? _migrar;
    _leerExcelDeCampos(c);
    final Object? pr = c['pregunta'];
    // Un borrador de antes del paso a paso (con «paso») abre en el resumen.
    _q = pr is String ? _enum(_Q.values, pr, _Q.queHacer) : (c.containsKey('paso') ? _Q.resumen : _Q.queHacer);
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
    _primeroPuesto = (c['primeroPuesto'] as bool?) ?? _primeroPuesto;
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

  void _activarExtras(bool v) {
    setState(() {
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

  /// Lo que se pregunta cuando ya viene algo hecho (calculadora o Excel): se ve solo lo que falta.
  void _precargar() {
    if (widget.inicial != null) {
      _vistas.addAll(<String>[
        for (final _Q q in _ordenCompleto)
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

  /// «Crear san»: arma lo que se creará con las respuestas y lo crea.
  SanNuevo _construirSan() => SanNuevo(
      nombre: _nombre.text.trim(),
      cuota: _porNumeros ? _valorNumero : _cuotaValor,
      moneda: _moneda,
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
      sinTope: _porNumeros && _sinTope,
      numerosPorFecha: _porNumeros ? _porFecha * (_medios ? 2 : 1) : 1,
      asignaNumeros: _asigna,
      medios: _porNumeros && _medios,
      topePersonas: modoReal && _porNumeros ? _topePersonas : null,
      fechasAMedida: _medida,
      migrar: _migrar && modoReal,
      pideFecha: _pideFecha && _preguntaOrdenNumeros && !_aMano,
      misUnidades: _ofreceLlevo ? _llevo : null,
    );

  void _crear() {
    if (!_puedeCrear || _creando) return;
    final SanNuevo san = _construirSan();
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
      st.paso = 99;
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
                child: _dropdownDia(tr('Día'), e.dia, (int v) => _cambiarCalendario(() => e.dia = v)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: e.nombre,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: campo(tr('Nombre (opcional)')),
                  onChanged: (String _) => setState(() {}),
                ),
              ),
              if (_extras.length > 1)
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: tr('Quitar este día extra'),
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
              for (final String sugerencia in <String>[tr('Regalía'), tr('Bono'), tr('Doble sueldo')])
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
          return _kFecha < 1 ? tr('Escribe cuántos números cobran en cada fecha.') : _noPareja;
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

  /// «12 números no se reparten parejo en grupos de 5. Prueba con 2, 3, 4 o 6.»
  String get _noPareja {
    final List<int> prueba = <int>[
      for (int d = 1; d <= _numeros ~/ 2; d++)
        if (_numeros % d == 0) d,
    ];
    final String sug = prueba.isEmpty ? '' : tr(' Prueba con {prueba}.', {'prueba': prueba.take(5).map((int d) => '$d').join(', ')});
    return tr('{numeros} números no se reparten parejo de {kFecha} en {kFecha}.{sug}', {'numeros': _numeros, 'kFecha': _kFecha, 'sug': sug});
  }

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
    for (int i = 0; i < ex.filas.length; i++) {
      final FilaImportada f = ex.filas[i];
      final DateTime? d = f.fecha;
      if (d == null) continue;
      if (!fechas.any((DateTime x) => x.year == d.year && x.month == d.month && x.day == d.day)) {
        return tr('Fila {v1} · {nombre}: el {fechaCorta} {year} no es una fecha de este san. '
            'Vuelve a «Traer desde Excel» y corrígela o déjala vacía.', {'v1': i + 1, 'nombre': f.nombre, 'fechaCorta': fechaCorta(d), 'year': d.year});
      }
    }
    return null;
  }

  bool get _puedeCrear => !_listaPerdida && _filaSinLugar == null && _paso1Ok && _diasOk && _primeroListo && (!_porNumeros || _fechasPorNumeros >= 2);

  // ---------- Piezas ----------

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

  /// Campo grande de la pregunta de escribir.
  Widget _campoGrande({
    required TextEditingController controlador,
    required String etiqueta,
    Key? llave,
    bool numero = false,
    String? prefijo,
    String? error,
    String? ayuda,
    required VoidCallback alEnviar,
    ValueChanged<String>? alCambiar,
  }) {
    final ThemeData t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: llave,
          controller: controlador,
          autofocus: true,
          style: t.textTheme.titleLarge,
          keyboardType: numero ? TextInputType.number : TextInputType.text,
          textCapitalization: numero ? TextCapitalization.none : TextCapitalization.sentences,
          inputFormatters: numero
              ? <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly]
              : <TextInputFormatter>[LengthLimitingTextInputFormatter(60)], // límite del servidor
          decoration: campo(etiqueta, errorText: error).copyWith(prefixText: prefijo),
          textInputAction: TextInputAction.done,
          onSubmitted: (String _) => alEnviar(),
          onChanged: (String v) {
            alCambiar?.call(v);
            setState(() {});
          },
        ),
        if (ayuda != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(ayuda, style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),
      ],
    );
  }

  /// El botón principal de abajo con la razón de por qué está apagado. Con [atras] lleva «Atrás» a la izquierda
  /// (0.41.1); sin [conSeguir] lleva solo «Atrás».
  Widget _barraSeguir(ThemeData t,
      {required String texto,
      required bool puede,
      required VoidCallback alTocar,
      String? razon,
      bool ocupado = false,
      bool atras = false,
      bool conSeguir = true}) {
    final Widget seguir = FilledButton(
      onPressed: puede && !ocupado ? alTocar : null,
      child: ocupado
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Text(texto),
              ],
            )
          : Text(texto),
    );
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (razon != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(razon,
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              if (!atras)
                seguir
              else
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: 116,
                      child: OutlinedButton.icon(
                        onPressed: _atras,
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: Text(tr('Atrás')),
                      ),
                    ),
                    if (conSeguir) ...<Widget>[
                      const SizedBox(width: 12),
                      Expanded(child: seguir),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Rótulo y chips de sugerencias bajo un campo (0.41.1). Tocar uno llena el campo; no avanza solo.
  Widget _sugeridos(ThemeData t, String rotulo, List<String> opciones, void Function(String) alTocar) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(rotulo,
              style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500, color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String o in opciones) ActionChip(label: Text(o), onPressed: () => alTocar(o)),
            ],
          ),
        ],
      ),
    );
  }

  /// «Lo que llevas»: las respuestas ya dadas antes de la pregunta de ahora (no se tocan; el resumen sigue igual).
  Widget _loQueLlevas(ThemeData t) {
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
    if (filas.isEmpty) return const SizedBox.shrink();
    final ColorScheme c = t.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Semantics(
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(tr('Lo que llevas'), style: t.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (int i = 0; i < filas.length; i++) ...<Widget>[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(filas[i].$1, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(filas[i].$2,
                              textAlign: TextAlign.end,
                              style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500)),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Cada pregunta ----------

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
                  setState(() {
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
          alTocar: () => setState(() => _pideFecha = !_pideFecha),
          fin: Switch(value: _pideFecha, onChanged: (bool v) => setState(() => _pideFecha = v)),
        ),
      );

  List<Widget> _campoTopePersonas(ThemeData t) => <Widget>[
        TextField(
          key: const Key('tope-personas'),
          controller: _topePers,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
          decoration: campo(tr('Tope de personas (opcional)'), errorText: _errorTopePersonas),
          onChanged: (String _) => setState(() {}),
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

    void elegir(int fechas) => setState(() {
          _duracionTocada = true;
          _ponerDuracion(fechas);
        });

    Widget boton(IconData icono, String nombre, Key llave, int? a) => IconButton.filled(
          key: llave,
          tooltip: nombre,
          icon: Icon(icono),
          iconSize: 28,
          style: IconButton.styleFrom(
            fixedSize: const Size(56, 56),
            backgroundColor: k.tinta,
            foregroundColor: k.tarjeta,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: a == null ? null : () => elegir(a),
        );

    Widget caja(Color fondo, Widget hijo) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.borde),
          ),
          child: hijo,
        );

    final List<(String, String)> filas = <(String, String)>[
      (tr('En cada fecha se reúnen'), _moneda.escribe(_reparteValor)),
      (tr('Cobran en cada fecha'), contar(_porFecha, tr('número'), tr('números'))),
      (tr('Cada número cobra'), _moneda.escribe(cu.cadaNumeroCobra)),
      if (ultimo != null) (tr('Termina'), tr('{diaDelMesLargo} de {year}', {'diaDelMesLargo': diaDelMesLargo(ultimo), 'year': ultimo.year})),
    ];
    return <Widget>[
      caja(
        k.tarjeta,
        Row(
          children: <Widget>[
            boton(Icons.remove_rounded, tr('Una fecha menos'), const Key('menos-fechas'), i > 0 ? v[i - 1] : null),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: MergeSemantics(
                  child: Column(
                    children: <Widget>[
                      Text('$d',
                          key: const Key('fechas-del-san'), style: estiloTitulo(48, altura: 1.1, color: k.tinta)),
                      Text(tr('fechas'), style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                    ],
                  ),
                ),
              ),
            ),
            boton(Icons.add_rounded, tr('Una fecha más'), const Key('mas-fechas'),
                i >= 0 && i + 1 < v.length ? v[i + 1] : null),
          ],
        ),
      ),
      if (error != null) ...<Widget>[
        const SizedBox(height: 12),
        ErrorConIcono(error),
      ] else if (cu.cuadra) ...<Widget>[
        const SizedBox(height: 12),
        caja(
          Color.alphaBlend(k.primarioClaro.withValues(alpha: 0.5), k.tarjeta),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(tr('Tu san de {contar} de {dinero}', {'contar': contar(_numeros, tr('número'), tr('números')), 'dinero': _moneda.escribe(_valorNumero)}),
                  style: t.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (int f = 0; f < filas.length; f++) ...<Widget>[
                if (f > 0) Divider(height: 1, thickness: 1, color: k.borde),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  // Etiqueta a la izquierda y valor a la derecha; con letra grande, si no caben, el valor baja.
                  child: MergeSemantics(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 4,
                      children: <Widget>[
                        Text(filas[f].$1, style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                        Text(filas[f].$2, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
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
            setState(() {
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
                  alCambiar: (int v) => setState(() => _topeMano = v),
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
              _opcion(tr('Crear un san'), tr('Te pregunto lo necesario, paso a paso'), false, () => setState(() => _q = _Q.nombre), flecha: true),
              if (modoReal)
                Fila(
                  titulo: tr('Pasar un san que ya empezó'),
                  etiquetaTitulo: etiquetaNuevoVisible(hoy) ? const EtiquetaNuevo() : null,
                  flecha: true,
                  subtitulo: tr('Libreta, Excel o WhatsApp'),
                  alTocar: () => setState(() {
                    _migrar = true;
                    _q = _Q.dondeLoLlevas;
                  }),
                ),
              _opcion(tr('Calcular un san primero'), tr('Pruebas números sin crear nada'), false,
                  () => Navigator.of(context).pushNamed('/calculadora'), flecha: true),
              if (entradaVisible('excel'))
                _opcion(tr('Traerlo de Excel'), tr('Subes tu lista con nombres y números'), false, () => setState(() => _q = _Q.excel),
                    flecha: true),
              if (entradaVisible('plantilla'))
                _opcion(tr('Desde una plantilla'), tr('Un san que ya guardaste'), false, () {
                  if (modoReal) {
                    hojaProximaEntrega(context);
                  } else {
                    setState(() {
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
              _opcion(tr('En libreta o WhatsApp'), tr('Te pregunto paso a paso'), false, () => setState(() => _q = _Q.nombre),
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
            _campoGrande(
                controlador: _nombre, etiqueta: tr('Nombre del san'), alEnviar: () => _enviar(_Q.nombre)),
            _sugeridos(t, tr('Nombres sugeridos'), <String>[
              tr('San de la oficina'),
              tr('San de la familia'),
              tr('San del barrio'),
              tr('San de {tr}', {'tr': tr(_meses[cajaNegra.ahora().month - 1])}),
            ], (String s) {
              _nombre.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
              setState(() {});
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
            SelectorMoneda(moneda: _moneda, alCambiar: (Moneda m) => setState(() => _moneda = m)),
            if (_moneda == Moneda.usd)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(textoTodoEnDolares,
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ),
            const SizedBox(height: 16),
            _campoGrande(
              llave: _porNumeros ? const Key('cuota-numero') : null,
              controlador: _porNumeros ? _valor : _cuota,
              etiqueta: _porNumeros ? tr('Cada número paga ({simbolo})', {'simbolo': _moneda.simbolo}) : tr('Cuota en {simbolo}', {'simbolo': _moneda.simbolo}),
              numero: true,
              error: _errorDe(_Q.cuota),
              alEnviar: () => _enviar(_Q.cuota),
              alCambiar: (String _) {
                if (_porNumeros) _sincronizar();
              },
            ),
            _sugeridos(t, tr('Montos sugeridos'), <String>[for (final int n in montosSugeridos(_moneda)) _moneda.escribe(n)], (String s) {
              final String monto = s.replaceAll(RegExp(r'\D'), '');
              final TextEditingController ctl = _porNumeros ? _valor : _cuota;
              ctl.value = TextEditingValue(text: monto, selection: TextSelection.collapsed(offset: monto.length));
              if (_porNumeros) _sincronizar();
              setState(() {});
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
                  setState(() {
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
            _campoGrande(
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
                setState(() {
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
                    setState(() => _cuando = CuandoRifa.diasAntes);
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
                      alCambiar: (int v) => setState(() => _diasAntes = v),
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
              _opcion(tr('Sí'), tr('Un porcentaje de cada entrega'), _gananciaOn, () => setState(() => _gananciaOn = true),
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
                      alCambiar: (int v) => setState(() => _gananciaPct = v),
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
    void poner(int u) => setState(() => _llevoMitades = u * 2 ~/ escala);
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

  int get _minNumeros => _porNumeros ? 2 : _minPersonas;

  /// «Seguir» de una pregunta de escribir o de elegir con control: si está bien, sigue.
  void _enviar(_Q q) {
    if (!_okDe(q)) return;
    if (q == _Q.cuantas && _porNumeros) _sincronizar();
    _avanzar();
  }

  /// Baja la plantilla; solo si de verdad se descargó (no si falló o se cerró el diálogo «Guardar») se da por bajada.
  Future<void> _descargarModelo() async {
    final bool listo = modoReal
        ? await descargarConAviso(context, nombreDePlantilla, plantillaXlsx(), tipo: _tipoXlsx)
        : await descargarConAviso(context, 'Modelo MiSan.xlsx', modeloXlsx(), tipo: _tipoXlsx); // idiomas: no
    if (listo && mounted) setState(() => _modeloBajado = true);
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
                Expanded(child: _dropdownDia(tr('Primer día'), _otroA, (int v) => _cambiarCalendario(() => _otroA = v))),
                const SizedBox(width: 12),
                Expanded(child: _dropdownDia(tr('Segundo día'), _otroB, (int v) => _cambiarCalendario(() => _otroB = v))),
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
                chip(trx('día', _diasCorto[d - 1]), _diaSemana == d, () => _cambiarCalendario(() => _diaSemana = d)),
            ],
          )
        else ...<Widget>[
          _dropdownDia(tr('Día del mes'), _diaMes, (int v) => _cambiarCalendario(() => _diaMes = v)),
          const SizedBox(height: 8),
          Text(tr('Si el mes no tiene ese día, se paga el último día del mes.'), style: suave),
        ],
      ],
    ];
  }

  // ---------- El resumen ----------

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
            alTocar: () => setState(() => _mas = !_mas),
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
              fin: PasoContador(valor: _gracia, minimo: 0, maximo: 7, alCambiar: (int v) => setState(() => _gracia = v)),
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
                        onSelectionChanged: (Set<bool> s) => setState(() => _medios = s.first),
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
                  fin: Switch(value: _entranSolos, onChanged: (bool v) => setState(() => _entranSolos = v)),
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

  // ---------- «Editar el san» (0.43.0) ----------

  bool get _modoEditar => widget.editar != null;

  /// Lo que tenía el san al abrir, para saber qué cambió.
  late final Map<String, Object?> _antes;

  /// El primer pago que tiene el san y su calendario de entonces.
  DateTime? _primeroOriginal;
  String _calendarioOriginal = '';

  /// Lo que había antes de abrir la pregunta: la flecha de volver lo repone (solo «Guardar y volver» guarda).
  Map<String, Object?>? _antesDeLaPregunta;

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
      setState(() {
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
    setState(() {
      _creando = true;
      _errorReal = null;
    });
    try {
      await editarSanReal(san.id, cambios);
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _creando = false;
        _errorReal = e.sesionVencida ? null : e.mensaje;
      });
      if (e.funcionNoExiste) hojaProximaEntrega(context);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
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
      barra = _barraSeguir(t,
          texto: _creando ? tr('Guardando…') : tr('Guardar cambios'),
          puede: hayCambios && _razonDeGuardar == null,
          ocupado: _creando,
          alTocar: _guardarCambios,
          razon: _creando || !hayCambios ? null : _razonDeGuardar);
    } else if (_q == _Q.resumen) {
      barra = _barraSeguir(t,
          texto: _creando ? tr('Creando tu san…') : tr('Crear san'),
          puede: _puedeCrear,
          ocupado: _creando,
          alTocar: _crear,
          razon: _creando ? null : _razonDeCrear,
          );
    } else if (k.seguir) {
      barra = _barraSeguir(t,
          texto: cambiando ? tr('Guardar y volver') : tr('Seguir'),
          puede: _okDe(_q),
          alTocar: () => _enviar(_q),
          // El error de un campo ya se ve bajo el campo: no se repite junto al botón.
          razon: _errorDe(_q) != null ? null : _razonDe(_q),
          atras: conAtras);
    } else if (conAtras) {
      barra = _barraSeguir(t, texto: tr('Seguir'), puede: false, alTocar: () {}, atras: true, conSeguir: false);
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
            if (conAtras) _loQueLlevas(t),
          ],
        ),
        bottomNavigationBar: barra,
      ),
    );
  }
}

/// 0.42.0: cuántas fechas puede durar un san de [numeros] números: las que reparten parejo, de 2 a 60.
List<int> duracionesDe(int numeros) => <int>[
      for (int d = 2; d <= 60 && d <= numeros; d++)
        if (numeros % d == 0) d,
    ];

/// La que propone la app: la más cercana a 10 (en un empate, la menor). [validas] va en orden y no vacía.
int duracionPropuesta(List<int> validas) =>
    validas.reduce((int a, int b) => (b - 10).abs() < (a - 10).abs() ? b : a);

/// La nota bajo el selector: hasta 5 duraciones, las más parecidas a la propuesta (en proporción), en orden.
String notaDeDuraciones(int numeros, List<int> validas) {
  if (validas.length == 1) return tr('Con {numeros} números solo puede durar {validas} fechas.', {'numeros': numeros, 'validas': validas.first});
  final int p = duracionPropuesta(validas);
  double lejos(int d) => d > p ? d / p : p / d;
  final List<int> cerca = <int>[...validas]..sort((int a, int b) {
      final int c = lejos(a).compareTo(lejos(b));
      return c != 0 ? c : a.compareTo(b);
    });
  final List<int> v = cerca.take(5).toList()..sort();
  final String lista = tr('{v} o {v2}', {'v': v.sublist(0, v.length - 1).join(', '), 'v2': v.last});
  return tr('Con {numeros} números puede durar {lista} fechas: son las que reparten parejo.', {'numeros': numeros, 'lista': lista});
}

/// H8: lo que dice «Que lo sortee la app» en la pregunta del orden de un san por números.
String textoSubtituloSorteo(int cobranPorFecha) => cobranPorFecha <= 1
    ? tr('MiSan sortea las fechas. Cada persona lleva 1 número.')
    : tr('MiSan sortea las fechas. Cada persona lleva hasta {cobranPorFecha} números y los cobra todos el mismo día.', {'cobranPorFecha': cobranPorFecha});

/// H8: lo que dice «Yo pongo las fechas».
String get textoSubtituloAMano => tr('Tú decides quién cobra cuándo. Quien lleva 2 números cobra en 2 fechas distintas.');

/// H9: «Sin tope» y «Pongo un máximo».
String get textoSubtituloSinTope => tr('Cada quien lleva los números que quiera. Cada número cobra en su propia fecha.');
String get textoSubtituloMaximo => tr('Tú decides hasta cuántos números puede llevar una persona.');
