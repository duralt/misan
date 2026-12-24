import 'package:flutter/foundation.dart';

import '../servidor/servidor.dart';
import '../servidor/servidor_supabase.dart' show traducirError;
import '../version/version.dart';
import 'fallos.dart' show esFalloDelServidor;

// idiomas: fuera (lo lee quien revisa los errores en el panel, no la persona)

/// Anota solos, en el servidor, los errores que nadie atrapó (`anotar_error_app`), con o sin sesión. Nunca
/// molesta: no se espera la respuesta, no se reintenta y cualquier fallo de la llamada se ignora.
class RegistroErrores {
  /// Apagado por defecto: solo `main()` lo enciende, en la versión conectada (ni pruebas ni demostración).
  bool activo = false;

  /// La llamada al servidor (las pruebas ponen uno falso).
  Servidor Function() deServidor = () => servidor;

  /// De dónde sale la ruta actual.
  String Function() ruta = () => '/';

  /// «web» o «android».
  String plataforma = kIsWeb ? 'web' : 'android';

  /// Cuántos errores se mandan como mucho cada vez que se abre la app.
  static const int maximo = 5;

  int _mandados = 0;
  final Set<String> _vistos = <String>{};

  void anotar(Object error, [StackTrace? pila]) {
    if (!activo || _mandados >= maximo) return;
    try {
      if (_esNormal(error)) return;
      final String mensaje = _cortar(sinDatosPersonales('${_tipo(error)}: $error'), 300);
      final String traza = sinDatosPersonales('${pila ?? ''}');
      if (!_vistos.add('$mensaje\n${traza.split('\n').first}')) return;
      _mandados++;
      deServidor().rpc('anotar_error_app', <String, Object?>{
        'p_version': versionCompilada,
        'p_plataforma': plataforma,
        'p_ruta': rutaSinParametros(ruta()),
        'p_mensaje': mensaje,
        'p_pila': _cortar(traza, 2000),
      }).then<void>((Object? _) {}, onError: (Object _) {});
    } catch (_) {
      // Anotar un error nunca causa otro.
    }
  }

  /// Lo que la app ya trata como normal: sin red, sesión vencida, una regla del san o un aviso que la persona
  /// puede arreglar (la misma medida que la franja de reportar).
  static bool _esNormal(Object e) => !esFalloDelServidor(traducirError(e));

  /// En la web publicada el nombre del tipo queda abreviado: los de siempre se reconocen con `is`.
  static String _tipo(Object e) => switch (e) {
        ErrorDeServidor() => 'ErrorDeServidor',
        FlutterError() => 'FlutterError',
        TypeError() => 'TypeError',
        RangeError() => 'RangeError',
        ArgumentError() => 'ArgumentError',
        StateError() => 'StateError',
        UnimplementedError() => 'UnimplementedError',
        UnsupportedError() => 'UnsupportedError',
        ConcurrentModificationError() => 'ConcurrentModificationError',
        AssertionError() => 'AssertionError',
        FormatException() => 'FormatException',
        _ => '${e.runtimeType}',
      };

  static String _cortar(String s, int largo) => s.length <= largo ? s : s.substring(0, largo);

  /// Para las pruebas: como recién abierta.
  @visibleForTesting
  void reiniciar() {
    activo = false;
    deServidor = () => servidor;
    ruta = () => '/';
    plataforma = kIsWeb ? 'web' : 'android';
    _mandados = 0;
    _vistos.clear();
  }
}

final RegExp _correo = RegExp(r'[A-Za-z0-9._%+-]+(@|%40)[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+');
final RegExp _monto = RegExp(r'(RD|US)\$\s*-?\s*\d+([.,\u00a0\u202f]\d+)*');
final RegExp _telefono = RegExp(r'\+?(?<!\d)\d([ ()-]{0,2}\d){6,}');

/// Quita correos, montos (RD$, US$) y teléfonos (7 o más dígitos).
String sinDatosPersonales(String texto) => texto
    .replaceAll(_correo, '[correo]')
    .replaceAll(_monto, '[monto]')
    .replaceAll(_telefono, '[teléfono]');

/// Las rutas que llevan un dato después (código de invitación, san).
const Set<String> _conDato = <String>{'u', 'd', 'mi-fecha', 'recordatorios'};

/// La ruta sin parámetros: ni lo que va tras «?» o «#», ni códigos o identificadores dentro de ella.
String rutaSinParametros(String ruta) {
  final List<String> partes = <String>[];
  for (final String p in ruta.split(RegExp('[?#]')).first.split('/')) {
    if (p.isEmpty) continue;
    if (p.contains(RegExp('[0-9A-Z]'))) break;
    partes.add(p);
    if (_conDato.contains(p)) break;
  }
  return '/${partes.join('/')}';
}

final RegistroErrores registroErrores = RegistroErrores();
// idiomas: dentro
