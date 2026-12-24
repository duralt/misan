import 'dart:async';
import 'dart:typed_data';

import 'package:misan/servidor/servidor.dart';

/// Servidor de mentira para las pruebas: todo en memoria, nunca toca la red.
class ServidorFalso implements Servidor {
  ServidorFalso({this.codigoBueno = '123456', this.sesionInicial}) : _sesion = sesionInicial;

  /// El código que este servidor acepta.
  String codigoBueno;
  final SesionReal? sesionInicial;

  /// Cada llamada queda aquí, por ejemplo «pedirCodigo:ana@ejemplo.com».
  final List<String> llamadas = <String>[];

  /// El idioma con que se pidió cada código, en orden.
  final List<String?> idiomasDeCodigo = <String?>[];

  /// Filas por tabla (personas, sanes...). Las pruebas las llenan a mano.
  final Map<String, List<Map<String, Object?>>> tablas = <String, List<Map<String, Object?>>>{
    'personas': <Map<String, Object?>>[],
    'sanes': <Map<String, Object?>>[],
  };

  /// Lo que devuelve cada función por nombre.
  final Map<String, Object?> respuestasRpc = <String, Object?>{};

  /// Los datos con que se llamó cada función, en orden (para comprobar los parámetros).
  final List<(String, Map<String, Object?>)> datosRpc = <(String, Map<String, Object?>)>[];

  /// Si es verdadero, `armar_san` rechaza lo mismo que el servidor real (tope por persona, cupo, fechas, cobros).
  bool estricto = false;

  /// Las reglas de `armar_san` con DB43 (0.33.0: varios cobros por persona en fechas distintas; cada cobro de 1 a
  /// `numeros_por_fecha`; la suma de sus cobros = sus números; el tope por persona solo si el san lo tiene) sobre
  /// la fila del san en [tablas].
  void _validarArmar(Map<String, Object?> d) {
    final Map<String, Object?> san = tablas['sanes']!.firstWhere((Map<String, Object?> x) => '${x['id']}' == '${d['p_san']}');
    final num cupo = san['cupo']! as num;
    final num porFecha = san['numeros_por_fecha']! as num;
    final num? tope = san['tope_por_persona'] as num?;
    final bool sorteo = san['orden'] == 'sorteo_app';
    final List<Object?> fechas = d['p_fechas']! as List<Object?>;
    final List<Object?> gente = d['p_gente']! as List<Object?>;
    final int n = cupo ~/ porFecha;
    if (fechas.length != n) throw ErrorDeServidor('El san necesita $n fechas y vienen ${fechas.length}');
    // DB46: con fechas a la medida, las fechas del armado siguen siendo estrictamente crecientes y sin repetir.
    if (san['frecuencia'] == 'a_medida') {
      final List<String> f = <String>[for (final Object? x in fechas) '${(x! as Map<Object?, Object?>)['fecha']}'];
      for (int i = 1; i < f.length; i++) {
        if (f[i].compareTo(f[i - 1]) <= 0) throw ErrorDeServidor('Las fechas tienen que ir en orden y sin repetirse.');
      }
      final Object? delSan = san['fechas'];
      if (delSan is List && delSan.join(',') != f.join(',')) {
        throw ErrorDeServidor('Las fechas del armado no son las del san.');
      }
    }
    int orgs = 0;
    num total = 0;
    final Map<int, num> sumas = <int, num>{};
    for (final Object? x in gente) {
      final Map<Object?, Object?> g = x! as Map<Object?, Object?>;
      if (g['yo'] == true) orgs++;
      final num numeros = g['numeros']! as num;
      final String nombre = '${g['nombre'] ?? g['miembro_id']}';
      if (orgs > 1) throw ErrorDeServidor('Solo una persona puede ser quien organiza');
      if (numeros <= 0) throw ErrorDeServidor('$nombre tiene que llevar más de cero números');
      if (tope != null && numeros > tope) throw ErrorDeServidor('$nombre pasa el tope de $tope por persona');
      final List<Object?> cobros = (g['cobros'] as List<Object?>?) ?? const <Object?>[];
      num suma = 0;
      final Set<int> suyas = <int>{};
      for (final Object? c in cobros) {
        final Map<Object?, Object?> k = c! as Map<Object?, Object?>;
        if ((k['numeros']! as num) > porFecha) {
          throw ErrorDeServidor('Una persona no puede llevar más números de los que se cobran en una fecha.');
        }
        if (!suyas.add(k['n']! as int)) throw ErrorDeServidor('$nombre aparece dos veces en la misma fecha');
        if (sorteo && k['pedido'] != true) {
          throw ErrorDeServidor('En un san que se sortea en la app solo se colocan a mano los turnos pedidos');
        }
        suma += k['numeros']! as num;
        sumas[k['n']! as int] = (sumas[k['n']! as int] ?? 0) + (k['numeros']! as num);
      }
      if (!(sorteo && cobros.isEmpty) && suma != numeros) {
        throw ErrorDeServidor('$nombre lleva $numeros números pero sus cobros suman $suma');
      }
      total += numeros;
    }
    if (orgs == 0) total += 1;
    if (total < cupo) throw ErrorDeServidor('Faltan ${cupo - total} números por repartir');
    if (total > cupo) throw ErrorDeServidor('Sobran ${total - cupo} números: el cupo es $cupo');
    for (int i = 1; i <= n; i++) {
      final num r = sumas[i] ?? 0;
      if ((!sorteo && r != porFecha) || (sorteo && r > porFecha)) throw ErrorDeServidor('La fecha $i suma $r de $porFecha');
    }
  }

  /// DB46: `crear_san` con [estricto]. Si [conoceAMedida] es falso, se porta como la base vieja (rechaza la
  /// frecuencia nueva con «Revisa los datos del san»).
  bool conoceAMedida = true;

  void _validarCrear(Map<String, Object?> d) {
    final Map<String, Object?> p = Map<String, Object?>.from(d['p']! as Map<Object?, Object?>);
    final String frecuencia = '${p['frecuencia']}';
    if (!<String>['semanal', 'quincenal', 'mensual', if (conoceAMedida) 'a_medida'].contains(frecuencia)) {
      throw ErrorDeServidor('Revisa los datos del san');
    }
    // 0.40.0: un san «por migrar» acepta fechas pasadas y lleva el orden a mano; uno normal sigue rechazándolas.
    final bool migrar = p['migrar'] == true;
    if (migrar && p['orden'] != 'a_mano') throw ErrorDeServidor('Un san que se migra lleva el orden a mano.');
    final DateTime h0 = DateTime.now();
    final String hoyIso0 =
        '${h0.year.toString().padLeft(4, '0')}-${h0.month.toString().padLeft(2, '0')}-${h0.day.toString().padLeft(2, '0')}';
    if (!migrar && frecuencia != 'a_medida' && '${p['primer_pago']}'.compareTo(hoyIso0) < 0) {
      throw ErrorDeServidor('La primera fecha ya pasó.');
    }
    if (frecuencia != 'a_medida') return;
    if (p['orden'] == 'sorteo_app') throw ErrorDeServidor('Este san tiene las fechas a la medida: se ponen a mano.');
    if (p['orden'] == 'rifa_cada_entrega') throw ErrorDeServidor('Este san tiene las fechas a la medida: se ponen a mano.');
    final List<String> f = <String>[for (final Object? x in (p['fechas'] as List<Object?>? ?? const <Object?>[])) '$x'];
    final num cupo = p['cupo']! as num;
    final num npf = (p['numeros_por_fecha'] as num?) ?? 1;
    final int k = cupo ~/ npf;
    if (f.length != k) throw ErrorDeServidor('Con $cupo números y $npf por fecha hacen falta $k fechas.');
    for (int i = 1; i < f.length; i++) {
      if (f[i].compareTo(f[i - 1]) <= 0) throw ErrorDeServidor('Las fechas tienen que ir en orden y sin repetirse.');
    }
    final DateTime h = DateTime.now();
    final String hoyIso =
        '${h.year.toString().padLeft(4, '0')}-${h.month.toString().padLeft(2, '0')}-${h.day.toString().padLeft(2, '0')}';
    if (!migrar && f.first.compareTo(hoyIso) < 0) throw ErrorDeServidor('La primera fecha ya pasó.');
  }

  /// 0.33.3: `activar_san` con [estricto] pide lo mismo que el servidor real: en cada fecha del san, lo que suman los
  /// cobros guardados en [tablas] tiene que ser `numeros_por_fecha` («La fecha 3 suma 0 números y tiene que sumar 1»).
  /// Antes el servidor de mentira aceptaba activar un san sin cobros guardados.
  void _validarActivar(Map<String, Object?> d) {
    final String sanId = '${d['p_san']}';
    final Map<String, Object?> san = tablas['sanes']!.firstWhere((Map<String, Object?> x) => '${x['id']}' == sanId);
    final num porFecha = san['numeros_por_fecha']! as num;
    final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
      for (final Map<String, Object?> f in tablas['fechas'] ?? <Map<String, Object?>>[])
        if ('${f['san_id']}' == sanId) f,
    ]..sort((Map<String, Object?> a, Map<String, Object?> b) => (a['n']! as num).compareTo(b['n']! as num));
    for (final Map<String, Object?> f in fechas) {
      num suma = 0;
      for (final Map<String, Object?> c in tablas['cobros'] ?? <Map<String, Object?>>[]) {
        if ('${c['fecha_id']}' == '${f['id']}') suma += c['numeros']! as num;
      }
      if (suma != porFecha) throw ErrorDeServidor('La fecha ${f['n']} suma $suma números y tiene que sumar $porFecha');
    }
  }

  /// Si no es null, se corre al llamar una función (para que el servidor falso cambie sus tablas).
  void Function(String funcion, Map<String, Object?> datos)? alLlamar;

  final StreamController<SesionReal?> _cambios = StreamController<SesionReal?>.broadcast();
  SesionReal? _sesion;
  ErrorDeServidor? _error;

  /// Si no es null, cada llamada espera este tiempo (para probar el doble toque).
  Duration? demora;

  Future<void> _esperar() async {
    final Duration? d = demora;
    if (d != null) await Future<void>.delayed(d);
  }

  /// La sesión vence sin que la persona haga nada (el servidor avisa que ya no hay sesión).
  void vencerSesion() {
    _sesion = null;
    _cambios.add(null);
  }

  /// La próxima llamada que llegue al servidor falla con [error] (una sola vez).
  void fallarCon(ErrorDeServidor error) => _error = error;

  void _revisar() {
    final ErrorDeServidor? e = _error;
    if (e != null) {
      _error = null;
      throw e;
    }
  }

  /// Lo que contesta el servidor sobre si la cuenta de la sesión sigue viva (falso: la cuenta ya no existe).
  bool cuentaViva = true;

  @override
  Future<bool> cuentaSigueViva() async {
    llamadas.add('cuentaSigueViva');
    if (!cuentaViva) vencerSesion();
    return cuentaViva;
  }

  @override
  SesionReal? get sesion => _sesion;

  @override
  Stream<SesionReal?> get cambiosDeSesion => _cambios.stream;

  @override
  Future<void> pedirCodigo(String correo, {String? idioma}) async {
    llamadas.add('pedirCodigo:$correo');
    idiomasDeCodigo.add(idioma);
    await _esperar();
    _revisar();
  }

  @override
  Future<SesionReal> entrarConCodigo(String correo, String codigo) async {
    llamadas.add('entrarConCodigo:$correo:$codigo');
    await _esperar();
    _revisar();
    if (codigo != codigoBueno) throw ErrorDeServidor('Código incorrecto o vencido.');
    final SesionReal s = SesionReal(personaId: sesionInicial?.personaId ?? 'persona-${correo.hashCode.abs()}', correo: correo);
    _sesion = s;
    _cambios.add(s);
    return s;
  }

  @override
  Future<void> salir() async {
    llamadas.add('salir');
    await _esperar();
    _revisar();
    _sesion = null;
    _cambios.add(null);
  }

  @override
  Future<Object?> rpc(String funcion, [Map<String, Object?> datos = const <String, Object?>{}]) async {
    llamadas.add('rpc:$funcion');
    datosRpc.add((funcion, datos));
    await _esperar();
    _revisar();
    if (estricto && funcion == 'armar_san') _validarArmar(datos);
    if (estricto && funcion == 'crear_san') _validarCrear(datos);
    if (estricto && funcion == 'activar_san') _validarActivar(datos);
    alLlamar?.call(funcion, datos);
    return respuestasRpc[funcion];
  }

  @override
  Future<List<Map<String, Object?>>> leer(
    String tabla, {
    String columnas = '*',
    Map<String, Object?> iguales = const <String, Object?>{},
    String? orden,
  }) async {
    llamadas.add('leer:$tabla');
    await _esperar();
    _revisar();
    final List<Map<String, Object?>> filas = (tablas[tabla] ?? <Map<String, Object?>>[])
        .where((Map<String, Object?> f) => iguales.entries.every((MapEntry<String, Object?> e) => f[e.key] == e.value))
        .map((Map<String, Object?> f) => Map<String, Object?>.from(f))
        .toList();
    return filas;
  }

  @override
  Future<void> cambiar(
    String tabla,
    Map<String, Object?> valores, {
    required Map<String, Object?> iguales,
  }) async {
    if (tabla != 'personas' || iguales.isEmpty) {
      throw ArgumentError('cambiar solo acepta la tabla personas y exige iguales.');
    }
    llamadas.add('cambiar:$tabla');
    await _esperar();
    _revisar();
    for (final Map<String, Object?> f in tablas[tabla] ?? <Map<String, Object?>>[]) {
      if (iguales.entries.every((MapEntry<String, Object?> e) => f[e.key] == e.value)) f.addAll(valores);
    }
  }

  /// Las capturas subidas: ruta -> bytes.
  final Map<String, Uint8List> capturas = <String, Uint8List>{};

  @override
  Future<void> guardarCuentaCobro(Map<String, Object?> fila) async {
    llamadas.add('guardarCuentaCobro');
    datosRpc.add(('guardarCuentaCobro', fila));
    await _esperar();
    _revisar();
    final String yo = _sesion?.personaId ?? '';
    final List<Map<String, Object?>> t = tablas.putIfAbsent('cuentas_cobro', () => <Map<String, Object?>>[]);
    t.removeWhere((Map<String, Object?> f) => f['persona_id'] == yo);
    t.add(<String, Object?>{...fila, 'persona_id': yo});
  }

  @override
  Future<String> subirCaptura(Uint8List bytes, String extension) async {
    llamadas.add('subirCaptura');
    await _esperar();
    _revisar();
    final String ruta = '${_sesion?.personaId ?? 'nadie'}/captura-${capturas.length + 1}.$extension';
    capturas[ruta] = bytes;
    return ruta;
  }

  @override
  Future<String> enlaceCaptura(String ruta) async {
    llamadas.add('enlaceCaptura:$ruta');
    await _esperar();
    _revisar();
    return 'https://ejemplo.invalid/$ruta';
  }
}
