import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/bloqueo.dart';
import 'package:misan/sin_terminar.dart';

/// 0.15.2: arreglos de la revisión de la 0.14.0 (entrar y elección).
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

  final String telefonoInicial = estado.telefono;

  tearDown(() {
    estado.registro.reiniciar();
    estado.registro.entrandoA = null;
    estado.registro.pedidoPendiente = null;
    estado.ponerTelefono(telefonoInicial);
    estado.abrirSesion();
    estado.limpiarPedidosPropios();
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

  NavigatorState nav(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first);

  group('1 · el celular no se guarda hasta confirmarlo', () {
    Future<void> cambiarHastaElCodigo(WidgetTester tester, String numero) async {
      await abrir(tester, '/inicio');
      nav(tester).pushNamed('/perfil/celular');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), numero);
      await tester.pump();
      await tester.tap(find.text('Confirmar mi número'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Escribe el código que te llegó al '), findsOneWidget);
    }

    testWidgets('si sale sin el código, queda el número de antes', (WidgetTester tester) async {
      final String antes = estado.telefono;
      await cambiarHastaElCodigo(tester, '8295550177');
      expect(estado.registro.telefonoEnEspera, '+18295550177');
      expect(estado.telefono, antes);
      nav(tester).pop();
      await tester.pumpAndSettle();
      nav(tester).pop();
      await tester.pumpAndSettle();
      expect(estado.registro.telefonoEnEspera, isNull);
      expect(estado.telefono, antes);
      await cerrar(tester);
    });

    testWidgets('con el código correcto, el número nuevo pasa a ser el de la persona',
        (WidgetTester tester) async {
      await cambiarHastaElCodigo(tester, '8295550177');
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      await tester.tap(find.text('Verificar código'));
      await tester.pumpAndSettle();
      expect(estado.telefono, '+18295550177');
      expect(estado.registro.telefonoEnEspera, isNull);
      expect(estado.telefonoEnmascarado, '+1 (829) •••-0177');
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('con un código malo tampoco se guarda', (WidgetTester tester) async {
      final String antes = estado.telefono;
      await cambiarHastaElCodigo(tester, '8495550123');
      await tester.enterText(find.byType(TextField), '000000');
      await tester.pump();
      await tester.tap(find.text('Verificar código'));
      await tester.pump();
      expect(estado.telefono, antes);
      await cerrar(tester);
    });
  });

  group('2 · nada de «código por SMS»', () {
    test('sin intentos, el mensaje depende de cómo se registró', () {
      expect(textoPinIncorrecto(0, via: 'Correo'),
          'Por seguridad, entra con un código que te llega a tu correo.');
      expect(textoPinIncorrecto(0, via: 'Google'), 'Por seguridad, entra otra vez con Google.');
      expect(textoPinIncorrecto(0, via: 'Apple'), 'Por seguridad, entra otra vez con Apple.');
      for (final String v in <String>['Correo', 'Google', 'Apple']) {
        expect(textoPinIncorrecto(0, via: v), isNot(contains('SMS')));
      }
    });

    testWidgets('«¿Olvidaste tu PIN?» con Google pide entrar otra vez con Google y no la cédula',
        (WidgetTester tester) async {
      estado.registro.via = 'Google';
      await abrir(tester, '/bloqueo');
      await tester.tap(find.text('¿Olvidaste tu PIN?'));
      await tester.pumpAndSettle();
      expect(find.text('Aquí se abre la ventana de Google para elegir tu cuenta.'), findsOneWidget);
      expect(find.textContaining('cédula'), findsNothing);
      await tester.tap(find.text('Seguir como Yokasta Rodríguez'));
      await tester.pumpAndSettle();
      expect(find.text('Crea tu PIN de 6 dígitos'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el celular ya no ofrece SMS', (WidgetTester tester) async {
      await abrir(tester, '/registro/telefono');
      expect(find.text('SMS'), findsNothing);
      expect(find.textContaining('Confirmarlo por'), findsNothing);
      await cerrar(tester);
    });

    test('ninguna pantalla de entrar promete un SMS automático', () {
      for (final String f in <String>[
        'lib/pantallas/bloqueo.dart',
        'lib/pantallas/entrar.dart',
        'lib/pantallas/registro.dart',
      ]) {
        final String sinComentarios = File(f)
            .readAsLinesSync()
            .where((String l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        expect(sinComentarios, isNot(contains('SMS')), reason: f);
      }
    });
  });

  group('3 · pasos del registro', () {
    testWidgets('con Google o Apple los pasos van del 1 al 6 sin repetir', (WidgetTester tester) async {
      for (final String via in <String>['Google', 'Apple']) {
        estado.registro.via = via;
        final List<(String, String)> rutas = <(String, String)>[
          ('/registro/telefono', 'Paso 2 de 6'),
          ('/registro/codigo', 'Paso 2 de 6'),
          ('/registro/datos', 'Paso 3 de 6'),
          ('/registro/cuenta', 'Paso 4 de 6'),
          ('/registro/terminos', 'Paso 5 de 6'),
        ];
        for (final (String ruta, String paso) in rutas) {
          await abrir(tester, ruta);
          expect(find.text(paso), findsOneWidget, reason: '$via $ruta');
          await cerrar(tester);
        }
      }
    });
  });

  group('4 · la invitación usa los números de verdad', () {
    String larga(SanNuevo s, int i) => '${fechaCorta(s.fechas[i])} ${s.fechas[i].year}';

    test('lo apartado sale de los pedidos que quien organiza todavía no aceptó', () {
      final Armado a = armadoCooperativa().abrirEleccion(<int>{9}, DateTime(2026, 12, 11));
      final Armado con = a.conPedido(PedidoEleccion('e1', Gente.kelvin, 2, 9));
      final EleccionAbierta sin = EleccionAbierta.deArmado(a)!;
      final EleccionAbierta e = EleccionAbierta.deArmado(con)!;
      expect(sin.apartadosPorPedidos, 0);
      expect(e.apartadosPorPedidos, 2);
      expect(e.apartadosPorPedidos, con.apartadoTotal);
      // Al aceptarlo deja de ser un pedido por aceptar.
      final Armado aceptado = con.aceptarPedido('e1');
      expect(EleccionAbierta.deArmado(aceptado)!.apartadosPorPedidos, 0);
      final int suma = sanAlmacen.eleccion!.porAceptar
          .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);
      expect(sanAlmacen.eleccion!.apartadosPorPedidos, suma);
      expect(suma, greaterThan(0));
    });

    testWidgets('«Quedan N de M» descuenta lo que salió de los pedidos', (WidgetTester tester) async {
      await abrir(tester, '/u/R9T4-ALMC');
      // La cuenta se hace aquí a mano, con los pedidos de la lista, y se compara con lo que se ve.
      final int pedidos = sanAlmacen.eleccion!.porAceptar
          .fold(0, (int a, PedidoEleccion p) => a + p.cantidad);
      expect(pedidos, greaterThan(0));
      final int quedan = sanAlmacen.quedan - pedidos;
      expect(find.text('Quedan ${cantidadSola(quedan, sanAlmacen.escala)} de ${cantidadSola(sanAlmacen.cupo, sanAlmacen.escala)} números'),
          findsOneWidget);
      expect(find.text('Quedan ${cantidadSola(sanAlmacen.quedan, sanAlmacen.escala)} de ${cantidadSola(sanAlmacen.cupo, sanAlmacen.escala)} números'),
          findsNothing);
      await cerrar(tester);
    });

    testWidgets('la elección se cierra sola cuando hoy pasó de la fecha límite',
        (WidgetTester tester) async {
      expect(estado.eleccionCerrada(sanAlmacen.codigo), isFalse);
      await abrir(tester, '/u/R9T4-ALMC');
      expect(find.textContaining('La elección cerró el'), findsNothing);
      await cerrar(tester);
      sinTerminar.pasarDias(9);
      expect(estado.eleccionCerrada(sanAlmacen.codigo), isTrue);
      await abrir(tester, '/u/R9T4-ALMC');
      expect(find.text('La elección cerró el ${fechaCorta(DateTime(2026, 12, 11))}.'),
          findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('un pedido hecho antes de crear la cuenta se envía al terminar el registro',
        (WidgetTester tester) async {
      estado.cerrarSesion();
      await abrir(tester, '/u/R9T4-ALMC');
      expect(estado.pedidoPropio(sanAlmacen.codigo), isNull);
      await tester.tap(find.text('Pedir mi puesto'));
      await tester.pumpAndSettle();
      expect(estado.registro.pedidoPendiente, isNotNull);
      final PedidoPropio hecho = estado.registro.pedidoPendiente!;
      expect(estado.pedidoPropio(sanAlmacen.codigo), isNull);
      estado.terminarRegistro();
      final PedidoPropio? enviado = estado.pedidoPropio(sanAlmacen.codigo);
      expect(enviado, isNotNull);
      expect(enviado!.unidades, hecho.unidades);
      expect(enviado.fecha, hecho.fecha);
      expect(estado.registro.pedidoPendiente, isNull);
      expect(estado.sesion, isTrue);
      await cerrar(tester);
    });

    testWidgets('«Tu fecha salió por sorteo» sale del puesto real, pidiera fecha o no',
        (WidgetTester tester) async {
      final SanNuevo s = sanAlmacen;
      // Pidió la fecha 1 pero quedó por sorteo en otra.
      estado.ponerPedidoPropio(s.codigo,
          PedidoPropio(2, 1, aceptado: true, puesto: const PuestoPropio(4, porSorteo: true)));
      estado.cerrarEleccionPropia(s.codigo);
      await abrir(tester, '/u/R9T4-ALMC');
      expect(find.text('Tu fecha salió por sorteo: ${larga(s, 4)}.'), findsOneWidget);
      await cerrar(tester);
      // No pidió fecha pero quedó en una concreta, sin sorteo.
      estado.ponerPedidoPropio(s.codigo,
          PedidoPropio(2, null, aceptado: true, puesto: const PuestoPropio(2, porSorteo: false)));
      await abrir(tester, '/u/R9T4-ALMC');
      expect(find.textContaining('salió por sorteo'), findsNothing);
      await cerrar(tester);
    });
  });

  group('5 · validaciones que no dependen de assert', () {
    SanNuevo crear(int cuota, {bool medios = true}) => SanNuevo(
          nombre: 'San de prueba',
          cuota: cuota,
          participantes: 10,
          calendario: calendarioDeFrecuencia('mensual'),
          primerPago: DateTime(2027, 1, 12),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          topeNumeros: 10,
          numerosPorFecha: 10,
          medios: medios,
        );

    test('medio número con cuota impar lanza ArgumentError', () {
      expect(() => crear(1001), throwsArgumentError);
      expect(crear(1000).escala, 2);
      expect(crear(1001, medios: false).escala, 1);
    });

    test('un san guardado con cuentas que no valen no se carga y los demás siguen', () {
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
      g.guardar(SinTerminar(
        id: 'nuevo-bueno',
        origen: OrigenSinTerminar.nuevo,
        nombre: 'San bueno',
        tocado: g.hoy,
        sanNuevo: sanNuevoAJson(crear(1000)),
      ));
      final GestorSinTerminar h = GestorSinTerminar()..usarAlmacen(alm);
      expect(h.de('nuevo-malo'), isNull);
      expect(h.de('nuevo-bueno'), isNotNull);
      expect(h.de('nuevo-bueno')!.san, isNotNull);
    });
  });

  group('6 · detalles', () {
    testWidgets('entrar: mientras carga, los botones quedan apagados', (WidgetTester tester) async {
      await abrir(tester, '/entrar/pin');
      for (final String d in '123456'.split('')) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
      Finder boton() => find.widgetWithText(FilledButton, 'Entrar');
      expect(tester.widget<FilledButton>(boton()).onPressed, isNotNull);
      await tester.tap(boton());
      await tester.pump();
      expect(tester.widget<FilledButton>(boton()).onPressed, isNull);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    Future<void> alCodigo(WidgetTester tester) async {
      await abrir(tester, '/registro/codigo');
    }

    testWidgets('reenviar no devuelve los intentos y hay un máximo de 3 reenvíos',
        (WidgetTester tester) async {
      await alCodigo(tester);
      Future<void> malo() async {
        await tester.enterText(find.byType(TextField), '000000');
        await tester.pump();
        await tester.tap(find.text('Verificar código'));
        await tester.pump();
      }

      await malo();
      expect(find.text('Ese código no es correcto. Te quedan 2 intentos.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 46));
      await tester.tap(find.text('Reenviar código'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 9));
      await malo();
      // Siguen los intentos de antes: no volvieron a 3.
      expect(find.text('Ese código no es correcto. Te queda 1 intento.'), findsOneWidget);
      for (int i = 0; i < 2; i++) {
        await tester.pump(const Duration(seconds: 9));
        await tester.pump(const Duration(seconds: 46));
        await tester.tap(find.text('Reenviar código'));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 9));
      await tester.pump(const Duration(seconds: 46));
      expect(find.text('Reenviar código'), findsNothing);
      expect(find.text('Ya pediste tres códigos. Vuelve a intentarlo más tarde.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el código vence a los 10 minutos', (WidgetTester tester) async {
      await alCodigo(tester);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Verificar código')).onPressed,
          isNotNull);
      await tester.pump(const Duration(minutes: 10, seconds: 1));
      expect(find.text('Ese código venció. Pide otro.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Verificar código')).onPressed,
          isNull);
      // Pedir otro lo vuelve a habilitar.
      await tester.tap(find.text('Reenviar código'));
      await tester.pump();
      expect(find.text('Ese código venció. Pide otro.'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('donde dice que manda algo lleva la nota de demostración',
        (WidgetTester tester) async {
      await abrir(tester, '/registro/correo');
      expect(find.textContaining('Demostración: '), findsOneWidget);
      await cerrar(tester);
      await abrir(tester, '/registro/codigo');
      expect(find.textContaining('Demostración: '), findsOneWidget);
      await cerrar(tester);
    });
  });
}
