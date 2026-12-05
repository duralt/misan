import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/sin_terminar.dart';
import 'package:misan/widgets/registro.dart';

/// 0.15.4: pendientes de la 0.15.2 (pasos de «entrar», nombres de «apartados» y el aviso de un
/// san sin terminar que no se pudo abrir). Lo de los roles está en roles_test.dart.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Future<void> cargar(String familia, List<String> archivos) async {
      final FontLoader l = FontLoader(familia);
      for (final String a in archivos) {
        l.addFont(Future<ByteData>.value(
            ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
      }
      await l.load();
    }

    await cargar('IBMPlexSans', <String>[
      'IBMPlexSans-Regular.ttf',
      'IBMPlexSans-Medium.ttf',
      'IBMPlexSans-SemiBold.ttf',
      'IBMPlexSans-Bold.ttf',
    ]);
    await cargar('Fraunces', <String>['Fraunces-Medium.ttf', 'Fraunces-SemiBold.ttf']);
  });

  tearDown(() {
    estado.registro.reiniciar();
    sinTerminar.usarAlmacen(AlmacenEnMemoria());
  });

  void pantalla(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
    pantalla(tester);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  group('«Paso N de M» sale de la lista de pasos del registro', () {
    testWidgets('entrar: la entrada y el PIN usan los números de esa lista',
        (WidgetTester tester) async {
      for (final String via in <String>['Correo', 'Google']) {
        estado.registro.via = via;
        final DatosRegistro r = estado.registro;
        await abrir(tester, '/entrar');
        PasoRegistro p = tester.widget<PasoRegistro>(find.byType(PasoRegistro));
        expect(p.paso, r.numeroDe(PasoDeRegistro.entrada), reason: via);
        expect(p.total, r.totalPasos, reason: via);
        await cerrar(tester);

        await abrir(tester, '/entrar/pin');
        p = tester.widget<PasoRegistro>(find.byType(PasoRegistro));
        expect(p.paso, r.numeroDe(PasoDeRegistro.pin), reason: via);
        expect(p.total, r.totalPasos, reason: via);
        await cerrar(tester);

        await abrir(tester, '/entrar/pin-nuevo');
        p = tester.widget<PasoRegistro>(find.byType(PasoRegistro));
        expect(p.paso, r.numeroDe(PasoDeRegistro.pin), reason: via);
        expect(p.total, r.totalPasos, reason: via);
        await cerrar(tester);
      }
      // El camino de correo tiene un paso más que el de Google.
      estado.registro.via = 'Correo';
      final int conCorreo = estado.registro.totalPasos;
      estado.registro.via = 'Google';
      expect(estado.registro.totalPasos, conCorreo - 1);
    });

    testWidgets('registro por correo: el texto «Paso N de M» cambia con el camino',
        (WidgetTester tester) async {
      estado.registro.via = 'Correo';
      await abrir(tester, '/registro/correo');
      expect(find.text('Paso ${estado.registro.numeroDe(PasoDeRegistro.correo)} de ${estado.registro.totalPasos}'),
          findsOneWidget);
      expect(find.text('Paso 2 de 7'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('los dos «apartados»', () {
    test('los pedidos por aceptar y los números apartados a una persona son cosas distintas', () {
      final EleccionAbierta e = sanAlmacen.eleccion!;
      final int pedidos = e.porAceptar.fold(0, (int a, PedidoEleccion p) => a + p.cantidad);
      expect(e.apartadosPorPedidos, pedidos);
      expect(pedidos, greaterThan(0));
      // Lo que quien organiza le apartó a una persona es otro dato, del san (SanNuevo.apartados).
      expect(sanAlmacen.apartados, isA<int>());
    });

    testWidgets('la invitación pinta «Quedan …» con los pedidos y no con lo apartado a la persona',
        (WidgetTester tester) async {
      await abrir(tester, '/u/R9T4-ALMC');
      final int pedidos = sanAlmacen.eleccion!.porAceptar
          .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);
      final int esc = sanAlmacen.escala;
      expect(
          find.text(
              'Quedan ${cantidadSola(sanAlmacen.quedan - pedidos, esc)} de ${cantidadSola(sanAlmacen.cupo, esc)} números'),
          findsOneWidget);
      await cerrar(tester);
    });
  });

  group('un san sin terminar que no se puede abrir', () {
    SanNuevo crear(int cuota) => SanNuevo(
          nombre: 'San de prueba',
          cuota: cuota,
          participantes: 10,
          calendario: calendarioDeFrecuencia('mensual'),
          primerPago: DateTime(2027, 1, 12),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          topeNumeros: 10,
          numerosPorFecha: 10,
          medios: true,
        );

    AlmacenEnMemoria conUnoRoto() {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(alm);
      final Map<String, Object?> roto = sanNuevoAJson(crear(1000));
      roto['cuota'] = 1001;
      g.guardar(SinTerminar(
        id: 'nuevo-malo',
        origen: OrigenSinTerminar.nuevo,
        nombre: 'San roto',
        tocado: g.hoy,
        sanNuevo: roto,
      ));
      return alm;
    }

    test('se avisa una sola vez y el aviso no vuelve a salir al abrir otra vez', () {
      final AlmacenEnMemoria alm = conUnoRoto();
      final GestorSinTerminar h = GestorSinTerminar()..usarAlmacen(alm);
      expect(h.de('nuevo-malo'), isNull);
      expect(h.tomarAvisoDeDescarte(),
          'No pudimos abrir tu san sin terminar. Tendrás que empezarlo de nuevo.');
      expect(h.tomarAvisoDeDescarte(), isNull);
      final GestorSinTerminar otra = GestorSinTerminar()..usarAlmacen(alm);
      expect(otra.tomarAvisoDeDescarte(), isNull);
    });

    test('con todo el guardado dañado también se avisa', () {
      final AlmacenEnMemoria alm = AlmacenEnMemoria()..guardar(claveSinTerminar, '{no es json');
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(alm);
      expect(g.tomarAvisoDeDescarte(), textoSinTerminarDescartado);
    });

    test('sin nada que descartar no se dice nada', () {
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(AlmacenEnMemoria());
      expect(g.tomarAvisoDeDescarte(), isNull);
    });

    testWidgets('al abrir la app sale el aviso, una vez', (WidgetTester tester) async {
      sinTerminar.usarAlmacen(conUnoRoto());
      await abrir(tester, '/inicio');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(textoSinTerminarDescartado), findsOneWidget);
      await cerrar(tester);
      await abrir(tester, '/inicio');
      expect(find.text(textoSinTerminarDescartado), findsNothing);
      await cerrar(tester);
    });
  });
}
