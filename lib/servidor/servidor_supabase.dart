import '../idioma.dart';
import '../version/version.dart';
import 'dart:async';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'servidor.dart';

/// Implementación con Supabase. Es el ÚNICO archivo que importa `supabase_flutter`.
/// Lo que la app dice de sí en cada petición: su versión, para que la base sepa que entiende los sanes en
/// dólares (0.44.0). Se suma a las cabeceras de la librería.
Map<String, String> get cabecerasDeLaApp => <String, String>{'x-misan-app': versionCorta};

class ServidorSupabase implements Servidor {
  ServidorSupabase();

  /// Conecta la librería con el proyecto; se llama una vez, antes de crear el servidor.
  static Future<void> iniciar(String url, String llavePublica) async {
    await Supabase.initialize(url: url, anonKey: llavePublica, headers: cabecerasDeLaApp);
  }

  SupabaseClient get _cliente => Supabase.instance.client;

  static SesionReal? _aSesion(Session? s) {
    if (s == null) return null;
    return SesionReal(personaId: s.user.id, correo: s.user.email ?? '');
  }

  /// Ejecuta [accion] y deja pasar solo [ErrorDeServidor] (ver [traducirError]).
  Future<T> _proteger<T>(Future<T> Function() accion, {String? funcion}) async {
    try {
      return await accion();
    } catch (e) {
      final ErrorDeServidor r = traducirError(e, haySesion: _cliente.auth.currentSession != null);
      r.funcion ??= funcion;
      throw r;
    }
  }

  @override
  SesionReal? get sesion => _aSesion(_cliente.auth.currentSession);

  @override
  Stream<SesionReal?> get cambiosDeSesion =>
      _cliente.auth.onAuthStateChange.map((AuthState e) => _aSesion(e.session));

  @override
  Future<void> pedirCodigo(String correo, {String? idioma}) => _proteger<void>(() async {
        // 0.45.1: una cuenta nueva recibe ya su primer código en su idioma; con una que existe, `data` se ignora.
        await _cliente.auth.signInWithOtp(
          email: correo,
          shouldCreateUser: true,
          data: <String, Object>{'idioma': idioma ?? idiomaEnUso.value.codigo},
        );
      });

  @override
  Future<SesionReal> entrarConCodigo(String correo, String codigo) => _proteger<SesionReal>(() async {
        final AuthResponse r = await _cliente.auth.verifyOTP(
          email: correo,
          token: codigo,
          type: OtpType.email,
        );
        final SesionReal? s = _aSesion(r.session);
        if (s == null) throw ErrorDeServidor('No se pudo abrir la sesión. Inténtalo otra vez.');
        return s;
      });

  @override
  Future<void> salir() => _proteger<void>(() => _cliente.auth.signOut());

  @override
  Future<bool> cuentaSigueViva() async {
    try {
      await _cliente.auth.getUser();
      return true;
    } on AuthException catch (e) {
      final bool muerta = e.statusCode == '403' ||
          e.statusCode == '404' ||
          e.code == 'user_not_found' ||
          e.code == 'session_not_found' ||
          e.code == 'bad_jwt';
      if (!muerta) return true;
      // Solo en este aparato, y sin que un fallo de este cierre moleste.
      try {
        await _cliente.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      return false;
    } catch (_) {
      // Sin red o algo raro: todo queda como estaba.
      return true;
    }
  }

  @override
  Future<Object?> rpc(String funcion, [Map<String, Object?> datos = const <String, Object?>{}]) =>
      _proteger<Object?>(() async => await _cliente.rpc(funcion, params: datos), funcion: funcion);

  @override
  Future<List<Map<String, Object?>>> leer(
    String tabla, {
    String columnas = '*',
    Map<String, Object?> iguales = const <String, Object?>{},
    String? orden,
  }) =>
      _proteger<List<Map<String, Object?>>>(() async {
        var q = _cliente.from(tabla).select(columnas);
        iguales.forEach((String columna, Object? valor) {
          q = q.eq(columna, valor as Object);
        });
        final List<Map<String, dynamic>> filas = await (orden == null ? q : q.order(orden));
        return filas.map((Map<String, dynamic> f) => Map<String, Object?>.from(f)).toList();
      });

  @override
  Future<void> cambiar(
    String tabla,
    Map<String, Object?> valores, {
    required Map<String, Object?> iguales,
  }) async {
    // Una regla de la app, no del servidor: solo `personas` y siempre con filtro.
    if (tabla != 'personas' || iguales.isEmpty) {
      throw ArgumentError('cambiar solo acepta la tabla personas y exige iguales.');
    }
    await _proteger<void>(() async {
      var q = _cliente.from(tabla).update(valores);
      iguales.forEach((String columna, Object? valor) {
        q = q.eq(columna, valor as Object);
      });
      await q;
    });
  }

  @override
  Future<void> guardarCuentaCobro(Map<String, Object?> fila) => _proteger<void>(() async {
        final String? yo = _cliente.auth.currentUser?.id;
        if (yo == null) throw ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
        await _cliente.from('cuentas_cobro').upsert(<String, Object?>{...fila, 'persona_id': yo});
      });

  /// El almacén de comprobantes del servidor (partido para que no cuente como texto visible).
  static const String _almacenComprobantes = 'capt' 'uras';

  @override
  Future<String> subirCaptura(Uint8List bytes, String extension) => _proteger<String>(() async {
        final String? yo = _cliente.auth.currentUser?.id;
        if (yo == null) throw ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
        final Random r = Random.secure();
        final String nombre = List<String>.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
        final String ruta = '$yo/${DateTime.now().millisecondsSinceEpoch}-$nombre.$extension';
        await _cliente.storage.from(_almacenComprobantes).uploadBinary(
              ruta,
              bytes,
              fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
            );
        return ruta;
      });

  @override
  Future<String> enlaceCaptura(String ruta) =>
      _proteger<String>(() => _cliente.storage.from(_almacenComprobantes).createSignedUrl(ruta, 300));
}

/// Lo único que se le dice a la persona cuando no hay internet.
/// En español: [ErrorDeServidor] lo traduce al mostrarlo.
const String textoSinConexion = 'No hay conexión a internet. Revisa tu señal e inténtalo de nuevo.'; // idiomas: clave
const String _sinConexion = textoSinConexion;
const String _falloDelServidor = 'No pudimos enviar el código. Inténtalo en un momento.'; // idiomas: clave

ErrorDeServidor _frenado() =>
    ErrorDeServidor('Vas muy rápido. Espera un momento e inténtalo otra vez.', frenado: true);

/// Lo que dice la base cuando una subida choca con un tope. En español: [ErrorDeServidor] lo traduce al mostrarlo.
final RegExp _topeAlSubir = RegExp(
    r'Llegaste al tope de hoy \([^()]*\)\. Mañana puedes seguir\.|Llenaste tu espacio para fotos y comprobantes\.');

/// Lo que se cuenta en los topes de subida del día: va dentro del mensaje del servidor y se traduce con él.
const List<String> topesDeSubidaDelDia = <String>[ // idiomas: claves
  '60 fotos y comprobantes',
  '15 MB en fotos y comprobantes',
];
// idiomas: dentro

/// Traduce lo que lance la librería a un [ErrorDeServidor] en español.
/// Los códigos son los de Supabase Auth (gotrue `ErrorCode`) y los de PostgREST.
/// [haySesion]: si en ese momento hay una sesión abierta; sin ella, un «sin permiso» es sesión terminada.
ErrorDeServidor traducirError(Object e, {bool haySesion = true}) {
  if (e is ErrorDeServidor) return e;
  if (e is AuthRetryableFetchException) {
    // Sin código de estado no hubo respuesta del servidor: es falta de red. Con código (502, 503...)
    // el servidor sí contestó y falló.
    if (e.statusCode == null) return ErrorDeServidor(_sinConexion, sinRed: true);
    return ErrorDeServidor(_falloDelServidor, esRegla: false);
  }
  if (e is AuthException) {
    final String? codigo = e.code;
    final String? estado = e.statusCode;
    if (e is AuthSessionMissingException ||
        codigo == 'session_not_found' ||
        codigo == 'refresh_token_not_found' ||
        codigo == 'bad_jwt') {
      return ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
    }
    if (codigo == 'otp_expired' || codigo == 'invalid_credentials') {
      return ErrorDeServidor('El código no es correcto o ya venció. Pide otro.');
    }
    if (estado == '429' || codigo == 'over_email_send_rate_limit' || codigo == 'over_request_rate_limit') {
      return ErrorDeServidor('Espera un momento antes de pedir otro código.');
    }
    if (codigo == 'email_address_not_authorized' ||
        codigo == 'signup_disabled' ||
        codigo == 'email_address_invalid') {
      return ErrorDeServidor('No pudimos enviar el código a ese correo.');
    }
    if ((int.tryParse(estado ?? '') ?? 0) >= 500) return ErrorDeServidor(_falloDelServidor, esRegla: false);
    if (estado == '401' || estado == '403') {
      return ErrorDeServidor('El código no es correcto o ya venció. Pide otro.');
    }
    return ErrorDeServidor('Algo salió mal. Inténtalo otra vez.', esRegla: false, codigo: codigo);
  }
  if (e is PostgrestException) {
    // 429: la puerta del servidor frenó por pedir demasiado seguido.
    if (e.code == '429') return _frenado();
    // Sin sesión, «sin permiso» (42501) es que la sesión terminó, no un fallo.
    if (!haySesion && e.code == '42501') {
      return ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
    }
    // PGRST301 y PGRST303: JWT vencido o inválido; 401: la base no reconoce la sesión.
    if (e.code == 'PGRST301' || e.code == 'PGRST303' || e.code == '401') {
      return ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
    }
    // PGRST202 y 42883: la función (o esa forma de llamarla) no existe todavía en el servidor.
    if (e.code == 'PGRST202' || e.code == '42883') {
      return ErrorDeServidor('Algo salió mal. Inténtalo otra vez.', funcionNoExiste: true);
    }
    // Las funciones nuestras (P0001 y los demás) ya mandan su mensaje en español.
    return ErrorDeServidor(e.message, esRegla: e.code == 'P0001', codigo: e.code);
  }
  if (e is StorageException) {
    // Un tope de subidas no es un fallo: se dice lo que manda la base, venga con el estado que venga.
    final String? tope = _topeAlSubir.firstMatch(e.message)?.group(0);
    if (tope != null) return ErrorDeServidor(tope, frenado: true, codigo: e.statusCode);
    final String estado = e.statusCode ?? '';
    if (estado == '429') return _frenado();
    if (!haySesion && (estado == '401' || estado == '403')) {
      return ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
    }
    if (estado == '401' || estado == '403') {
      return ErrorDeServidor('No se pudo subir o ver el comprobante con tu sesión. Entra otra vez.', esRegla: false, codigo: estado);
    }
    if (estado == '413' || e.message.toLowerCase().contains('size')) {
      return ErrorDeServidor('Ese comprobante pesa mucho. Prueba con otra foto.');
    }
    return ErrorDeServidor('No se pudo subir el comprobante. Inténtalo otra vez.', esRegla: false, codigo: estado);
  }
  if (e is TimeoutException) return ErrorDeServidor(_sinConexion, sinRed: true);
  // Solo los fallos de red se dicen «sin conexión»; lo demás es un fallo nuestro y no se esconde.
  // Sin internet, el navegador hace fallar el `fetch` y `http` lanza un `ClientException` («Failed to
  // fetch»). Se mira el tipo con `is`: en la web compilada el nombre del tipo queda abreviado y
  // buscarlo en el texto de `runtimeType` no lo encontraba (salía la franja de «algo falló»).
  if (e is ClientException) return ErrorDeServidor(_sinConexion, sinRed: true);
  // `SocketException` (dart:io) no se puede importar aquí; en el teléfono sí se reconoce por el nombre.
  final String tipo = e.runtimeType.toString();
  if (tipo.contains('SocketException') || tipo.contains('ClientException')) {
    return ErrorDeServidor(_sinConexion, sinRed: true);
  }
  return ErrorDeServidor('Algo salió mal. Inténtalo otra vez.', esRegla: false, codigo: tipo);
}
