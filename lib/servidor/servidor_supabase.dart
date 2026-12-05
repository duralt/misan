import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'servidor.dart';

/// Implementación con Supabase. Es el ÚNICO archivo que importa `supabase_flutter`.
class ServidorSupabase implements Servidor {
  ServidorSupabase();

  /// Conecta la librería con el proyecto; se llama una vez, antes de crear el servidor.
  static Future<void> iniciar(String url, String llavePublica) async {
    await Supabase.initialize(url: url, anonKey: llavePublica);
  }

  SupabaseClient get _cliente => Supabase.instance.client;

  static SesionReal? _aSesion(Session? s) {
    if (s == null) return null;
    return SesionReal(personaId: s.user.id, correo: s.user.email ?? '');
  }

  /// Traduce lo que lance la librería a [ErrorDeServidor]; sin red, el mensaje fijo.
  Future<T> _proteger<T>(Future<T> Function() accion) async {
    try {
      return await accion();
    } on ErrorDeServidor {
      rethrow;
    } on AuthRetryableFetchException {
      throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
    } on AuthException catch (e) {
      throw ErrorDeServidor(e.message);
    } on PostgrestException catch (e) {
      throw ErrorDeServidor(e.message);
    } on TimeoutException {
      throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
    } catch (e) {
      // Solo los fallos de red se dicen «Sin conexión»; lo demás es un fallo nuestro y no se esconde.
      // Se mira el nombre del tipo porque `SocketException` (dart:io) y `ClientException` (http)
      // no se pueden importar aquí sin añadir dependencias.
      final String tipo = e.runtimeType.toString();
      if (tipo.contains('SocketException') || tipo.contains('ClientException')) {
        throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
      }
      throw ErrorDeServidor('Algo salió mal. Inténtalo otra vez.');
    }
  }

  @override
  SesionReal? get sesion => _aSesion(_cliente.auth.currentSession);

  @override
  Stream<SesionReal?> get cambiosDeSesion =>
      _cliente.auth.onAuthStateChange.map((AuthState e) => _aSesion(e.session));

  @override
  Future<void> pedirCodigo(String correo) => _proteger<void>(() async {
        await _cliente.auth.signInWithOtp(email: correo, shouldCreateUser: true);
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
  Future<Object?> rpc(String funcion, [Map<String, Object?> datos = const <String, Object?>{}]) =>
      _proteger<Object?>(() async => await _cliente.rpc(funcion, params: datos));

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
  }) =>
      _proteger<void>(() async {
        var q = _cliente.from(tabla).update(valores);
        iguales.forEach((String columna, Object? valor) {
          q = q.eq(columna, valor as Object);
        });
        await q;
      });
}
