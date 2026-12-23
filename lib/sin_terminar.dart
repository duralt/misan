import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'almacen/almacen_base.dart';
import 'datos.dart';
import 'datos.dart' as d show hoy;
import 'excel.dart';
import 'idioma.dart';
import 'paises.dart' show leerCelular;
import 'pantallas/invitar.dart' show contactosMuestra;

/// La clave del almacén donde vive la lista de sanes sin terminar (un solo JSON con versión).
const String claveSinTerminar = 'misan.sin_terminar';
const int versionSinTerminar = 1;

/// Días sin tocar un san sin terminar antes de que se borre.
const int diasDeVidaSinTerminar = 30;

String _dia(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Map<String, Object?> _m(Object? o) => Map<String, Object?>.from(o! as Map<Object?, Object?>);

DateTime _leerDia(String s) {
  final List<int> p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

// ---------- Miembros, armados y sanes a JSON y de vuelta ----------

List<Miembro> get _conocidos => <Miembro>[
      ...Gente.todos,
      ...GenteConta.todos,
      ...contactosMuestra,
    ];

Map<String, Object?> miembroAJson(Miembro m) => <String, Object?>{
      // «mid»: el identificador de la persona (el «id» lo usan las filas que la llevan).
      'mid': m.clave,
      'nombre': m.nombre,
      'telefono': m.telefono,
    };

/// El miembro de muestra con ese identificador (o, en un guardado de antes, con ese nombre), con
/// el teléfono guardado; si no es de muestra, uno importado con su mismo identificador.
Miembro miembroDeJson(Map<String, Object?> j) {
  final String nombre = j['nombre']! as String;
  final String? id = j['mid'] as String?;
  // Un guardado de antes trae «809-555-0141»: se pasa al formato internacional.
  final String crudo = (j['telefono'] as String?) ?? '';
  final String telefono = leerCelular(crudo) ?? crudo;
  for (final Miembro k in _conocidos) {
    if (id != null ? k.clave == id : k.nombre == nombre) {
      return k.telefono == telefono ? k : miembroConTelefono(k, telefono);
    }
  }
  return miembroImportado(nombre, telefono.isEmpty ? null : telefono, id: id);
}

Map<String, Object?> armadoAJson(Armado a) => <String, Object?>{
      'fechas': <String>[for (final DateTime f in a.fechas) _dia(f)],
      'personas': <Map<String, Object?>>[
        for (final PersonaArmada p in a.personas)
          <String, Object?>{'id': p.id, 'ex': p.excepcion, if (p.sinApp) 'sa': true, if (p.filaId != null) 'fi': p.filaId, ...miembroAJson(p.miembro)},
      ],
      'puestos': <Map<String, Object?>>[
        for (final Puesto p in a.puestos)
          <String, Object?>{
            'p': p.personaId,
            'n': p.numeros,
            'f': p.fecha,
            'pe': p.pedido,
            'el': p.eligio,
          },
      ],
      'cupo': a.cupo,
      'porFecha': a.porFecha,
      'tope': a.tope,
      'cuota': a.cuota,
      'escala': a.escala,
      // La elección por el enlace (0.13): sin estos campos se lee como «no abierto».
      'abiertas': a.abiertas.toList()..sort(),
      'hasta': a.eligenHasta == null ? null : _dia(a.eligenHasta!),
      'porAceptar': <Map<String, Object?>>[
        for (final PedidoEleccion e in a.porAceptar)
          <String, Object?>{'id': e.id, 'n': e.cantidad, 'f': e.fecha, ...miembroAJson(e.miembro)},
      ],
      'marcas': a.marcas,
      'gananciaPct': a.gananciaPct,
      if (a.organizaId != null) 'organizaId': a.organizaId,
    };

/// 0.33.0: quien cobra en varias fechas se abre tal cual (ya no se junta en un solo puesto sin fecha).
/// La marca «partida» que dejaba la 0.32 se quita al abrir: ya no dice nada.
Armado armadoDeJson(Map<String, Object?> j) {
  final Armado a = _armadoCrudo(j);
  if (!a.marcas.containsValue(Armado.marcaPartida)) return a;
  Armado r = a;
  for (final MapEntry<String, String> e in a.marcas.entries) {
    if (e.value == Armado.marcaPartida) r = r.sinMarca(e.key);
  }
  return r;
}

Armado _armadoCrudo(Map<String, Object?> j) => Armado(
      fechas: <DateTime>[for (final Object? f in j['fechas']! as List<Object?>) _leerDia(f! as String)],
      personas: <PersonaArmada>[
        for (final Object? p in j['personas']! as List<Object?>)
          PersonaArmada(_m(p)['id']! as String, miembroDeJson(_m(p)),
              excepcion: (_m(p)['ex'] as bool?) ?? false, sinApp: _m(p)['sa'] == true, filaId: _m(p)['fi'] as String?),
      ],
      puestos: <Puesto>[
        for (final Object? p in j['puestos']! as List<Object?>)
          Puesto(
            _m(p)['p']! as String,
            _m(p)['n']! as int,
            _m(p)['f'] as int?,
            (_m(p)['pe'] as bool?) ?? false,
            (_m(p)['el'] as bool?) ?? false,
          ),
      ],
      cupo: j['cupo']! as int,
      porFecha: j['porFecha']! as int,
      tope: j['tope']! as int,
      cuota: j['cuota']! as int,
      escala: (j['escala'] as int?) ?? 1,
      abiertas: <int>{
        for (final Object? f in (j['abiertas'] as List<Object?>?) ?? const <Object?>[]) f! as int,
      },
      eligenHasta: j['hasta'] == null ? null : _leerDia(j['hasta']! as String),
      porAceptar: <PedidoEleccion>[
        for (final Object? e in (j['porAceptar'] as List<Object?>?) ?? const <Object?>[])
          PedidoEleccion(_m(e)['id']! as String, miembroDeJson(_m(e)), _m(e)['n']! as int,
              _m(e)['f'] as int?),
      ],
      gananciaPct: (j['gananciaPct'] as int?) ?? 0,
      organizaId: j['organizaId'] as String?,
      marcas: <String, String>{
        for (final MapEntry<Object?, Object?> e
            in ((j['marcas'] as Map<Object?, Object?>?) ?? const <Object?, Object?>{}).entries)
          e.key! as String: e.value! as String,
      },
    );

Map<String, Object?> sanNuevoAJson(SanNuevo n) => <String, Object?>{
      'nombre': n.nombre,
      'cuota': n.cuota,
      'moneda': n.moneda.codigo,
      'participantes': n.participantes,
      'frecuencia': n.calendario.frecuencia.name,
      'dias': n.calendario.dias,
      'extras': <Map<String, Object?>>[
        for (final PagoExtra e in n.calendario.extras)
          <String, Object?>{'mes': e.mes, 'dia': e.dia, 'nombre': e.nombre},
      ],
      'primerPago': _dia(n.primerPago),
      'orden': n.orden.name,
      'entranSolos': n.entranSolos,
      'gracia': n.gracia,
      'dentro': n.dentro,
      'codigo': n.codigo,
      'modalidad': n.modalidad.name,
      'pagoVia': n.pagoVia.name,
      'topeNumeros': n.topeNumeros,
      'numerosPorFecha': n.numerosPorFecha,
      'numerosOcupados': n.numerosOcupados,
      'asigna': n.asignaNumeros.name,
      'apartados': n.apartados,
      'cuandoRifa': n.cuandoRifa.name,
      'diasAntesRifa': n.diasAntesRifa,
      'medios': n.medios,
      'gananciaPct': n.gananciaPct,
    };

/// Un borrador con una cantidad que no es de medio ni entera (1½) no se corrige en silencio: el
/// constructor lo rechaza con «Los números van de medio o enteros: ½, 1, 2, 3…» y quien lo lee
/// lo trata como un san que no se puede abrir (se avisa y se decide).
SanNuevo sanNuevoDeJson(Map<String, Object?> j) => _sanNuevoDeJson(j);

/// El json de un san sin terminar con las cantidades no válidas (1½, 2½…) bajadas al valor de
/// abajo, como propuesta sin confirmar: el san se abre y quien organiza la corrige. Si ya valen,
/// devuelve el mismo [j].
Map<String, Object?> jsonSanNuevoCorregido(Map<String, Object?> j) {
  final int escala = (j['medios'] as bool? ?? false) ? 2 : 1;
  final int tope = j['topeNumeros']! as int;
  final int apartados = j['apartados']! as int;
  if (cantidadValida(tope, escala) && cantidadValida(apartados, escala)) return j;
  return <String, Object?>{
    ...j,
    'topeNumeros': ajustarCantidad(tope, escala),
    'apartados': ajustarCantidad(apartados, escala),
  };
}

SanNuevo _sanNuevoDeJson(Map<String, Object?> j) => SanNuevo(
      nombre: j['nombre']! as String,
      cuota: j['cuota']! as int,
      participantes: j['participantes']! as int,
      calendario: Calendario(
        Frecuencia.values.byName(j['frecuencia']! as String),
        <int>[for (final Object? d in j['dias']! as List<Object?>) d! as int],
        extras: <PagoExtra>[
          for (final Object? e in j['extras']! as List<Object?>)
            PagoExtra(
              mes: _m(e)['mes']! as int,
              dia: _m(e)['dia']! as int,
              nombre: _m(e)['nombre']! as String,
            ),
        ],
      ),
      primerPago: _leerDia(j['primerPago']! as String),
      organiza: yo,
      orden: OrdenSan.values.byName(j['orden']! as String),
      entranSolos: j['entranSolos']! as bool,
      gracia: j['gracia']! as int,
      dentro: j['dentro']! as int,
      codigo: j['codigo']! as String,
      modalidad: ModalidadSan.values.byName(j['modalidad']! as String),
      pagoVia: PagoVia.values.byName(j['pagoVia']! as String),
      topeNumeros: j['topeNumeros']! as int,
      numerosPorFecha: j['numerosPorFecha']! as int,
      numerosOcupados: j['numerosOcupados']! as int,
      asignaNumeros: AsignaNumeros.values.byName(j['asigna']! as String),
      apartados: j['apartados']! as int,
      cuandoRifa: CuandoRifa.values.byName(j['cuandoRifa']! as String),
      diasAntesRifa: j['diasAntesRifa']! as int,
      medios: (j['medios'] as bool?) ?? false,
      gananciaPct: (j['gananciaPct'] as int?) ?? 0,
      moneda: Moneda.deCodigo(j['moneda'] as String?),
    );

Map<String, Object?> filaAJson(FilaImportada f) => <String, Object?>{
      'nombre': f.nombre,
      'telefono': f.telefono,
      'numeros': f.numeros,
      'medio': f.medio,
      'fraccion': f.fraccion,
      'total': f.total,
      'fecha': f.fechaTexto,
    };

FilaImportada filaDeJson(Map<String, Object?> j) => FilaImportada(
      nombre: j['nombre']! as String,
      telefono: (j['telefono'] as String?) ?? '',
      numeros: j['numeros'] as int?,
      medio: (j['medio'] as bool?) ?? false,
      fraccion: (j['fraccion'] as bool?) ?? false,
      total: j['total'] as int?,
      fechaTexto: (j['fecha'] as String?) ?? '',
    );

// ---------- El san sin terminar ----------

/// De dónde viene: lo que se escribe en /nuevo, una lista traída de Excel o foto, o el demo.
enum OrigenSinTerminar { nuevo, importar, demo }

/// Un san sin terminar: todo lo necesario para volver al punto exacto.
class SinTerminar {
  SinTerminar({
    required this.id,
    required this.origen,
    this.nombre = '',
    required this.tocado,
    this.paso = 0,
    Map<String, Object?>? campos,
    this.sanNuevo,
    this.filas,
    this.valor,
    this.armado,
    this.clave,
    this.enlace,
    Set<int>? avisados,
  })  : campos = campos ?? <String, Object?>{},
        avisados = avisados ?? <int>{};

  /// Para los de /nuevo es `nuevo-<clave>`; para los demás, el id del san que se arma.
  final String id;
  final OrigenSinTerminar origen;
  String nombre;

  /// La fecha del último cambio (para la cuenta de los 30 días).
  DateTime tocado;

  /// El paso de /nuevo en que iba (0 a 2).
  int paso;

  /// Lo escrito en /nuevo (todos los campos).
  Map<String, Object?> campos;

  /// El san en formación que salió de /nuevo, ya en /armar.
  Map<String, Object?>? sanNuevo;

  /// Las filas y el valor del número cuando viene de importar o foto.
  List<Map<String, Object?>>? filas;
  int? valor;

  /// El estado completo de /armar y la clave del sorteo, si ya llegó ahí.
  Armado? armado;
  String? clave;

  /// La clave del enlace «Que la gente elija» de este san (se genera al abrir la elección).
  String? enlace;

  /// Los avisos de caducidad ya dados (23, 29, 30) desde la última vez que se tocó.
  Set<int> avisados;

  bool get enArmar => armado != null;

  /// El san con el que se abre /armar, o nulo si todavía está en /nuevo.
  San? get san {
    switch (origen) {
      case OrigenSinTerminar.demo:
        return sanPorId('cooperativa');
      case OrigenSinTerminar.nuevo:
        final Map<String, Object?>? n = sanNuevo;
        return n == null ? null : sanEnFormacion(sanNuevoDeJson(n));
      case OrigenSinTerminar.importar:
        final List<Map<String, Object?>>? f = filas;
        if (f == null) return null;
        return sanDeImportacion(<FilaImportada>[for (final Map<String, Object?> x in f) filaDeJson(x)],
            valor ?? 1000,
            nombre: nombre.isEmpty ? tr('San de Excel') : nombre, id: id);
    }
  }

  String get titulo => nombre.trim().isEmpty ? tr('San sin nombre') : nombre.trim();

  /// Lo que falta: las razones de /armar o el paso de /nuevo.
  String get lineaFalta {
    final Armado? a = armado;
    if (a == null) return paso >= 99 ? tr('Falta revisar y crear el san') : tr('Vas por la pregunta {v1}', {'v1': paso < 1 ? 1 : paso});
    final List<String> r = a.razones;
    if (r.isEmpty) return tr('Listo para terminar');
    return <String>[
      r.first,
      for (final String x in r.skip(1)) x[0].toLowerCase() + x.substring(1),
    ].join(' · ');
  }

  /// Lo que falta, en pocas palabras, para una fila corta («faltan 5 números»). El detalle
  /// completo está en [lineaFalta] y en la pantalla del san.
  String get faltaCorto {
    final Armado? a = armado;
    if (a == null) return paso >= 99 ? tr('por crear') : tr('pregunta {v1}', {'v1': paso < 1 ? 1 : paso});
    final int sd = a.sinDueno;
    if (sd > 0) {
      final bool uno = sd == a.escala || (a.escala == 2 && sd == 1);
      return uno
          ? tr('falta {cantidadTexto}', {'cantidadTexto': cantidadTexto(sd, a.escala)})
          : tr('faltan {cantidadTexto}', {'cantidadTexto': cantidadTexto(sd, a.escala)});
    }
    final List<String> r = a.razones;
    if (r.isEmpty) return tr('listo para terminar');
    return r.first[0].toLowerCase() + r.first.substring(1);
  }

  /// «Lo tocaste hoy» / «ayer» / «hace 5 días» · «se borra el 4 ene».
  String lineaTocado(DateTime hoy) {
    final int d = diasSinTocar(hoy);
    final String cuando = d <= 0 ? tr('hoy') : (d == 1 ? tr('ayer') : tr('hace {d} días', {'d': d}));
    final DateTime borra = tocado.add(const Duration(days: diasDeVidaSinTerminar));
    return tr('Lo tocaste {cuando} · se borra el {diaMes}', {'cuando': cuando, 'diaMes': diaMes(borra)});
  }

  int diasSinTocar(DateTime hoy) =>
      DateTime(hoy.year, hoy.month, hoy.day).difference(DateTime(tocado.year, tocado.month, tocado.day)).inDays;

  Map<String, Object?> aJson() => <String, Object?>{
        'id': id,
        'origen': origen.name,
        'nombre': nombre,
        'tocado': _dia(tocado),
        'paso': paso,
        'campos': campos,
        if (sanNuevo != null) 'sanNuevo': sanNuevo,
        if (filas != null) 'filas': filas,
        if (valor != null) 'valor': valor,
        if (armado != null) 'armado': armadoAJson(armado!),
        if (clave != null) 'clave': clave,
        if (enlace != null) 'enlace': enlace,
        'avisados': avisados.toList(),
      };

  static SinTerminar deJson(Map<String, Object?> j) => SinTerminar(
        id: j['id']! as String,
        origen: OrigenSinTerminar.values.byName(j['origen']! as String),
        nombre: (j['nombre'] as String?) ?? '',
        tocado: _leerDia(j['tocado']! as String),
        paso: (j['paso'] as int?) ?? 0,
        campos: Map<String, Object?>.from(j['campos']! as Map<Object?, Object?>),
        sanNuevo: j['sanNuevo'] == null
            ? null
            : Map<String, Object?>.from(j['sanNuevo']! as Map<Object?, Object?>),
        filas: j['filas'] == null
            ? null
            : <Map<String, Object?>>[
                for (final Object? f in j['filas']! as List<Object?>)
                  Map<String, Object?>.from(f! as Map<Object?, Object?>),
              ],
        valor: j['valor'] as int?,
        armado: j['armado'] == null
            ? null
            : armadoDeJson(Map<String, Object?>.from(j['armado']! as Map<Object?, Object?>)),
        clave: j['clave'] as String?,
        enlace: j['enlace'] as String?,
        avisados: <int>{for (final Object? x in j['avisados']! as List<Object?>) x! as int},
      );
}

// ---------- La revisión de los 30 días ----------

/// Un aviso de caducidad: [dias] es 23, 29 o 30.
class AvisoSinTerminar {
  const AvisoSinTerminar(this.id, this.nombre, this.dias);

  final String id;
  final String nombre;
  final int dias;

  String get texto {
    final String n = nombre.trim().isEmpty ? tr('San sin nombre') : nombre.trim();
    switch (dias) {
      case 23:
        return tr('Tu san sin terminar “{n}” se borra en 7 días. Ábrelo para conservarlo.', {'n': n});
      case 29:
        return tr('Tu san sin terminar “{n}” se borra mañana. Ábrelo para conservarlo.', {'n': n});
      default:
        return tr('Se borró “{n}” porque llevaba 30 días sin terminar.', {'n': n});
    }
  }
}

class RevisionSinTerminar {
  const RevisionSinTerminar(this.avisos, this.borrar);

  final List<AvisoSinTerminar> avisos;

  /// Los ids que se borran.
  final List<String> borrar;
}

/// Función pura: qué avisar y qué borrar. A los 23 días, aviso de 7 días; a los 29, de mañana; a los
/// 30, se borra y avisa. Cada aviso sale una sola vez por cuenta (`avisados`); si se saltan días,
/// sale solo el más reciente.
RevisionSinTerminar revisarSinTerminar(List<SinTerminar> lista, DateTime hoy) {
  final List<AvisoSinTerminar> avisos = <AvisoSinTerminar>[];
  final List<String> borrar = <String>[];
  for (final SinTerminar s in lista) {
    final int d = s.diasSinTocar(hoy);
    if (d >= diasDeVidaSinTerminar) {
      borrar.add(s.id);
      avisos.add(AvisoSinTerminar(s.id, s.nombre, 30));
    } else if (d >= 29) {
      if (!s.avisados.contains(29)) avisos.add(AvisoSinTerminar(s.id, s.nombre, 29));
    } else if (d >= 23) {
      if (!s.avisados.contains(23)) avisos.add(AvisoSinTerminar(s.id, s.nombre, 23));
    }
  }
  return RevisionSinTerminar(avisos, borrar);
}

// ---------- La lista, en el almacén ----------

/// Los sanes sin terminar de esta persona: se guardan solos en el almacén del navegador.
class GestorSinTerminar extends ChangeNotifier {
  AlmacenLocal _almacen = const AlmacenNulo();

  /// Verdadero si al leer se descartó un san sin terminar que no se pudo abrir: se avisa una vez.
  bool _descartado = false;

  /// El aviso de que un san sin terminar no se pudo abrir, una sola vez; nulo si no hay.
  String? tomarAvisoDeDescarte() {
    if (!_descartado) return null;
    _descartado = false;
    return textoSinTerminarDescartado;
  }
  final List<SinTerminar> _lista = <SinTerminar>[];

  /// Los días que la demostración le suma a «hoy» (para enseñar la caducidad).
  int _desfase = 0;

  /// Los avisos de caducidad ya dados, para la bandeja (texto, día, id del san).
  final List<(String, DateTime, String)> _avisos = <(String, DateTime, String)>[];

  /// El que está abierto ahora (el que se actualiza con cada cambio).
  String? _abierto;

  List<SinTerminar> get lista => List<SinTerminar>.unmodifiable(_lista);

  String? get abierto => _abierto;

  /// «Hoy» para las cuentas de días: la fecha de la maqueta más el desfase de la demostración.
  DateTime get hoy => DateTime(d.hoy.year, d.hoy.month, d.hoy.day + _desfase);

  /// Los avisos de caducidad para la bandeja, del más nuevo al más viejo.
  List<(String, DateTime, String)> get avisos => List<(String, DateTime, String)>.unmodifiable(_avisos);

  SinTerminar? de(String id) {
    for (final SinTerminar s in _lista) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// El demo: el «San de la cooperativa» tocado hace 5 días.
  SinTerminar _demo() => SinTerminar(
        id: cooperativa.id,
        origen: OrigenSinTerminar.demo,
        nombre: cooperativa.nombre,
        tocado: DateTime(d.hoy.year, d.hoy.month, d.hoy.day - 5),
        armado: armadoCooperativa(),
      );

  /// Vuelve a como arranca la demostración: el de ejemplo y nada más.
  void reiniciar() {
    _lista
      ..clear()
      ..add(_demo());
    _avisos.clear();
    _desfase = 0;
    _abierto = null;
    _guardar();
    notifyListeners();
  }

  /// Lee el almacén; si no hay nada, el de ejemplo; si está dañado, también.
  void usarAlmacen(AlmacenLocal almacen) {
    _almacen = almacen;
    _lista.clear();
    _avisos.clear();
    _desfase = 0;
    _abierto = null;
    _descartado = false;
    final String? texto = almacen.leer(claveSinTerminar);
    if (texto == null) {
      _lista.add(_demo());
    } else {
      try {
        _leer(texto);
      } catch (_) {
        _lista
          ..clear()
          ..add(_demo());
        _avisos.clear();
        _desfase = 0;
        _descartado = true;
      }
      // Se reescribe lo guardado sin lo descartado, para avisar una sola vez.
      if (_descartado) _guardar();
    }
    notifyListeners();
  }

  void _leer(String texto) {
    final Object? raiz = jsonDecode(texto);
    if (raiz is! Map<String, Object?> || raiz['v'] != versionSinTerminar) {
      throw const FormatException('versión');
    }
    // Un san guardado con cuentas que no valen (p. ej. medio número con cuota impar) no se carga:
    // se descarta ese y los demás siguen.
    final List<SinTerminar> hechos = <SinTerminar>[];
    for (final Object? s in raiz['sanes']! as List<Object?>) {
      try {
        final SinTerminar x =
            SinTerminar.deJson(Map<String, Object?>.from(s! as Map<Object?, Object?>));
        final Map<String, Object?>? n = x.sanNuevo;
        if (n != null) {
          // Una cantidad no válida no tira el san: se baja al entero de abajo y se abre.
          final Map<String, Object?> bueno = jsonSanNuevoCorregido(n);
          sanNuevoDeJson(bueno);
          x.sanNuevo = bueno;
        }
        hechos.add(x);
      } on ArgumentError {
        _descartado = true;
        continue;
      }
    }
    final List<(String, DateTime, String)> avisos = <(String, DateTime, String)>[
      for (final Object? a in raiz['avisos']! as List<Object?>)
        (
          _m(a)['texto']! as String,
          _leerDia(_m(a)['dia']! as String),
          _m(a)['id']! as String,
        ),
    ];
    final int desfase = raiz['desfase']! as int;
    _lista
      ..clear()
      ..addAll(hechos);
    _avisos
      ..clear()
      ..addAll(avisos);
    _desfase = desfase;
  }

  void _guardar() {
    _almacen.guardar(
      claveSinTerminar,
      jsonEncode(<String, Object?>{
        'v': versionSinTerminar,
        'desfase': _desfase,
        'sanes': <Map<String, Object?>>[for (final SinTerminar s in _lista) s.aJson()],
        'avisos': <Map<String, Object?>>[
          for (final (String, DateTime, String) a in _avisos)
            <String, Object?>{'texto': a.$1, 'dia': _dia(a.$2), 'id': a.$3},
        ],
      }),
    );
  }

  /// Guarda lo que cambió en [s] (lo agrega si es nuevo), reinicia la cuenta de días y avisa.
  void guardar(SinTerminar s) {
    s.tocado = hoy;
    s.avisados.clear();
    final int i = _lista.indexWhere((SinTerminar x) => x.id == s.id);
    if (i >= 0) {
      _lista[i] = s;
    } else {
      _lista.insert(0, s);
    }
    _abierto = s.id;
    _guardar();
    notifyListeners();
  }

  /// Abrir uno lo cuenta como tocarlo: se reinicia la cuenta.
  void abrir(String id) {
    final SinTerminar? s = de(id);
    _abierto = id;
    if (s != null) {
      s.tocado = hoy;
      s.avisados.clear();
      _guardar();
    }
    notifyListeners();
  }

  /// Ya no hay uno abierto (se salió de la pantalla).
  void cerrar() {
    _abierto = null;
  }

  /// Quita el san [id] (al crearlo, al borrarlo a mano o al caducar).
  SinTerminar? borrar(String id) {
    final int i = _lista.indexWhere((SinTerminar x) => x.id == id);
    if (i < 0) return null;
    final SinTerminar quitado = _lista.removeAt(i);
    if (_abierto == id) _abierto = null;
    _guardar();
    notifyListeners();
    return quitado;
  }

  /// Devuelve un san que se acababa de borrar («Deshacer»).
  void devolver(SinTerminar s) {
    if (de(s.id) != null) return;
    _lista.insert(0, s);
    _guardar();
    notifyListeners();
  }

  /// Corre la revisión de los 30 días: guarda los avisos nuevos y borra lo que caducó.
  void revisar() {
    final RevisionSinTerminar r = revisarSinTerminar(_lista, hoy);
    if (r.avisos.isEmpty && r.borrar.isEmpty) return;
    for (final AvisoSinTerminar a in r.avisos) {
      _avisos.insert(0, (a.texto, hoy, a.id));
      de(a.id)?.avisados.add(a.dias);
    }
    _lista.removeWhere((SinTerminar s) => r.borrar.contains(s.id));
    _guardar();
    notifyListeners();
  }

  /// Para enseñarlo: suma [dias] a «hoy» y corre la revisión.
  void pasarDias(int dias) {
    _desfase += dias;
    _guardar();
    revisar();
    notifyListeners();
  }
}

/// Lo que se dice una vez cuando un san sin terminar guardado no se pudo abrir.
String get textoSinTerminarDescartado =>
    tr('No pudimos abrir tu san sin terminar. Tendrás que empezarlo de nuevo.');

/// La lista de sanes sin terminar de la app.
final GestorSinTerminar sinTerminar = GestorSinTerminar()..reiniciar();

/// Arma el san que sale de importar o de la foto y lo deja guardado como «sin terminar», con las
/// filas, para poder volver a /armar al punto exacto.
San sanSinTerminarDeImportacion(List<FilaImportada> filas, int valor, {String? nombre}) {
  final String nombreFinal = nombre ?? tr('San de Excel');
  final San san = sanDeImportacion(filas, valor, nombre: nombreFinal);
  sinTerminar.guardar(SinTerminar(
    id: san.id,
    origen: OrigenSinTerminar.importar,
    nombre: nombreFinal,
    tocado: sinTerminar.hoy,
    filas: <Map<String, Object?>>[for (final FilaImportada f in filas) filaAJson(f)],
    valor: valor,
  ));
  return san;
}
