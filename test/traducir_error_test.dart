import 'package:flutter_test/flutter_test.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/servidor/servidor_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const String codigoMalo = 'El código no es correcto o ya venció. Pide otro.';
  const String espera = 'Espera un momento antes de pedir otro código.';
  const String correoNo = 'No pudimos enviar el código a ese correo.';
  const String vencida = 'Tu sesión venció. Entra otra vez.';
  const String algo = 'Algo salió mal. Inténtalo otra vez.';
  const String sinConexion = 'No hay conexión a internet. Revisa tu señal e inténtalo de nuevo.';

  test('código malo o vencido', () {
    for (final AuthException e in <AuthException>[
      const AuthException('x', code: 'otp_expired', statusCode: '403'),
      const AuthException('x', code: 'invalid_credentials', statusCode: '400'),
      const AuthException('x', statusCode: '401'),
      const AuthException('x', statusCode: '403'),
    ]) {
      final ErrorDeServidor r = traducirError(e);
      expect(r.mensaje, codigoMalo);
      expect(r.sesionVencida, isFalse);
      expect(r.sinRed, isFalse);
    }
  });

  test('demasiados intentos', () {
    expect(traducirError(const AuthException('x', statusCode: '429')).mensaje, espera);
    expect(traducirError(const AuthException('x', code: 'over_email_send_rate_limit')).mensaje, espera);
    expect(traducirError(const AuthException('x', code: 'over_request_rate_limit')).mensaje, espera);
  });

  test('correo no permitido o altas cerradas', () {
    for (final String c in <String>['email_address_not_authorized', 'signup_disabled', 'email_address_invalid']) {
      expect(traducirError(AuthException('x', code: c, statusCode: '400')).mensaje, correoNo);
    }
  });

  test('sesión vencida: Auth y Postgrest', () {
    for (final Object e in <Object>[
      const AuthException('x', code: 'session_not_found', statusCode: '403'),
      const AuthException('x', code: 'refresh_token_not_found', statusCode: '400'),
      AuthSessionMissingException(),
      const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
      const PostgrestException(message: 'JWT expired', code: 'PGRST303'),
      const PostgrestException(message: 'x', code: '401'),
    ]) {
      final ErrorDeServidor r = traducirError(e);
      expect(r.mensaje, vencida);
      expect(r.sesionVencida, isTrue);
    }
  });

  test('sin red', () {
    final ErrorDeServidor r = traducirError(AuthRetryableFetchException(message: 'x'));
    expect(r.mensaje, sinConexion);
    expect(r.sinRed, isTrue);
    expect(traducirError(Exception('ClientException: Failed to fetch')).mensaje, algo);
  });

  test('fallo 5xx del servidor: no es «Sin conexión»', () {
    const String msg = 'No pudimos enviar el código. Inténtalo en un momento.';
    for (final AuthException e in <AuthException>[
      AuthRetryableFetchException(message: 'x', statusCode: '502'),
      AuthRetryableFetchException(message: 'x', statusCode: '503'),
      const AuthException('x', statusCode: '500'),
    ]) {
      final ErrorDeServidor r = traducirError(e);
      expect(r.mensaje, msg);
      expect(r.sinRed, isFalse);
    }
  });

  test('cualquier otro AuthException', () {
    final ErrorDeServidor r = traducirError(const AuthException('Invalid something', code: 'otra', statusCode: '400'));
    expect(r.mensaje, algo);
    expect(r.sinRed, isFalse);
    expect(r.sesionVencida, isFalse);
  });

  test('PostgrestException de una función nuestra: su mensaje tal cual', () {
    expect(traducirError(const PostgrestException(message: 'Ese san ya está lleno.', code: 'P0001')).mensaje,
        'Ese san ya está lleno.');
    expect(traducirError(const PostgrestException(message: 'Otro mensaje', code: '23505')).mensaje, 'Otro mensaje');
  });

  test('un ErrorDeServidor pasa igual y lo desconocido no se esconde como falta de red', () {
    final ErrorDeServidor propio = ErrorDeServidor('Hola');
    expect(identical(traducirError(propio), propio), isTrue);
    expect(traducirError(StateError('fallo nuestro')).mensaje, algo);
    expect(traducirError(StateError('fallo nuestro')).sinRed, isFalse);
  });

  test('ServidorSupabase.cambiar solo acepta personas y exige iguales', () async {
    final ServidorSupabase s = ServidorSupabase();
    await expectLater(s.cambiar('sanes', <String, Object?>{'nombre': 'x'}, iguales: <String, Object?>{'id': '1'}),
        throwsArgumentError);
    await expectLater(s.cambiar('personas', <String, Object?>{'nombre': 'x'}, iguales: <String, Object?>{}),
        throwsArgumentError);
  });
}
