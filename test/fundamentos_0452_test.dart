import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/idioma.dart';
import 'package:misan/real/registro_errores.dart';
import 'package:misan/red_de_seguridad.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/version/aviso_apk.dart' show maxLetrasNovedad;

import 'servidor_falso.dart';

/// 0.45.2: los errores se anotan solos y la página web dice su idioma. Datos inventados.
class _ServidorSinFuncion extends ServidorFalso {
  @override
  Future<Object?> rpc(String funcion, [Map<String, Object?> datos = const <String, Object?>{}]) =>
      Future<Object?>.error(ErrorDeServidor('Algo salió mal.', funcionNoExiste: true));
}

ServidorFalso _preparar() {
  final ServidorFalso f = ServidorFalso();
  registroErrores
    ..reiniciar()
    ..activo = true
    ..deServidor = (() => f)
    ..ruta = (() => '/u/K7M2QX9P')
    ..plataforma = 'web';
  return f;
}

void main() {
  tearDown(registroErrores.reiniciar);

  test('apagado (pruebas y demostración) no manda nada', () {
    final ServidorFalso f = _preparar()..llamadas.clear();
    registroErrores.activo = false;
    registroErrores.anotar(StateError('x'));
    expect(f.llamadas, isEmpty);
  });

  test('manda sin sesión, con sus datos y sin correos, teléfonos ni montos', () {
    final ServidorFalso f = _preparar();
    registroErrores.anotar(StateError('ana@ejemplo.com 809-555-0123 RD\$1,500.00 US\$ 20 8095550199'),
        StackTrace.fromString('#0 f (ana@ejemplo.com)\n#1 g (main.dart:10:3)'));
    expect(f.llamadas, <String>['rpc:anotar_error_app']);
    final Map<String, Object?> d = f.datosRpc.single.$2;
    expect(d['p_version'], '0.45.2+160');
    expect(d['p_plataforma'], 'web');
    expect(d['p_ruta'], '/u');
    expect(d['p_mensaje'], 'StateError: Bad state: [correo] [teléfono] [monto] [monto] [teléfono]');
    expect(d['p_pila'], '#0 f ([correo])\n#1 g (main.dart:10:3)');
  });

  test('como mucho 5, sin repetir y con el mensaje recortado', () {
    final ServidorFalso f = _preparar();
    final StackTrace pila = StackTrace.fromString('#0 f\n#1 g');
    registroErrores.anotar(StateError('a' * 500), pila);
    registroErrores.anotar(StateError('a' * 500), pila);
    expect(f.datosRpc, hasLength(1));
    expect((f.datosRpc.single.$2['p_mensaje']! as String).length, 300);
    for (int i = 0; i < 10; i++) {
      registroErrores.anotar(StateError('error $i'), pila);
    }
    expect(f.datosRpc, hasLength(RegistroErrores.maximo));
  });

  test('lo que la app trata como normal no se manda', () {
    final ServidorFalso f = _preparar();
    for (final Object e in <Object>[
      ErrorDeServidor('Sin conexión', sinRed: true),
      ErrorDeServidor('Tu sesión venció.', sesionVencida: true),
      ErrorDeServidor('Solo quedan 2 números'),
      TimeoutException('tarde'),
    ]) {
      registroErrores.anotar(e);
    }
    expect(f.datosRpc, isEmpty);
  });

  test('si la función no está en el servidor, o no hay servidor, no pasa nada', () async {
    _preparar();
    registroErrores.deServidor = _ServidorSinFuncion.new;
    registroErrores.anotar(StateError('uno'));
    registroErrores.deServidor = () => throw StateError('sin servidor');
    registroErrores.anotar(StateError('dos'));
    await Future<void>.delayed(Duration.zero);
  });

  test('la ruta va sin parámetros', () {
    expect(rutaSinParametros('/nuevo?cuota=500'), '/nuevo');
    expect(rutaSinParametros('/mi-fecha/abc'), '/mi-fecha');
    expect(rutaSinParametros('/registro/correo-codigo'), '/registro/correo-codigo');
    expect(rutaSinParametros('/'), '/');
  });

  testWidgets('los dos manejadores anotan el error', (WidgetTester tester) async {
    final FlutterExceptionHandler? antes = FlutterError.onError;
    final bool Function(Object, StackTrace)? antesPlataforma = PlatformDispatcher.instance.onError;
    final ServidorFalso f = _preparar();
    FlutterError.onError = (FlutterErrorDetails d) {};
    instalarRedDeSeguridad();
    FlutterError.onError!(FlutterErrorDetails(exception: StateError('en un toque')));
    PlatformDispatcher.instance.onError!(StateError('fuera del cuadro'), StackTrace.empty);
    FlutterError.onError = antes;
    PlatformDispatcher.instance.onError = antesPlataforma;
    olvidarAvisoDeFallo();
    expect(f.datosRpc, hasLength(2));
  });

  test('la página recibe el idioma en uso al arrancar y al cambiar', () {
    final void Function(String, String) antes = escribirEnLaPagina;
    final List<String> puestos = <String>[];
    escribirEnLaPagina = (String idioma, String titulo) => puestos.add('$idioma $titulo');
    addTearDown(() {
      fijarIdiomaParaPruebas(Idioma.es);
      escribirEnLaPagina = antes;
    });
    for (final Idioma i in <Idioma>[Idioma.es, Idioma.en, Idioma.fr]) {
      fijarIdiomaParaPruebas(i);
    }
    expect(puestos, <String>['es MiSan', 'en MiSan', 'fr MiSan']);
  });

  test('las novedades 0.45.2 son cortas y están traducidas', () {
    Map<String, dynamic> leer(String ruta) => jsonDecode(File(ruta).readAsStringSync()) as Map<String, dynamic>;
    final List<String> lineas = (leer('novedades/0.45.2.json')['arreglado'] as List<dynamic>).cast<String>();
    expect(lineas, isNotEmpty);
    for (final String idioma in <String>['en', 'fr']) {
      final Map<String, dynamic> c = leer('assets/idiomas/$idioma.json');
      for (final String l in lineas) {
        expect(l.length, lessThan(maxLetrasNovedad));
        expect(c[l], isNotEmpty);
        expect((c[l] as String).length, lessThan(maxLetrasNovedad));
      }
    }
  });
}
