import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/real/caja_negra.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.8: la caja negra (reabrir donde estaba tras un reinicio de la página), el aviso y «Nuevo san».
void main() {
  final DateTime base = DateTime(2030, 3, 1, 10);

  /// Una caja con reloj propio sobre un almacén en memoria.
  ({CajaNegra caja, AlmacenEnMemoria almacen, void Function(Duration) pasa}) nueva({String version = '0.22.8+90'}) {
    final AlmacenEnMemoria a = AlmacenEnMemoria();
    DateTime t = base;
    final CajaNegra c = CajaNegra(almacen: a, ahora: () => t, version: version, navegador: () => 'Safari de prueba');
    return (caja: c, almacen: a, pasa: (Duration d) => t = t.add(d));
  }

  void apuntar(AlmacenEnMemoria a, {String ruta = '/pagos', Duration hace = Duration.zero, bool oculto = false, String version = '0.22.8+90'}) {
    a.guardar(
      CajaNegra.clave,
      jsonEncode(<String, Object?>{
        'ruta': ruta,
        'hora': base.subtract(hace).millisecondsSinceEpoch,
        'version': version,
        'oculto': oculto,
      }),
    );
  }

  group('leerArranque', () {
    test('sin caja: ninguno', () {
      final c = nueva();
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
    });

    test('latido de hace 30 s con la pestaña a la vista: de golpe, con su ruta', () {
      final c = nueva();
      apuntar(c.almacen, ruta: '/san/abc', hace: const Duration(seconds: 30));
      final Arranque a = c.caja.leerArranque();
      expect(a.tipo, TipoArranque.deGolpe);
      expect(a.ruta, '/san/abc');
      expect(a.segundos, 30);
    });

    test('latido de hace 91 s con la pestaña a la vista: ninguno', () {
      final c = nueva();
      apuntar(c.almacen, hace: const Duration(seconds: 91));
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
    });

    test('oculta hace 10 minutos: al volver; hace 31 minutos: ninguno', () {
      final c = nueva();
      apuntar(c.almacen, ruta: '/perfil', hace: const Duration(minutes: 10), oculto: true);
      final Arranque a = c.caja.leerArranque();
      expect(a.tipo, TipoArranque.alVolver);
      expect(a.ruta, '/perfil');
      apuntar(c.almacen, hace: const Duration(minutes: 31), oculto: true);
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
    });

    test('de otra versión: ninguno', () {
      final c = nueva();
      apuntar(c.almacen, hace: const Duration(seconds: 10), version: '0.22.7+89');
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
    });

    test('JSON roto o sin campos: ninguno', () {
      final c = nueva();
      c.almacen.guardar(CajaNegra.clave, '{esto no es json');
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
      c.almacen.guardar(CajaNegra.clave, '[1,2]');
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
      c.almacen.guardar(CajaNegra.clave, jsonEncode(<String, Object?>{'ruta': '/pagos'}));
      expect(c.caja.leerArranque().tipo, TipoArranque.ninguno);
    });

    test('un almacén que lanza: ninguno y sin romper', () {
      final CajaNegra c = CajaNegra(almacen: _AlmacenQueFalla(), ahora: () => base, version: '0.22.8+90');
      expect(c.leerArranque().tipo, TipoArranque.ninguno);
      c.rutaCambio('/pagos');
      c.latir();
      c.ocultar();
      c.mostrar();
    });

    test('el error de JavaScript de los 2 minutos antes del latido entra al arranque y se borra', () {
      final c = nueva();
      apuntar(c.almacen, hace: const Duration(seconds: 20));
      c.almacen.guardar(
        CajaNegra.claveErrorJs,
        jsonEncode(<String, Object?>{
          'msg': 'RangeError: Invalid array length',
          'hora': base.subtract(const Duration(seconds: 60)).millisecondsSinceEpoch,
        }),
      );
      final Arranque a = c.caja.leerArranque();
      expect(a.errorJs, 'RangeError: Invalid array length');
      expect(c.almacen.leer(CajaNegra.claveErrorJs), '');
    });

    test('un error de JavaScript más viejo de 2 minutos antes del latido no entra', () {
      final c = nueva();
      apuntar(c.almacen, hace: const Duration(seconds: 20));
      c.almacen.guardar(
        CajaNegra.claveErrorJs,
        jsonEncode(<String, Object?>{
          'msg': 'viejo',
          'hora': base.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch,
        }),
      );
      expect(c.caja.leerArranque().errorJs, isNull);
    });
  });

  group('latido', () {
    test('a los 20 s la hora cambia y al ocultar queda oculto', () {
      final c = nueva();
      c.caja.rutaCambio('/pagos');
      final Map<String, Object?> a = jsonDecode(c.almacen.leer(CajaNegra.clave)!) as Map<String, Object?>;
      expect(a['ruta'], '/pagos');
      expect(a['oculto'], false);
      expect(a['version'], '0.22.8+90');
      c.pasa(CajaNegra.entreLatidos);
      c.caja.latir();
      final Map<String, Object?> b = jsonDecode(c.almacen.leer(CajaNegra.clave)!) as Map<String, Object?>;
      expect((b['hora']! as int) - (a['hora']! as int), 20000);
      c.caja.ocultar();
      final Map<String, Object?> o = jsonDecode(c.almacen.leer(CajaNegra.clave)!) as Map<String, Object?>;
      expect(o['oculto'], true);
      // Oculta no late; al volver a verse queda a la vista.
      c.pasa(CajaNegra.entreLatidos);
      c.caja.latir();
      expect((jsonDecode(c.almacen.leer(CajaNegra.clave)!) as Map<String, Object?>)['oculto'], true);
      c.caja.mostrar();
      expect((jsonDecode(c.almacen.leer(CajaNegra.clave)!) as Map<String, Object?>)['oculto'], false);
    });
  });

  group('qué se reabre', () {
    const Arranque golpe = Arranque.deGolpe('/san/abc', segundos: 12);

    test('/san/abc se reabre con Inicio debajo', () {
      final Reapertura? r = planearReapertura(golpe, haySesion: true);
      expect(r, isNotNull);
      expect(r!.rutas, <String>['/inicio', '/san/abc']);
      expect(r.mismaPantalla, isTrue);
    });

    test('una ruta fuera de la lista va a su ruta cercana', () {
      expect(planearReapertura(const Arranque.deGolpe('/armar'), haySesion: true)!.destino, '/sanes');
      expect(planearReapertura(const Arranque.deGolpe('/cuadre'), haySesion: true)!.destino, '/sanes');
      expect(planearReapertura(const Arranque.deGolpe('/pagar'), haySesion: true)!.destino, '/pagos');
      expect(planearReapertura(const Arranque.deGolpe('/perfil/celular'), haySesion: true)!.destino, '/perfil');
      final Reapertura r = planearReapertura(const Arranque.deGolpe('/armar'), haySesion: true)!;
      expect(r.mismaPantalla, isFalse);
    });

    test('con el enlace de invitación en la dirección, gana la invitación', () {
      expect(planearReapertura(golpe, haySesion: true, enlace: '/u/COD'), isNull);
    });

    test('sin sesión no se reabre nada', () {
      expect(planearReapertura(golpe, haySesion: false), isNull);
    });

    test('sin caja o con una pantalla que no se reconoce no se reabre nada', () {
      expect(planearReapertura(const Arranque.ninguno(), haySesion: true), isNull);
      expect(planearReapertura(const Arranque.deGolpe('/entrar/correo'), haySesion: true), isNull);
    });

    test('nombres de pantalla en español, nunca la ruta', () {
      expect(nombreDePantalla('/nuevo'), 'Nuevo san');
      expect(nombreDePantalla('/pagos'), 'Pagos');
      expect(nombreDePantalla('/entrar/correo'), isNull);
    });
  });

  group('con la app', () {
    Future<void> abrir(WidgetTester tester, Arranque a, {String? ruta}) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MisanApp(rutaInicial: ruta, arranque: a));
      await tester.pumpAndSettle();
    }

    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
    }

    int veces(ServidorFalso f, String funcion) =>
        f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

    ServidorFalso preparar() {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      prepararReal(f);
      avisoDeCierre.limpiar();
      cajaNegra.almacen = AlmacenEnMemoria();
      addTearDown(() {
        avisoDeCierre.limpiar();
        cajaNegra.almacen = const AlmacenNulo();
      });
      return f;
    }

    testWidgets('de golpe en /san/s-1: se reabre con Inicio debajo y avisa con el texto exacto', (tester) async {
      preparar();
      await abrir(tester, const Arranque.deGolpe('/san/s-1', segundos: 40));
      expect(rutaVisible.value, '/san/s-1');
      expect(find.text('MiSan se cerró de golpe'), findsOneWidget);
      expect(find.text('Te devolvimos a donde estabas: el san San de ejemplo.'), findsOneWidget);
      expect(find.text('¿Quieres reportarlo para que lo revisemos?'), findsOneWidget);
      expect(find.text('Reportar'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      expect(nav.canPop(), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      expect(rutaVisible.value, '/inicio');
      await cerrar(tester);
    });

    testWidgets('de golpe en una pantalla que no se puede reabrir: dice dónde estaba y que no se pudo', (tester) async {
      preparar();
      await abrir(tester, const Arranque.deGolpe('/armar', segundos: 5));
      expect(rutaVisible.value, '/sanes');
      expect(find.text('Estabas en: Armar el san. No pudimos devolverte ahí.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«No» cierra el aviso, no vuelve y no manda nada', (tester) async {
      final ServidorFalso f = preparar();
      await abrir(tester, const Arranque.deGolpe('/pagos'));
      await tester.tap(find.text('No'));
      await tester.pumpAndSettle();
      expect(find.text('MiSan se cerró de golpe'), findsNothing);
      avisoDeCierre.mostrar(planearReapertura(const Arranque.deGolpe('/pagos'), haySesion: true)!);
      await tester.pumpAndSettle();
      expect(find.text('MiSan se cerró de golpe'), findsNothing);
      expect(veces(f, 'reportar_problema'), 0);
      await cerrar(tester);
    });

    testWidgets('«Reportar» manda origen error y un detalle sin nombres ni teléfonos', (tester) async {
      final ServidorFalso f = preparar();
      await abrir(tester, const Arranque.deGolpe('/pagos', segundos: 42, errorJs: 'TypeError: x is undefined'));
      await tester.tap(find.text('Reportar'));
      await tester.pumpAndSettle();
      expect(find.text('Gracias. Ya lo recibimos.'), findsOneWidget);
      expect(veces(f, 'reportar_problema'), 1);
      final Map<String, Object?> d =
          f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'reportar_problema').$2;
      expect(d['p_origen'], 'error');
      expect(d['p_pantalla'], '/pagos');
      final String detalle = '${d['p_detalle']}';
      expect(detalle, contains('reinicio de golpe'));
      expect(detalle, contains('ruta: /pagos'));
      expect(detalle, contains('segundos desde el último latido: 42'));
      expect(detalle, contains('TypeError: x is undefined'));
      expect(detalle, isNot(contains('Ana')));
      expect(detalle, isNot(contains('Pérez')));
      expect(detalle, isNot(contains('ana@ejemplo.com')));
      expect(detalle, isNot(contains('809')));
      await cerrar(tester);
    });

    testWidgets('«Reportar» con el servidor rechazando no muestra error', (tester) async {
      final ServidorFalso f = preparar();
      await abrir(tester, const Arranque.deGolpe('/pagos'));
      f.fallarCon(ErrorDeServidor('Llegaste al tope de reportes de hoy (5).'));
      await tester.tap(find.text('Reportar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tope'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('al volver se reabre en silencio, sin aviso', (tester) async {
      preparar();
      await abrir(tester, const Arranque.alVolver('/perfil'));
      expect(rutaVisible.value, '/perfil');
      expect(find.text('MiSan se cerró de golpe'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('con el enlace de invitación en la dirección no se reabre lo de la caja', (tester) async {
      preparar();
      await abrir(tester, const Arranque.deGolpe('/pagos'), ruta: '/u/ABCDEFGH');
      expect(rutaVisible.value, '/u/ABCDEFGH');
      expect(find.text('MiSan se cerró de golpe'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('sin sesión no se reabre nada ni se avisa', (tester) async {
      final ServidorFalso f = ServidorFalso();
      prepararReal(f);
      avisoDeCierre.limpiar();
      addTearDown(avisoDeCierre.limpiar);
      await abrir(tester, const Arranque.deGolpe('/pagos'));
      expect(rutaVisible.value, '/entrar');
      expect(find.text('MiSan se cerró de golpe'), findsNothing);
      await cerrar(tester);
    });
  });

  group('«Nuevo san»', () {
    Future<void> abrir(WidgetTester tester, Arranque a) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MisanApp(arranque: a));
      await tester.pumpAndSettle();
    }

    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
    }

    testWidgets('lo escrito queda en el navegador y, tras el reinicio, se recupera con el aviso del borrador', (tester) async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      avisoDeCierre.limpiar();
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      cajaNegra.almacen = alm;
      addTearDown(() {
        avisoDeCierre.limpiar();
        cajaNegra.almacen = const AlmacenNulo();
      });
      await abrir(tester, const Arranque.alVolver('/nuevo'));
      expect(rutaVisible.value, '/nuevo');
      await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'Robots del barrio');
      await tester.pumpAndSettle();
      final String guardado = alm.leer(claveBorradorNuevo)!;
      expect(jsonDecode(guardado), containsPair('nombre', 'Robots del barrio'));
      await cerrar(tester);
      // Se cierra la pantalla a propósito: lo guardado se borra.
      expect(alm.leer(claveBorradorNuevo), '');

      // La página se reinició de golpe con lo escrito en el navegador.
      alm.guardar(claveBorradorNuevo, guardado);
      avisoDeCierre.limpiar();
      await abrir(tester, const Arranque.deGolpe('/nuevo', segundos: 8));
      expect(find.text('Lo que llevabas del san quedó guardado y lo abrimos para que sigas.'), findsOneWidget);
      expect(find.text('Robots del barrio'), findsOneWidget);
      await cerrar(tester);
    });
  });
}

class _AlmacenQueFalla implements AlmacenLocal {
  @override
  String? leer(String clave) => throw StateError('sin almacén');

  @override
  void guardar(String clave, String valor) => throw StateError('sin almacén');
}
