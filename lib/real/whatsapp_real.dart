import 'dart:async';

import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';

/// Avisos por WhatsApp (0.35.0): lo que dice el servidor sobre el WhatsApp de la persona.
/// La conexión es en dos pasos: la persona manda el mensaje con su código y MiSan le pregunta por WhatsApp;
/// solo al responder SÍ queda conectado. Aquí solo se pide el código, se consulta el estado y se quita.
class EstadoWa {
  const EstadoWa({
    required this.disponible,
    required this.vinculado,
    required this.esperando,
    this.terminaEn,
  });

  /// Falso si el servidor todavía no manda avisos por WhatsApp: el bloque no sale.
  final bool disponible;
  final bool vinculado;

  /// Ya mandó el mensaje con el código; falta que responda SÍ.
  final bool esperando;

  /// Las últimas cifras del número conectado.
  final String? terminaEn;

  /// Lee la respuesta de `wa_estado` (un objeto, o una lista con un objeto). Nulo si no se entiende.
  static EstadoWa? deJson(Object? r) {
    Object? o = r;
    if (o is List && o.isNotEmpty) o = o.first;
    if (o is! Map) return null;
    return EstadoWa(
      disponible: o['disponible'] == true,
      vinculado: o['vinculado'] == true,
      esperando: o['esperando_confirmacion'] == true,
      terminaEn: o['termina_en'] == null ? null : '${o['termina_en']}',
    );
  }
}

/// El código que se pide a MiSan y el número al que se le escribe.
class CodigoWa {
  const CodigoWa({required this.codigo, required this.numero});

  final String codigo;
  final String numero;

  static CodigoWa? deJson(Object? r) {
    Object? o = r;
    if (o is List && o.isNotEmpty) o = o.first;
    if (o is! Map) return null;
    final String codigo = '${o['codigo'] ?? ''}'.trim();
    final String numero = '${o['numero'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
    if (codigo.isEmpty || numero.isEmpty) return null;
    return CodigoWa(codigo: codigo, numero: numero);
  }
}

/// Lo que la persona manda a MiSan para conectar su WhatsApp.
String mensajeDeConexionWa(String codigo) => 'Quiero recibir los avisos de MiSan. Mi código es $codigo';

/// El enlace de WhatsApp que abre el chat con MiSan y el mensaje listo.
String urlDeConexionWa(String numero, String codigo) =>
    'https://wa.me/$numero?text=${Uri.encodeComponent(mensajeDeConexionWa(codigo))}';

/// Lo que se le dice a la persona cuando algo falla (el servidor ya habla en español).
String _textoDeFallo(Object e, String respaldo) => e is ErrorDeServidor && e.mensaje.trim().isNotEmpty ? e.mensaje : respaldo;

/// Quién consulta y cambia el estado del WhatsApp de la persona. Mientras espera el SÍ, vuelve a preguntar cada
/// pocos segundos, como mucho 10 minutos; al salir de la pantalla ([dispose]) no queda ningún temporizador.
class ControlWa extends ChangeNotifier {
  static const Duration cada = Duration(seconds: 5);
  static const Duration maximo = Duration(minutes: 10);

  /// De dónde sale la hora (las pruebas la cambian).
  DateTime Function() ahora = DateTime.now;

  EstadoWa? estado;
  CodigoWa? codigo;
  String? error;
  bool ocupado = false;

  Timer? _reloj;
  DateTime? _inicio;
  bool _cerrado = false;

  bool get esperando => codigo != null || (estado?.esperando ?? false);

  /// Consulta `wa_estado`. Si falla la primera vez, el bloque simplemente no sale.
  Future<void> cargar({bool silencioso = false}) async {
    try {
      estado = EstadoWa.deJson(await servidor.rpc('wa_estado'));
      if (!silencioso) error = null;
    } on ErrorDeServidor catch (e) {
      if (!silencioso && estado != null) error = _textoDeFallo(e, '');
    } catch (_) {}
    if (_cerrado) return;
    if (estado?.vinculado ?? false) {
      codigo = null;
      _parar();
    } else if (esperando) {
      _arrancar(reiniciar: false);
    }
    notifyListeners();
  }

  /// Pide el código. El enlace de WhatsApp se abre después, en otro toque (Safari no deja abrir ventanas tras esperar).
  Future<void> pedir() async {
    if (ocupado) return;
    ocupado = true;
    error = null;
    notifyListeners();
    try {
      final CodigoWa? c = CodigoWa.deJson(await servidor.rpc('wa_pedir_codigo'));
      if (c == null) {
        error = 'No pudimos pedir el código. Intenta de nuevo en un momento.';
      } else {
        codigo = c;
        _arrancar(reiniciar: true);
      }
    } catch (e) {
      error = _textoDeFallo(e, 'No pudimos pedir el código. Revisa tu conexión e intenta de nuevo.');
    }
    ocupado = false;
    if (!_cerrado) notifyListeners();
  }

  /// Quita los avisos por WhatsApp.
  Future<void> quitar() async {
    if (ocupado) return;
    ocupado = true;
    error = null;
    notifyListeners();
    try {
      await servidor.rpc('wa_quitar');
      codigo = null;
      _parar();
      await cargar();
    } catch (e) {
      error = _textoDeFallo(e, 'No pudimos quitarlo. Revisa tu conexión e intenta de nuevo.');
    }
    ocupado = false;
    if (!_cerrado) notifyListeners();
  }

  void _arrancar({required bool reiniciar}) {
    if (reiniciar) _parar();
    if (_reloj != null) return;
    _inicio = ahora();
    _reloj = Timer.periodic(cada, (Timer _) {
      if (ahora().difference(_inicio!) > maximo) {
        _parar();
        return;
      }
      cargar(silencioso: true);
    });
  }

  void _parar() {
    _reloj?.cancel();
    _reloj = null;
  }

  @override
  void dispose() {
    _cerrado = true;
    _parar();
    super.dispose();
  }
}

/// «3 de 5 personas reciben avisos por WhatsApp» para quien organiza el san; nulo si no hay nada que decir
/// (avisos apagados, el servidor no responde o no es de quien organiza).
Future<String?> textoWaDelSan(String sanId) async {
  try {
    final Object? r = await servidor.rpc('wa_san_resumen', <String, Object?>{'p_san': sanId});
    Object? o = r;
    if (o is List && o.isNotEmpty) o = o.first;
    if (o is! Map || o['activo'] != true) return null;
    final Object? v = o['vinculados'];
    final Object? m = o['con_app'];
    if (v is! num || m is! num || m <= 0) return null;
    return '${v.toInt()} de ${m.toInt()} ${m == 1 ? 'persona recibe' : 'personas reciben'} avisos por WhatsApp';
  } catch (_) {
    return null;
  }
}
