import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/real/caja_negra.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.10: la caja negra. Al recargar la página (en iPhone, al volver de otra app) se reabre en silencio
/// la pantalla donde estaba la persona, con Inicio debajo.
void main() {
  const String version = '0.22.10+92';
  final DateTime base = DateTime(2030, 3, 1, 10);

  /// Una caja con reloj propio sobre un almacén en memoria.
  ({CajaNegra caja, AlmacenEnMemoria almacen, void Function(Duration) pasa}) nueva() {
    final AlmacenEnMemoria a = AlmacenEnMemoria();
    DateTime t = base;
    final CajaNegra c = CajaNegra(almacen: a, ahora: () => t, version: version);
    return (caja: c, almacen: a, pasa: (Duration d) => t = t.add(d));
  }

  void apuntar(AlmacenEnMemoria a,
      {String ruta = '/pagos', Duration hace = Duration.zero, bool oculto = false, String v = version}) {
    a.guardar(
      CajaNegra.clave,
      jsonEncode(<String, Object?>{
        'ruta': ruta,
        'hora': base.subtract(hace).millisecondsSinceEpoch,
        'version': v,
        'oculto': oculto,
      }),
    );
  }

  group('leerArranque', () {
    test('sin caja: ninguno', () {
      expect(nueva().caja.leerArranque().tipo, TipoArranque.ninguno);
    });

    test('latido de hace 30 s con la pestaña a la vista: de golpe, con su ruta', () {
      final c = nueva();
      apuntar(c.almacen, ruta: '/san/abc', hace: const Duration(seconds: 30));
      final Arranque a = c.caja.leerArranque();
      expect(a.tipo, TipoArranque.deGolpe);
      expect(a.ruta, '/san/abc');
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
      apuntar(c.almacen, hace: const Duration(seconds: 10), v: '0.22.9+91');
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
      final CajaNegra c = CajaNegra(almacen: _AlmacenQueFalla(), ahora: () => base, version: version);
      expect(c.leerArranque().tipo, TipoArranque.ninguno);
      c.rutaCambio('/pagos');
      c.latir();
      c.ocultar();
      c.mostrar();
    });
  });

  group('latido', () {
    test('a los 20 s la hora cambia y al ocultar queda oculto', () {
      final c = nueva();
      c.caja.rutaCambio('/pagos');
      Map<String, Object?> leer() => jsonDecode(c.almacen.leer(CajaNegra.clave)!) as Map<String, Object?>;
      final Map<String, Object?> a = leer();
      expect(a['ruta'], '/pagos');
      expect(a['oculto'], false);
      expect(a['version'], version);
      c.pasa(CajaNegra.entreLatidos);
      c.caja.latir();
      expect((leer()['hora']! as int) - (a['hora']! as int), 20000);
      c.caja.ocultar();
      expect(leer()['oculto'], true);
      // Oculta no late; al volver a verse queda a la vista.
      c.pasa(CajaNegra.entreLatidos);
      c.caja.latir();
      expect(leer()['oculto'], true);
      c.caja.mostrar();
      expect(leer()['oculto'], false);
    });
  });

  group('qué se reabre', () {
    const Arranque golpe = Arranque.deGolpe('/san/abc');

    test('/san/abc se reabre con Inicio debajo', () {
      final Reapertura? r = planearReapertura(golpe, haySesion: true);
      expect(r!.rutas, <String>['/inicio', '/san/abc']);
    });

    test('de golpe y al volver se tratan igual', () {
      expect(planearReapertura(const Arranque.alVolver('/pagos'), haySesion: true)!.rutas, <String>['/inicio', '/pagos']);
      expect(planearReapertura(const Arranque.deGolpe('/pagos'), haySesion: true)!.rutas, <String>['/inicio', '/pagos']);
    });

    test('una ruta fuera de la lista va a su ruta cercana', () {
      expect(planearReapertura(const Arranque.deGolpe('/armar'), haySesion: true)!.destino, '/sanes');
      expect(planearReapertura(const Arranque.deGolpe('/nuevo'), haySesion: true)!.destino, '/nuevo');
      expect(planearReapertura(const Arranque.deGolpe('/pagar'), haySesion: true)!.destino, '/pagos');
      expect(planearReapertura(const Arranque.deGolpe('/perfil/celular'), haySesion: true)!.destino, '/perfil');
    });

    test('con un enlace en la dirección (invitación), gana el enlace', () {
      expect(planearReapertura(golpe, haySesion: true, enlace: '/u/COD'), isNull);
    });

    test('sin sesión no se reabre nada', () {
      expect(planearReapertura(golpe, haySesion: false), isNull);
    });

    test('sin caja o con una pantalla que no se reconoce no se reabre nada', () {
      expect(planearReapertura(const Arranque.ninguno(), haySesion: true), isNull);
      expect(planearReapertura(const Arranque.deGolpe('/entrar/correo'), haySesion: true), isNull);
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

    void preparar() {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      prepararReal(f);
    }

    testWidgets('de golpe en /san/s-1: se reabre con Inicio debajo, sin aviso', (tester) async {
      preparar();
      await abrir(tester, const Arranque.deGolpe('/san/s-1'));
      expect(rutaVisible.value, '/san/s-1');
      expect(find.textContaining('cerró de golpe'), findsNothing);
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      expect(nav.canPop(), isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      expect(rutaVisible.value, '/inicio');
      await cerrar(tester);
    });

    testWidgets('al volver en /perfil: se reabre Perfil', (tester) async {
      preparar();
      await abrir(tester, const Arranque.alVolver('/perfil'));
      expect(rutaVisible.value, '/perfil');
      await cerrar(tester);
    });

    testWidgets('en una pantalla que pide un objeto (/armar) se reabre su ruta cercana, Mis sanes', (tester) async {
      preparar();
      await abrir(tester, const Arranque.deGolpe('/armar'));
      expect(rutaVisible.value, '/sanes');
      await cerrar(tester);
    });

    testWidgets('con el enlace de invitación en la dirección no se reabre lo de la caja', (tester) async {
      preparar();
      await abrir(tester, const Arranque.deGolpe('/pagos'), ruta: '/u/ABCDEFGH');
      expect(rutaVisible.value, '/u/ABCDEFGH');
      await cerrar(tester);
    });

    testWidgets('sin sesión no se reabre nada', (tester) async {
      prepararReal(ServidorFalso());
      await abrir(tester, const Arranque.deGolpe('/pagos'));
      expect(rutaVisible.value, '/entrar');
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
