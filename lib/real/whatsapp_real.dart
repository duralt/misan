import 'dart:async';

import 'package:flutter/foundation.dart';

import '../idioma.dart';
import '../servidor/servidor.dart';
import 'celular_propio.dart';
import 'sesion_real.dart';

/// Avisos por WhatsApp (0.35.0): lo que dice el servidor sobre el WhatsApp de la persona.
/// La conexión es en dos pasos: la persona manda el mensaje con su código y MiSan le pregunta por WhatsApp;
/// solo al responder SÍ queda conectado. Aquí solo se pide el código, se consulta el estado y se quita.
class EstadoWa {
  const EstadoWa({
    required this.disponible,
    required this.vinculado,
    required this.esperando,
    this.terminaEn,
    this.celularValidado,
    this.numero,
  });

  /// Falso si el servidor todavía no manda avisos por WhatsApp: el bloque no sale.
  final bool disponible;
  final bool vinculado;

  /// Ya mandó el mensaje con el código; falta que responda SÍ.
  final bool esperando;

  /// Las últimas cifras del número conectado.
  final String? terminaEn;

  /// 0.38.1: el celular del Perfil quedó validado por WhatsApp. Nulo si el servidor todavía no lo manda.
  final bool? celularValidado;

  /// El número público de MiSan en WhatsApp, si el servidor lo manda (solo cifras).
  final String? numero;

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
      celularValidado: o['celular_validado'] is bool ? o['celular_validado'] as bool : null,
      numero: _soloCifras(o['numero']),
    );
  }
}

String? _soloCifras(Object? v) {
  final String n = '${v ?? ''}'.replaceAll(RegExp(r'\D'), '');
  return n.isEmpty ? null : n;
}

/// Lo que se le escribe a MiSan para validar el celular (el servidor reconoce la palabra «validar»).
const String mensajeValidarCelularWa = 'Quiero validar mi celular'; // idiomas: no

/// El enlace de WhatsApp que abre el chat con MiSan con «Quiero validar mi celular».
String urlValidarCelularWa(String numero) =>
    'https://wa.me/$numero?text=${Uri.encodeComponent(mensajeValidarCelularWa)}';

/// El estado del WhatsApp de la persona para Perfil y «Tu celular» (0.38.1): se lee al cargar, al entrar a Perfil y
/// al volver a la app. Sin temporizadores. Si `wa_estado` trae `celular_validado`, se lo pasa a [celularPropio].
class WaPropio extends ChangeNotifier {
  EstadoWa? estado;

  /// El número público de MiSan en WhatsApp, el último que dio el servidor (en `wa_estado` o al pedir un código).
  String? numeroMiSan;

  Future<void>? _enCurso;
  bool _vigilando = false;

  bool get vinculado => estado?.vinculado ?? false;

  void _alCambiarSesion() {
    if (sesionReal.actual == null) limpiar();
  }

  /// Lee `wa_estado`. Sin llamadas dobles; si falla, se queda con lo que había.
  Future<void> cargar() => _enCurso ??= _leer().whenComplete(() => _enCurso = null);

  Future<void> _leer() async {
    if (!_vigilando) {
      _vigilando = true;
      sesionReal.addListener(_alCambiarSesion);
    }
    try {
      final EstadoWa? e = EstadoWa.deJson(await servidor.rpc('wa_estado'));
      if (e != null) poner(e);
    } catch (_) {}
  }

  /// Guarda el estado leído (también desde [ControlWa]).
  void poner(EstadoWa e) {
    estado = e;
    if (e.numero != null) numeroMiSan = e.numero;
    final bool? v = e.celularValidado;
    if (v != null) celularPropio.fijarValidado(v);
    notifyListeners();
  }

  void anotarNumero(String numero) {
    if (numero.isEmpty || numero == numeroMiSan) return;
    numeroMiSan = numero;
    notifyListeners();
  }

  void limpiar() {
    estado = null;
    numeroMiSan = null;
    notifyListeners();
  }
}

/// El estado del WhatsApp propio del modo real (global, como `celularPropio`).
final WaPropio waPropio = WaPropio();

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
      if (estado != null) waPropio.poner(estado!);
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
        error = tr('No pudimos pedir el código. Intenta de nuevo en un momento.');
      } else {
        codigo = c;
        waPropio.anotarNumero(c.numero);
        _arrancar(reiniciar: true);
      }
    } catch (e) {
      error = _textoDeFallo(e, tr('No pudimos pedir el código. Revisa tu conexión e intenta de nuevo.'));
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
      error = _textoDeFallo(e, tr('No pudimos quitarlo. Revisa tu conexión e intenta de nuevo.'));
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

/// Cuántas personas reciben avisos por WhatsApp en un san y cuántas usan la app, para quien organiza; nulo si no hay
/// nada que decir (avisos apagados, el servidor no responde o no es de quien organiza).
Future<({int vinculados, int conApp})?> resumenWaDelSan(String sanId) async {
  try {
    final Object? r = await servidor.rpc('wa_san_resumen', <String, Object?>{'p_san': sanId});
    Object? o = r;
    if (o is List && o.isNotEmpty) o = o.first;
    if (o is! Map || o['activo'] != true) return null;
    final Object? v = o['vinculados'];
    final Object? m = o['con_app'];
    if (v is! num || m is! num || m <= 0) return null;
    return (vinculados: v.toInt(), conApp: m.toInt());
  } catch (_) {
    return null;
  }
}

/// F18 (0.41.0): «3 de 5 personas reciben avisos por WhatsApp» o, si nadie, «Nadie recibe avisos por WhatsApp
/// todavía» (nunca «0 de 1 persona»). Con gente sin la app, «· 5 van sin la app (los llevas tú)».
String textoAvisosWaDelSan(int vinculados, int conApp, {int sinApp = 0}) {
  final String avisos = vinculados <= 0
      ? tr('Nadie recibe avisos por WhatsApp todavía')
      : tr('{vinculados} de {conApp} {v1} avisos por WhatsApp', {'vinculados': vinculados, 'conApp': conApp, 'v1': conApp == 1 ? tr('persona recibe') : tr('personas reciben')});
  if (sinApp <= 0) return avisos;
  return '$avisos · ${sinApp == 1 ? tr('1 va sin la app (la llevas tú)') : tr('{sinApp} van sin la app (los llevas tú)', {'sinApp': sinApp})}';
}

/// La línea de avisos por WhatsApp de un san para quien organiza ([textoAvisosWaDelSan]); nula si no hay nada que
/// decir.
Future<String?> textoWaDelSan(String sanId, {int sinApp = 0}) async {
  final ({int vinculados, int conApp})? r = await resumenWaDelSan(sanId);
  return r == null ? null : textoAvisosWaDelSan(r.vinculados, r.conApp, sinApp: sinApp);
}
