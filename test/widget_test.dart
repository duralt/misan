import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show miembroImportado;
import 'package:misan/main.dart';
import 'package:misan/navegador/fondo.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/pantallas/numeros.dart';
import 'package:misan/sin_terminar.dart';
import 'package:misan/pantallas/pagar.dart';
import 'package:misan/widgets/grupo.dart';
import 'package:misan/widgets/monto.dart';
import 'package:misan/widgets/selector_secciones.dart';
import 'package:misan/pantallas/validar.dart';
import 'package:misan/tema.dart';
import 'package:misan/widgets/avatar.dart';
import 'package:misan/widgets/banda.dart';
import 'package:misan/widgets/boton_demo.dart';
import 'package:misan/widgets/teclado.dart';
import 'package:misan/widgets/marca.dart';
import 'package:misan/version/version.dart';

void main() {
  // Lo que se asigna, las plantillas, las respuestas y Plus viven en el estado compartido:
  // cada prueba empieza limpia.
  tearDown(() {
    estado.limpiarArmados();
    estado.limpiarPedidosPropios();
    estado.limpiarRevisiones();
    estado.registro.reiniciar();
    estado.registro.entrandoA = null;
    estado.limpiarRenovacion();
    estado.borrarPlantillas();
    estado.desactivarPlus();
    estado.reiniciarCanalesRecordatorio();
    sinTerminar.usarAlmacen(const AlmacenNulo());
  });

  // La fuente de pruebas (Ahem) falsea los desbordes: se cargan las reales.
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

  void pantalla(WidgetTester tester, Size tam) {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  void telefono(WidgetTester tester) => pantalla(tester, const Size(390, 844));

  Future<void> abrir(WidgetTester tester, String ruta) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Desmonta la app para que se cancelen los relojes de las pantallas.
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// Las acciones de demostración ya no están en las pantallas: se abren desde Perfil › Demostración.
  /// Abre esa pantalla encima de la que haya, toca [titulo] y vuelve.
  Future<void> demo(WidgetTester tester, String titulo, {bool volver = true}) async {
    final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
    // Sin «pumpAndSettle»: los avisos de la pantalla de abajo no deben vencer mientras se pasa.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.scrollUntilVisible(find.text(titulo), 80,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(titulo));
    await tester.pump();
    // Un aviso sale en la pantalla de arriba: con [volver] en falso se queda ahí para leerlo.
    if (!volver) return;
    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  testWidgets('arranca por el splash y pasa a la bienvenida', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    expect(find.text('Cuentas claras, san tranquilo.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3));
    expect(find.text('Crear mi cuenta'), findsOneWidget);
    expect(find.text('Ya tengo cuenta'), findsOneWidget);
    expect(find.text('Tengo una invitación'), findsOneWidget);
    expect(find.text('Sin contraseñas: entras con Google, Apple o tu correo.'), findsOneWidget);
    expect(find.textContaining('con tu número y un PIN'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/inicio abre las pestañas', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/inicio');
    expect(find.descendant(of: find.byType(BandaPestana), matching: find.text('Inicio')), findsOneWidget);
    await cerrar(tester);
  });

  Future<void> pinYEntrar(WidgetTester tester) async {
    expect(find.text('Escribe tu PIN'), findsWidgets);
    for (final String d in '123456'.split('')) {
      await tester.tap(find.text(d).last);
      await tester.pump();
    }
    await tester.tap(find.text('Entrar'));
    // «Entrando…» dura 0.8 s antes de abrir Inicio.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BandaPestana), matching: find.text('Inicio')), findsOneWidget);
    expect(find.text('Hola de nuevo, Yokasta'), findsOneWidget);
    // El aviso tiene su propio reloj de 3 s: se deja correr antes de cerrar.
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets('entrar con Google: hoja de demostración, PIN e Inicio; nunca pide el celular',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/entrar');
    expect(find.text('Seguir con Google'), findsOneWidget);
    expect(find.text('Seguir con Apple'), findsOneWidget);
    expect(find.text('Seguir con mi correo'), findsOneWidget);
    expect(find.text('Cambié de celular'), findsOneWidget);
    await tester.tap(find.text('Seguir con Google'));
    await tester.pumpAndSettle();
    expect(find.text('Demostración'), findsOneWidget);
    expect(find.text('Aquí se abre la ventana de Google para elegir tu cuenta.'), findsOneWidget);
    await tester.tap(find.text('Seguir como Yokasta Rodríguez'));
    await tester.pumpAndSettle();
    expect(find.text('Tu número de celular'), findsNothing);
    await pinYEntrar(tester);
    await cerrar(tester);
  });

  testWidgets('entrar con Apple: la hoja dice Apple y Cancelar no sigue',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/entrar');
    await tester.tap(find.text('Seguir con Apple'));
    await tester.pumpAndSettle();
    expect(find.text('Aquí se abre la ventana de Apple para elegir tu cuenta.'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe tu PIN'), findsNothing);
    await tester.tap(find.text('Seguir con Apple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir como Yokasta Rodríguez'));
    await tester.pumpAndSettle();
    await pinYEntrar(tester);
    await cerrar(tester);
  });

  testWidgets('entrar con el correo: correo, código y PIN; nunca pide el celular',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/entrar');
    await tester.tap(find.text('Seguir con mi correo'));
    await tester.pumpAndSettle();
    expect(find.text('Tu correo'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'yokasta@gmail.com');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el código que te llegó a y•••@gmail.com'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.text('Verificar código'));
    await tester.pumpAndSettle();
    expect(find.text('Tu número de celular'), findsNothing);
    await pinYEntrar(tester);
    await cerrar(tester);
  });

  testWidgets('«Cambié de celular» explica que se confirma en Perfil', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/entrar');
    await tester.tap(find.text('Cambié de celular'));
    await tester.pumpAndSettle();
    expect(find.text('Entra con Google, Apple o tu correo, y después confirma tu número nuevo en Perfil.'),
        findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.text('Entendido'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('olvidé mi PIN: se crea otro PIN sin pasar por la cédula', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/entrar/pin-nuevo');
    expect(find.text('Crea tu PIN de 6 dígitos'), findsOneWidget);
    expect(find.textContaining('cédula'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/invitar: San del equipo, 2 de 8 y un solo botón primario', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/invitar');
    expect(find.textContaining('San del equipo'), findsWidgets);
    expect(find.text('2 de 8 dentro'), findsOneWidget);
    expect(find.text('No quiso entrar'), findsOneWidget);
    expect(find.text('Le llegó la invitación'), findsOneWidget);
    expect(find.text('Darío S. no tiene MiSan todavía'), findsOneWidget);
    // Bajo el código: «Enviar por WhatsApp» primario y «Más formas de invitar» con borde.
    expect(find.widgetWithText(FilledButton, 'Enviar por WhatsApp'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Más formas de invitar'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Copiar enlace'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Invitar por número'), findsNothing);
    expect(find.text('Elegir de mis contactos'), findsNothing);
    await tester.tap(find.text('Más formas de invitar'));
    await tester.pumpAndSettle();
    expect(find.text('Elegir de mis contactos'), findsOneWidget);
    expect(find.text('Invitar por número'), findsOneWidget);
    expect(find.text('Copiar enlace'), findsOneWidget);
    await tester.tap(find.text('Copiar enlace'));
    await tester.pumpAndSettle();
    expect(find.text('Enlace copiado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('/validar: quien no recibe el turno solo lee', (WidgetTester tester) async {
    telefono(tester);
    // En el San familiar la usuaria no recibe el turno de la quincena.
    expect(estado.puedeConfirmar(familiar), isFalse);
    expect(estado.puedeConfirmar(oficina), isTrue);
    await tester.pumpWidget(MaterialApp(theme: construirTema(paletaMarca, Brightness.light), home: PantallaValidar(san: familiar)));
    await tester.pump();
    expect(find.textContaining('puede confirmar estos pagos'), findsOneWidget);
    expect(find.text('Me llegó'), findsNothing);
    expect(find.text('No me llegó'), findsNothing);
    expect(find.text('Sí me llegó'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/validar: quien recibe ve los botones', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/validar');
    expect(find.text('Revisar uno por uno'), findsOneWidget);
    expect(find.text('Marcar todos como llegados'), findsOneWidget);
    expect(find.textContaining('puede confirmar estos pagos'), findsNothing);
    await cerrar(tester);
  });

  for (final Size tam in const <Size>[Size(390, 844), Size(320, 640)]) {
    testWidgets('/nuevo en modo por números a ${tam.width.toInt()}', (WidgetTester tester) async {
      pantalla(tester, tam);
      await abrir(tester, '/nuevo');
      await tester.scrollUntilVisible(find.text('Por números'), 200, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(find.text('Por números')), alignment: 0.4);
      await tester.pump();
      await tester.tap(find.text('Por números'));
      await tester.pump();
      // La lista es perezosa: se baja hasta cada pieza.
      for (final String texto in <String>[
        'Las cuentas',
        'Cada número paga (por fecha)',
        'En cada fecha se reparten',
        'Fechas de pago',
        'Tope de números por persona',
      ]) {
        await tester.scrollUntilVisible(find.text(texto), 150,
            scrollable: find.byType(Scrollable).first);
        expect(find.text(texto), findsOneWidget);
      }
      expect(find.text('Fechas de cobro'), findsNothing);
      expect(find.text('Números que cobran en cada fecha'), findsNothing);
      await tester.scrollUntilVisible(find.textContaining('Son 100 números'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(
        find.text('Son 100 números. Cada número cobra RD\$10,000. En cada fecha cobran 10 números.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('/san/barrio y la hoja del papelito a ${tam.width.toInt()}',
        (WidgetTester tester) async {
      pantalla(tester, tam);
      await abrir(tester, '/san/barrio');
      expect(find.text('Próxima entrega · sáb 5 dic'), findsOneWidget);
      expect(find.text('8 de 8 confirmados'), findsOneWidget);
      expect(find.text('Lista para rifar'), findsOneWidget);
      expect(find.text('Rifar la entrega del sáb 5 dic'), findsOneWidget);
      expect(find.text('La rifamos con papelito'), findsOneWidget);
      expect(find.text('Faltan por cobrar (5)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('La rifamos con papelito'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quién salió en el papelito?'), findsOneWidget);
      expect(find.text('Esto queda en la libreta y no se puede cambiar.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Anotar')).onPressed,
          isNull);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('/san/barrio: ya cobraron, tachados, a ${tam.width.toInt()}',
        (WidgetTester tester) async {
      pantalla(tester, tam);
      await abrir(tester, '/san/barrio');
      await tester.scrollUntilVisible(find.text('Ya cobraron'), 150,
          scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(find.textContaining('rifa con la app').first, 150,
          scrollable: find.byType(Scrollable).first);
      // La clave larga no rompe la fila: se ve al tocarla.
      expect(find.textContaining('BARRIO-2026-11-28-6'), findsNothing);
      expect(find.textContaining('rifa con papelito, anotada por Yokasta R.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('/nuevo con la opción de rifa a ${tam.width.toInt()}', (WidgetTester tester) async {
      pantalla(tester, tam);
      await abrir(tester, '/nuevo');
      final Finder nombreSan = find.widgetWithText(TextField, 'Nombre del san');
      await tester.scrollUntilVisible(nombreSan, 150, scrollable: find.byType(Scrollable).first);
      await tester.enterText(nombreSan, 'San del barrio');
      await tester.pump();
      final Finder cuotaSan = find.widgetWithText(TextField, 'Cuota en RD\$');
      await tester.scrollUntilVisible(cuotaSan, 150, scrollable: find.byType(Scrollable).first);
      await tester.enterText(cuotaSan, '1000');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Se rifa en cada entrega'), 150,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Se rifa en cada entrega'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('¿Cuándo se rifa?'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Cuando se reúna el dinero'), findsOneWidget);
      await tester.scrollUntilVisible(
          find.text('Con la rifa al reunir el dinero, todos le pagan a quien organiza'), 150,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Unos días antes de cada fecha'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Días antes'), 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Días antes'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('/san/contabilidad: las tres pestañas a ${tam.width.toInt()}',
        (WidgetTester tester) async {
      pantalla(tester, tam);
      await abrir(tester, '/san/contabilidad');
      expect(find.text('Cobrada y confirmada'), findsOneWidget);
      await tester.tap(find.text('Este mes'));
      await tester.pumpAndSettle();
      expect(find.textContaining('transferencias'), findsOneWidget);
      expect(find.text('Ver como si pagaran a quien organiza'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Miembros'));
      await tester.pumpAndSettle();
      expect(find.text('cobra a través de quien organiza'), findsWidgets);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  }

  testWidgets('/u/R9T4ALMC: invitación abierta para elegir, con contador y fechas',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/u/R9T4ALMC');
    expect(find.textContaining('te invitó a formar parte de «San del almacén»'), findsOneWidget);
    expect(find.text('¿Cuántos números quieres?'), findsOneWidget);
    expect(find.text('Pagas RD\$2,000 en cada fecha y cobras RD\$20,000.'), findsOneWidget);
    expect(find.text('¿Cuándo quieres cobrar?'), findsOneWidget);
    expect(find.text('Me da igual: que me lo rifen'), findsOneWidget);
    expect(find.text('Pedir mi puesto'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Sanes: lo pedido sale como «Pendiente de que te acepten»', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    estado.ponerPedidoPropio(sanAlmacen.codigo, const PedidoPropio(4, null));
    await abrir(tester, '/sanes');
    expect(find.text('Pendiente de que te acepten'), findsOneWidget);
    expect(find.text('San del almacén'), findsOneWidget);
    estado.ponerPedidoPropio(sanAlmacen.codigo, const PedidoPropio(4, null, aceptado: true));
    await tester.pump();
    expect(find.text('Pendiente de que te acepten'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/pagar del San de Contabilidad muestra la cuenta y el monto',
      (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(MaterialApp(theme: construirTema(paletaMarca, Brightness.light), home: PantallaPagar(san: contabilidad)));
    await tester.pump();
    expect(find.text('Transfiere RD\$4,000 a Ana Lucía Féliz'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/validar del San de Contabilidad: Yokasta confirma solo lo que le llega',
      (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(MaterialApp(theme: construirTema(paletaMarca, Brightness.light), home: PantallaValidar(san: contabilidad)));
    await tester.pump();
    expect(estado.puedeConfirmar(contabilidad), isTrue);
    expect(find.text('Revisar uno por uno'), findsOneWidget);
    expect(estado.transferenciasQueRecibe(contabilidad).every((Transferencia t) => t.para == Gente.yokasta),
        isTrue);
    await cerrar(tester);
  });

  test('bandeja: cada grupo va de lo más reciente a lo más viejo', () {
    final List<Aviso> b = EstadoApp().bandeja;
    for (int i = 1; i < b.length; i++) {
      if (b[i].grupo == b[i - 1].grupo) {
        expect(b[i - 1].cuando.isBefore(b[i].cuando), isFalse, reason: b[i].id);
      } else {
        expect(b[i].grupo.index, greaterThan(b[i - 1].grupo.index));
      }
    }
    final List<String> semana = <String>[
      for (final Aviso a in b)
        if (a.grupo == GrupoAviso.semana) a.id,
    ];
    expect(semana.indexOf('cambio-turno'), lessThan(semana.indexOf('primas-no-quiso')));
    expect(b.any((Aviso a) => a.id == 'almacen-invitacion'), isTrue);
  });

  test('temporadaNavidad: del 1 de diciembre al 6 de enero', () {
    expect(esTemporadaNavidad(DateTime(2026, 11, 30)), isFalse);
    expect(esTemporadaNavidad(DateTime(2026, 12, 1)), isTrue);
    expect(esTemporadaNavidad(DateTime(2027, 1, 6)), isTrue);
    expect(esTemporadaNavidad(DateTime(2027, 1, 7)), isFalse);
  });

  testWidgets('AvatarPersona con y sin avatar a 320 de ancho', (WidgetTester tester) async {
    pantalla(tester, const Size(320, 640));
    await tester.pumpWidget(MaterialApp(
      theme: construirTema(paletaMarca, Brightness.light),
      home: Scaffold(
        body: Wrap(children: <Widget>[
          AvatarPersona(Gente.ana, tam: 56),
          AvatarPersona(Gente.ramon, tam: 56),
          AvatarPersona(Gente.massiel),
          AvatarPersona(Gente.pedro, tam: 36),
          for (int i = 0; i < 8; i++) AvatarGlifo(i, tam: 52),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.byType(AvatarGlifo), findsNWidgets(11));
  });

  testWidgets('la pestaña Sanes lista el san de la oficina', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Sanes'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('San de la oficina'), findsWidgets);
  });

  testWidgets('la pestaña Perfil muestra la cuenta de cobro', (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Perfil'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta de cobro'), findsOneWidget);
  });

  // Todas las rutas, viejas y nuevas, a 390×844 y a 320×640, sin excepciones ni desbordes.
  const List<String> rutas = <String>[
    '/',
    '/inicio',
    '/entrar',
    '/entrar/codigo',
    '/entrar/pin',
    '/entrar/correo',
    '/entrar/pin-nuevo',
    '/sanes',
    '/pagos',
    '/perfil',
    '/san/oficina',
    '/san/familiar',
    '/cuotas',
    '/cambio',
    '/recordatorios',
    '/recordatorios/oficina',
    '/recordatorios/contabilidad',
    '/recordatorios/barrio',
    '/plus',
    '/validar',
    '/pagar',
    '/cuenta',
    '/nuevo',
    '/como-te-avisamos',
    '/apariencia',
    '/orden',
    '/bienvenida',
    '/registro',
    '/registro/correo',
    '/registro/correo-codigo',
    '/registro/telefono',
    '/registro/codigo',
    '/registro/datos',
    '/registro/cuenta',
    '/registro/terminos',
    '/registro/seguridad',
    '/perfil/celular',
    '/perfil/celular/codigo',
    '/entrar/correo',
    '/bloqueo',
    '/unirme',
    '/miembro',
    '/avisos',
    '/estado',
    '/terminos',
    '/invitar',
    '/invitacion',
    '/u/K7M2QX9P',
    '/san/primas',
    '/san/barrio',
    '/san/contabilidad',
    '/san/contabilidad/mes',
    '/san/contabilidad/miembros',
    '/u/R9T4ALMC',
    '/asignar',
    '/armar',
    '/u/coop',
    '/proximo',
    '/importar',
  ];
  const Map<String, Size> tamanos = <String, Size>{
    '390x844': Size(390, 844),
    '320x640': Size(320, 640),
  };
  for (final MapEntry<String, Size> t in tamanos.entries) {
    for (final String ruta in rutas) {
      testWidgets('abre $ruta a ${t.key}', (WidgetTester tester) async {
        pantalla(tester, t.value);
        await abrir(tester, ruta);
        expect(tester.takeException(), isNull);
        await cerrar(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Las mismas rutas con el tema oscuro de Flamboyán y con «Ámbar de noche».
  const Map<String, (String, ThemeMode)> temas = <String, (String, ThemeMode)>{
    'oscuro': ('flamboyan', ThemeMode.dark),
    'ámbar de noche': ('ambarNoche', ThemeMode.system),
  };
  for (final MapEntry<String, (String, ThemeMode)> tema in temas.entries) {
    for (final MapEntry<String, Size> t in tamanos.entries) {
      for (final String ruta in rutas) {
        testWidgets('abre $ruta en ${tema.key} a ${t.key}', (WidgetTester tester) async {
          addTearDown(() {
            apariencia.elegirPaleta('flamboyan');
            apariencia.elegirModo(ThemeMode.system);
          });
          apariencia.elegirPaleta(tema.value.$1);
          apariencia.elegirModo(tema.value.$2);
          pantalla(tester, t.value);
          await abrir(tester, ruta);
          expect(tester.takeException(), isNull);
          await cerrar(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  // ---------- 0.7.2 ----------

  Finder monto(int valor) =>
      find.byWidgetPredicate((Widget w) => w is MontoRD && w.valor == valor);

  testWidgets('Inicio y Pagos cuentan lo mismo: cada «Pagar…» tiene su fila en Pagos',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/inicio');
    final List<PagoDeYokasta> porPagar = estado
        .pagosDeYokasta()
        .where((PagoDeYokasta p) => p.estado == EstadoPagoYo.porPagar)
        .toList();
    expect(porPagar.length, greaterThanOrEqualTo(1));
    for (final PagoDeYokasta p in porPagar) {
      expect(find.text('Pagar ${rd(p.monto)}'), findsOneWidget);
      expect(find.textContaining('vence ${fechaCorta(p.fecha)}'), findsWidgets);
    }
    await cerrar(tester);
    await abrir(tester, '/pagos');
    for (final PagoDeYokasta p in porPagar) {
      final String cuando =
          p.san.id == 'barrio' ? fechaCorta(p.fecha) : fechaCorta(p.fecha).substring(4);
      expect(find.text('Cuota del $cuando · a ${p.para}'), findsOneWidget);
      expect(monto(p.monto), findsWidgets);
    }
    await cerrar(tester);
  });

  testWidgets('Pagos muestra la cuota de Contabilidad y la del barrio, y «Ya pagaste»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/pagos');
    expect(find.text('Te van a pagar'), findsOneWidget);
    expect(find.text('Tus pagos'), findsOneWidget);
    expect(find.text('Ya pagaste'), findsOneWidget);
    expect(find.textContaining('Cuota del 27 dic · a '), findsOneWidget);
    expect(monto(4000), findsWidgets);
    expect(find.text('San del barrio'), findsWidgets);
    expect(find.text('Tu propia cuota · la recoges tú'), findsOneWidget);
    expect(find.text('Entrega del sáb 5 dic'), findsOneWidget);
    expect(find.textContaining('San del barrio · RD\$'), findsOneWidget);
    expect(find.text('Cobro del dom 27 dic'), findsOneWidget);
    expect(find.textContaining('San de Contabilidad · RD\$'), findsWidgets);
    expect(find.textContaining('Cuota del 30 nov · pagaste el'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('Inicio muestra los 4 sanes en el orden de la pestaña Sanes',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/inicio');
    final List<String> orden = <String>[
      oficina.nombre,
      familiar.nombre,
      contabilidad.nombre,
      barrio.nombre,
    ];
    final List<double> ys = <double>[];
    for (final String n in orden) {
      // «Tus sanes»: la fila del san lleva su nombre como título; en Te toca solo hay subtítulos.
      final Finder f = find.text(n);
      expect(f, findsWidgets, reason: n);
      ys.add(tester.getTopLeft(f.last).dy);
    }
    for (int i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: orden[i]);
    }
    await cerrar(tester);
  });

  testWidgets('«Te toca» solo lleva lo de Yokasta y «Para organizar» muestra 3 como máximo',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/inicio');
    expect(find.text('Te toca'), findsOneWidget);
    expect(find.text('Te llegan RD\$18,000'), findsOneWidget);
    expect(find.text('Rifar la entrega'), findsOneWidget);
    if (estado.cambio == EstadoCambio.pendiente) {
      expect(find.text('Aprobar un cambio de turno'), findsOneWidget);
    }
    // Lo de organizar no está mezclado con «Te toca»: ni confirmar pagos ni cobrar cuotas.
    expect(find.textContaining('Confirmar'), findsNothing);
    final Finder titulo = find.textContaining('Para organizar (');
    expect(titulo, findsOneWidget);
    final int n = int.parse(RegExp(r'\((\d+)\)').firstMatch(
        tester.widget<Text>(titulo).data!)!.group(1)!);
    final int visibles = <String>['Rifar la entrega', 'Cobrar ', 'Aprobar un cambio']
        .where((String t) => find.textContaining(t).evaluate().isNotEmpty)
        .length;
    expect(visibles, lessThanOrEqualTo(3));
    if (n > 3) expect(find.textContaining('Ver '), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el registro cuenta los pasos de la entrada con correo: del 1 al 7 sin repetir',
      (WidgetTester tester) async {
    telefono(tester);
    estado.registro.via = 'Correo';
    final List<(String, String)> pantallas = <(String, String)>[
      ('/registro', 'Paso 1 de 7'),
      ('/registro/correo', 'Paso 2 de 7'),
      ('/registro/correo-codigo', 'Paso 2 de 7'),
      ('/registro/telefono', 'Paso 3 de 7'),
      ('/registro/codigo', 'Paso 3 de 7'),
      ('/registro/datos', 'Paso 4 de 7'),
      ('/registro/cuenta', 'Paso 5 de 7'),
      ('/registro/terminos', 'Paso 6 de 7'),
    ];
    for (final (String ruta, String paso) in pantallas) {
      await abrir(tester, ruta);
      if (ruta == '/registro') estado.registro.via = 'Correo';
      expect(find.text(paso), findsOneWidget, reason: ruta);
      await cerrar(tester);
    }
    await abrir(tester, '/registro/seguridad');
    expect(find.text('Último paso'), findsOneWidget);
    await cerrar(tester);
    estado.registro.reiniciar();
  });

  testWidgets('Pagar: Enviar está apagado sin comprobante y se enciende con él',
      (WidgetTester tester) async {
    telefono(tester);
    await tester.pumpWidget(MaterialApp(
      theme: construirTema(paletaMarca, Brightness.light),
      home: PantallaPagar(san: contabilidad),
    ));
    await tester.pump();
    expect(find.text('Cómo se paga'), findsOneWidget);
    expect(find.text('Transfiere RD\$4,000 desde tu banco a esta cuenta.'), findsOneWidget);
    expect(find.text('Ana Lucía F. confirma que le llegó.'), findsOneWidget);
    FilledButton enviar() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar para que confirmen'));
    expect(enviar().onPressed, isNull);
    expect(find.text('Sube el comprobante para enviar.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Subir comprobante'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Subir comprobante'));
    await tester.pump();
    await tester.tap(find.text('Subir comprobante'));
    await tester.pump();
    expect(enviar().onPressed, isNotNull);
    expect(find.text('Sube el comprobante para enviar.'), findsNothing);
    await tester.scrollUntilVisible(find.byTooltip('Copiar monto'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byTooltip('Copiar monto'));
    await tester.pump();
    await tester.tap(find.byTooltip('Copiar monto'));
    await tester.pump();
    expect(find.text('Monto copiado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('«Recordar a los N» abre la hoja y no envía hasta tocar el botón',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/oficina');
    final int deben = estado.debenOficina;
    await tester.tap(find.text('Recordar a los $deben'));
    await tester.pumpAndSettle();
    expect(find.text('Recordar la cuota del 15 dic'), findsOneWidget);
    expect(find.textContaining('Hola, '), findsOneWidget);
    expect(find.textContaining('Enviamos el recordatorio'), findsNothing);
    final int conWa = estado.cuotasOficina
        .where((CuotaMiembro q) =>
            (q.estado == EstadoCuota.pendiente ||
                q.estado == EstadoCuota.atrasado ||
                q.estado == EstadoCuota.noLlego) &&
            q.miembro.aceptoWhatsApp)
        .length;
    await tester.scrollUntilVisible(find.text('Enviar a $conWa por WhatsApp'), 100,
        scrollable: find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first);
    await tester.tap(find.text('Enviar a $conWa por WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enviamos el recordatorio a'), findsOneWidget);
    expect(find.textContaining('invítalo'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  for (final String ruta in <String>[
    '/san/oficina',
    '/san/familiar',
    '/san/contabilidad',
    '/san/barrio',
  ]) {
    testWidgets('$ruta usa el mismo selector de secciones', (WidgetTester tester) async {
      telefono(tester);
      await abrir(tester, ruta);
      expect(find.byType(SelectorSecciones), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      await cerrar(tester);
    });
  }

  testWidgets('la barra de cuotas dice cuántas están atrasadas', (WidgetTester tester) async {
    telefono(tester);
    final SemanticsHandle h = tester.ensureSemantics();
    await abrir(tester, '/cuotas');
    expect(find.bySemanticsLabel(RegExp(r'\(1 atrasada\)')), findsWidgets);
    expect(find.textContaining('(1 atrasada)'), findsOneWidget);
    h.dispose();
    await cerrar(tester);
  });

  testWidgets('Turnos dice «Al día» y señala a quien está atrasado', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/oficina');
    expect(find.text('Al día'), findsOneWidget);
    expect(find.text('Darío S. está atrasado'), findsOneWidget);
    await tester.tap(find.text('Darío S. está atrasado'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Deben'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Contabilidad › Este mes tiene «Lo tuyo»', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/contabilidad/mes');
    expect(find.text('Lo tuyo'), findsOneWidget);
    expect(find.textContaining('pasan por ti para'), findsOneWidget);
    expect(find.textContaining('Recibes de'), findsOneWidget);
    await cerrar(tester);
  });

  // Antes de entrar siempre se ve la marca, aunque el teléfono esté en modo oscuro.
  const List<String> rutasDeMarca = <String>[
    '/',
    '/bienvenida',
    '/registro',
    '/registro/correo',
    '/registro/correo-codigo',
    '/registro/telefono',
    '/registro/codigo',
    '/registro/datos',
    '/registro/cuenta',
    '/registro/terminos',
    '/registro/seguridad',
    '/entrar/correo',
    '/entrar',
    '/entrar/codigo',
    '/entrar/pin',
    '/entrar/pin-nuevo',
    '/invitacion',
    '/u/K7M2QX9P',
    '/unirme',
  ];
  for (final String ruta in rutasDeMarca) {
    testWidgets('$ruta se ve en Flamboyán claro con el teléfono en oscuro',
        (WidgetTester tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      telefono(tester);
      await abrir(tester, ruta);
      final ColoresMiSan marca = paletaMarca.claro!;
      final Finder cuerpo = find.byType(Scaffold).first;
      final ThemeData t = Theme.of(tester.element(cuerpo));
      expect(t.brightness, Brightness.light);
      expect(t.extension<ColoresMiSan>()!.bandaDe, marca.bandaDe);
      expect(t.extension<ColoresMiSan>()!.primario, marca.primario);
      if (ruta == '/bienvenida') {
        expect(tester.widget<Scaffold>(cuerpo).backgroundColor, marca.bandaDe);
        final FilledButton b = tester.widget<FilledButton>(find.byType(FilledButton).first);
        expect(b.style!.foregroundColor!.resolve(<WidgetState>{}), marca.secundario);
        expect(b.style!.backgroundColor!.resolve(<WidgetState>{}), marca.sobreBanda);
      }
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  }

  testWidgets('del splash a la bienvenida con el teléfono en oscuro sigue la marca',
      (WidgetTester tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    telefono(tester);
    await tester.pumpWidget(const MisanApp());
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3));
    expect(find.text('Crear mi cuenta'), findsOneWidget);
    final FilledButton b = tester.widget<FilledButton>(find.byType(FilledButton).first);
    expect(b.style!.foregroundColor!.resolve(<WidgetState>{}), paletaMarca.claro!.secundario);
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
        paletaMarca.claro!.bandaDe);
    await cerrar(tester);
  });

  testWidgets('/estado: la pantalla sigue el color elegido y solo la hoja es blanca',
      (WidgetTester tester) async {
    addTearDown(() {
      apariencia.elegirPaleta('flamboyan');
      apariencia.elegirModo(ThemeMode.system);
    });
    apariencia.elegirPaleta('cayena');
    apariencia.elegirModo(ThemeMode.dark);
    telefono(tester);
    await abrir(tester, '/estado');
    final ThemeData t = Theme.of(tester.element(find.byType(Scaffold).first));
    expect(t.brightness, Brightness.dark);
    expect(t.extension<ColoresMiSan>()!.primario, paletaPorId('cayena').oscuro.primario);
    expect(find.text('MiSan · Estado de cuenta'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/apariencia: elegir Cayena cambia el botón de la vista previa',
      (WidgetTester tester) async {
    addTearDown(() {
      apariencia.elegirPaleta('flamboyan');
      apariencia.elegirModo(ThemeMode.system);
    });
    telefono(tester);
    await abrir(tester, '/apariencia');
    Color botonPrevia() => Theme.of(tester.element(find.byKey(const Key('vista-previa-boton'))))
        .colorScheme
        .primary;
    final Color antes = botonPrevia();
    expect(antes, paletaPorId('flamboyan').claro!.primario);
    await tester.scrollUntilVisible(find.text('Cayena'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Cayena'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(apariencia.paletaId, 'cayena');
    expect(botonPrevia(), isNot(antes));
    expect(botonPrevia(), paletaPorId('cayena').claro!.primario);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/apariencia: con Ámbar de noche el modo queda apagado y la app oscura',
      (WidgetTester tester) async {
    addTearDown(() {
      apariencia.elegirPaleta('flamboyan');
      apariencia.elegirModo(ThemeMode.system);
    });
    telefono(tester);
    await abrir(tester, '/apariencia');
    await tester.scrollUntilVisible(find.text('Ámbar de noche'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Ámbar de noche'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(apariencia.modo, ThemeMode.dark);
    await tester.scrollUntilVisible(find.text('Este color es solo oscuro'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Este color es solo oscuro'), findsOneWidget);
    expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness, Brightness.dark);
    await cerrar(tester);
  });

  testWidgets('/perfil muestra Apariencia con el resumen', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/perfil');
    await tester.scrollUntilVisible(find.text('Apariencia'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Flamboyán · como el teléfono'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('registro: un teléfono inválido mantiene el botón apagado',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/registro/telefono');
    bool encendido() => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirmar mi número'))
        .onPressed != null;
    expect(encendido(), isFalse);
    await tester.enterText(find.byType(TextField), '1115550123');
    await tester.pump();
    expect(find.text('Ese número no parece de República Dominicana. Revísalo.'), findsOneWidget);
    expect(encendido(), isFalse);
    await tester.enterText(find.byType(TextField), '80955');
    await tester.pump();
    expect(encendido(), isFalse);
    await tester.enterText(find.byType(TextField), '8095550123');
    await tester.pump();
    expect(encendido(), isTrue);
    await cerrar(tester);
  });

  testWidgets('registro: el código 000000 no pasa', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/registro/codigo');
    await tester.enterText(find.byType(TextField), '000000');
    await tester.pump();
    await tester.tap(find.text('Verificar código'));
    await tester.pump();
    expect(find.text('Ese código no es correcto. Te quedan 2 intentos.'), findsOneWidget);
    await cerrar(tester);
  });

  /// De la hoja de demostración al código del celular.
  Future<void> escribirCodigo(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.text('Verificar código'));
    await tester.pumpAndSettle();
  }

  Future<void> celularYCodigo(WidgetTester tester) async {
    expect(find.text('Tu número de celular'), findsOneWidget);
    expect(find.text('Lo confirmamos una sola vez. Así quien organiza un san sabe que eres tú.'),
        findsOneWidget);
    expect(find.text('No te lo volvemos a pedir para entrar.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '8095550142');
    await tester.pump();
    await tester.tap(find.text('Confirmar mi número'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el código que te llegó al +1 (809) •••-0142'), findsOneWidget);
    expect(find.text('Lo mandamos por WhatsApp.'), findsOneWidget);
    await escribirCodigo(tester);
  }

  /// «Tus datos» (con el nombre ya puesto si hace falta), cuenta, términos, PIN y «Tu cuenta está lista».
  Future<void> datosHastaElFinal(WidgetTester tester, {String? nombre, required int total}) async {
    expect(find.text('Tus datos'), findsOneWidget);
    if (nombre != null) {
      expect(find.widgetWithText(TextField, nombre), findsOneWidget);
    } else {
      await tester.enterText(find.widgetWithText(TextField, 'Nombre completo'), 'Yokasta Rodríguez');
    }
    await tester.enterText(find.widgetWithText(TextField, 'Cédula'), '02134000005');
    await tester.pump();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('¿Dónde quieres recibir tu turno?'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Número de cuenta'), '1234567890');
    await tester.pump();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Antes de empezar'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.text('Aceptar y seguir'));
    await tester.pumpAndSettle();
    for (int vez = 0; vez < 2; vez++) {
      for (final String d in '123456'.split('')) {
        await tester.tap(find.text(d).last);
        await tester.pump();
      }
    }
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta está lista'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  }

  testWidgets('crear cuenta con Google: 5 pasos, WhatsApp por defecto y el nombre ya puesto',
      (WidgetTester tester) async {
    final CuentaCobro cuentaAntes = estado.cuenta;
    addTearDown(() => estado.guardarCuenta(cuentaAntes));
    pantalla(tester, const Size(390, 1600));
    await abrir(tester, '/bienvenida');
    await tester.tap(find.text('Crear mi cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo quieres entrar?'), findsOneWidget);
    expect(find.text('Elige una. Con cualquiera entras sin contraseña.'), findsOneWidget);
    expect(find.text('Después confirmamos tu celular, una sola vez.'), findsOneWidget);
    expect(find.text('Paso 1 de 7'), findsOneWidget);
    await tester.tap(find.text('Seguir con Google'));
    await tester.pumpAndSettle();
    expect(find.text('Demostración'), findsOneWidget);
    await tester.tap(find.text('Seguir como Yokasta Rodríguez'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 6'), findsOneWidget);
    // Solo WhatsApp: ya no hay elección de SMS.
    expect(find.byType(SegmentedButton<String>), findsNothing);
    await celularYCodigo(tester);
    expect(find.text('Paso 3 de 6'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Yokasta Rodríguez'), findsOneWidget);
    await datosHastaElFinal(tester, nombre: 'Yokasta Rodríguez', total: 5);
    await cerrar(tester);
  });

  testWidgets('crear cuenta con el correo: 6 pasos, el código del correo y después el del celular',
      (WidgetTester tester) async {
    final CuentaCobro cuentaAntes = estado.cuenta;
    addTearDown(() => estado.guardarCuenta(cuentaAntes));
    pantalla(tester, const Size(390, 1600));
    await abrir(tester, '/registro');
    await tester.tap(find.text('Seguir con mi correo'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 7'), findsOneWidget);
    expect(find.text('Te enviaremos un código de 6 cifras para confirmar que el correo es tuyo.'),
        findsOneWidget);
    await tester.enterText(find.byType(TextField), 'yokasta@gmail.com');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el código que te llegó a y•••@gmail.com'), findsOneWidget);
    await escribirCodigo(tester);
    expect(find.text('Paso 3 de 7'), findsOneWidget);
    await celularYCodigo(tester);
    expect(find.text('Paso 4 de 7'), findsOneWidget);
    await datosHastaElFinal(tester, total: 6);
    await cerrar(tester);
  });

  testWidgets('crear cuenta con Apple: el correo es el de Apple y Cancelar no sigue',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/registro');
    await tester.tap(find.text('Seguir con Apple'));
    await tester.pumpAndSettle();
    expect(find.text('Aquí se abre la ventana de Apple para elegir tu cuenta.'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo quieres entrar?'), findsOneWidget);
    await tester.tap(find.text('Seguir con Apple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir como Yokasta Rodríguez'));
    await tester.pumpAndSettle();
    expect(estado.registro.correoEntrada, 'yokasta@icloud.com');
    expect(find.text('Paso 2 de 6'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Perfil: «Entras con» y «Celular», y «Cambiar» confirma el número nuevo',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/perfil');
    await tester.scrollUntilVisible(find.text('Entras con'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Google · yokasta.rodriguez@gmail.com'), findsOneWidget);
    expect(find.text('+1 (809) •••-0142 · confirmado'), findsOneWidget);
    await tester.ensureVisible(find.text('Cambiar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar'));
    await tester.pumpAndSettle();
    expect(find.text('Tu número de celular'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '8295550177');
    await tester.pump();
    await tester.tap(find.text('Confirmar mi número'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el código que te llegó al +1 (829) •••-0177'), findsOneWidget);
    await escribirCodigo(tester);
    expect(find.text('Tu número nuevo quedó confirmado.'), findsOneWidget);
    expect(find.text('+1 (829) •••-0177 · confirmado'), findsOneWidget);
    estado.ponerTelefono('8095550142');
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('nuevo san: el botón sigue apagado sin nombre ni cuota',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/nuevo');
    bool encendido(String texto) => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, texto))
        .onPressed != null;
    expect(encendido('Seguir'), isFalse);
    final Finder nombre = find.widgetWithText(TextField, 'Nombre del san');
    await tester.scrollUntilVisible(nombre, 150, scrollable: find.byType(Scrollable).first);
    await tester.enterText(nombre, 'San de la cuadra');
    await tester.pump();
    expect(encendido('Seguir'), isFalse);
    final Finder cuota = find.widgetWithText(TextField, 'Cuota en RD\$');
    await tester.scrollUntilVisible(cuota, 150, scrollable: find.byType(Scrollable).first);
    await tester.enterText(cuota, '1500');
    await tester.pump();
    expect(encendido('Seguir'), isTrue);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Crear san'), findsOneWidget);
    expect(encendido('Crear san'), isTrue);
    await cerrar(tester);
  });

  testWidgets('invitación: Sí, entro y No, gracias están en la tarjeta',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/u/K7M2QX9P');
    expect(find.text('Sí, entro'), findsOneWidget);
    expect(find.text('No, gracias'), findsOneWidget);
    expect(find.textContaining('te invitó a formar parte de'), findsOneWidget);
    await cerrar(tester);
  });

  test('estado: pedir otra captura pasa la cuota a pendiente', () {
    final EstadoApp e = EstadoApp();
    e.pedirOtraCaptura(Gente.wanda);
    final CuotaMiembro c =
        e.cuotasOficina.firstWhere((CuotaMiembro q) => q.miembro == Gente.wanda);
    expect(c.estado, EstadoCuota.pendiente);
    expect(c.detalle, 'Le pediste otro comprobante');
    expect(e.debenOficina, 4);
  });

  // Van al final: rifar cambia el estado compartido de la maqueta.
  testWidgets('/san/barrio: la rifa con la app, confirmar los pagos y volver a quedar lista',
      (WidgetTester tester) async {
    telefono(tester);
    estado.generadorDeSufijo = () => 'Q7KM';
    await abrir(tester, '/san/barrio');
    await tester.tap(find.text('Rifar la entrega del sáb 5 dic'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Rifando entre los que faltan por cobrar…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.scrollUntilVisible(find.textContaining('Clave de la rifa'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Salió Ramón Peña'), findsOneWidget);
    expect(find.text('Clave de la rifa: BARRIO-2026-12-05-5-Q7KM · quedaban 5'), findsOneWidget);
    expect(find.text('La rifa no se repite: queda en la libreta.'), findsOneWidget);
    expect(find.text('Le toca RD\$8,000. Les avisamos a todos.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Listo'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Entregar RD\$8,000 a Ramón P.'), findsOneWidget);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('Faltan por cobrar (4)'), findsOneWidget);
    // La propia cuota de quien organiza ya está contada.
    expect(find.text('1 de 8 confirmados · 7 por confirmar'), findsOneWidget);
    expect(find.text('Faltan 7 por confirmar para rifar'), findsOneWidget);
    expect(find.text('Lista para rifar'), findsNothing);
    // Confirmar los pagos: la organizadora recibe y confirma en la pantalla única.
    await tester.tap(find.text('Confirmar pagos'));
    await tester.pumpAndSettle();
    expect(find.text('Te deben llegar RD\$7,000 en 7 pagos.'), findsOneWidget);
    await tester.tap(find.text('Marcar todos como llegados'));
    await tester.pump();
    await tester.tap(find.text('Confirmar (7)'));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar estos pagos?'), findsOneWidget);
    expect(find.text('7 pagos que te llegaron · RD\$7,000'), findsOneWidget);
    await tester.tap(find.text('Sí, confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmaste 7 pagos.'), findsOneWidget);
    expect(find.text('Confirmado'), findsNWidgets(7));
    await tester.tap(find.text('Listo, a rifar'));
    await tester.pumpAndSettle();
    expect(find.text('8 de 8 confirmados'), findsOneWidget);
    expect(find.text('Lista para rifar'), findsOneWidget);
    expect(find.text('Rifar la entrega del sáb 12 dic'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('la hoja de la rifa a 320×640', (WidgetTester tester) async {
    pantalla(tester, const Size(320, 640));
    estado.generadorDeSufijo = () => 'Q7KM';
    await abrir(tester, '/san/barrio');
    await tester.tap(find.text('Rifar la entrega del sáb 12 dic'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.scrollUntilVisible(find.textContaining('Clave de la rifa'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Clave de la rifa: BARRIO-2026-12-12-4-Q7KM · quedaban 4'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Listo'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('Pagos es corto y «se lo pasas a …» vive en la pantalla del mes', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/pagos');
    expect(find.textContaining('se los pasas a'), findsNothing);
    expect(find.textContaining(';'), findsNothing);
    await cerrar(tester);
    await abrir(tester, '/san/contabilidad/mes');
    final Finder f = find.textContaining('se lo pasas a');
    expect(f, findsWidgets);
    expect(tester.widget<Text>(f.first).data!.contains('..'), isFalse);
    await cerrar(tester);
  });

  testWidgets('las 4 tarjetas de san llevan el mismo estilo de título (16/600)',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    for (final String ruta in <String>['/inicio', '/sanes']) {
      await abrir(tester, ruta);
      TextStyle? estilo;
      for (final String n in <String>[
        oficina.nombre,
        familiar.nombre,
        contabilidad.nombre,
        barrio.nombre,
      ]) {
        final Finder f = find.text(n);
        expect(f, findsWidgets, reason: '$ruta $n');
        final TextStyle e = tester.widget<Text>(f.first).style!;
        estilo ??= e;
        expect(e.fontSize, estilo.fontSize, reason: '$ruta $n');
        expect(e.fontWeight, estilo.fontWeight, reason: '$ruta $n');
      }
      expect(estilo!.fontWeight, FontWeight.w600);
      expect(estilo.fontSize, 16);
      await cerrar(tester);
    }
  });

  testWidgets('«No me llegó» cuenta como atrasado en Turnos y se nombra',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/validar');
    await tester.tap(find.text('Revisar uno por uno'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No me llegó'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar estos pagos?'), findsOneWidget);
    await tester.tap(find.text('Sí, confirmar'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
    final List<Miembro> quienes = <Miembro>[
      for (final CuotaMiembro q in estado.cuotasOficina)
        if (q.estado == EstadoCuota.atrasado || q.estado == EstadoCuota.noLlego) q.miembro,
    ];
    expect(estado.cuotasOficina.any((CuotaMiembro q) => q.estado == EstadoCuota.noLlego), isTrue);
    await abrir(tester, '/san/oficina');
    final String linea = quienes.length == 1
        ? '${quienes.first.corto} está atrasado'
        : '${quienes.first.corto} y ${quienes.length - 1} más están atrasados';
    expect(find.text(linea), findsOneWidget);
    expect(find.text('${oficina.numeros - quienes.length} de ${oficina.numeros}'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('la leyenda de la barra de cuotas se lee una sola vez', (WidgetTester tester) async {
    telefono(tester);
    final SemanticsHandle h = tester.ensureSemantics();
    await abrir(tester, '/cuotas');
    expect(find.bySemanticsLabel(RegExp(r'faltan \d+')), findsOneWidget);
    h.dispose();
    await cerrar(tester);
  });

  // ---------- 0.10: armar el san ----------

  Finder campoDe(String etiqueta) => find.widgetWithText(TextField, etiqueta);

  bool listoEncendido(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Listo')).onPressed != null;

  IconButton paso(WidgetTester tester, String tooltip) => tester.widget<IconButton>(
      find.byWidgetPredicate((Widget w) => w is IconButton && w.tooltip == tooltip));

  Future<void> tocarPaso(WidgetTester tester, String tooltip, [int veces = 1]) async {
    for (int i = 0; i < veces; i++) {
      final Finder f =
          find.byWidgetPredicate((Widget w) => w is IconButton && w.tooltip == tooltip);
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pump();
    }
  }

  /// Elige [opcion] en el desplegable con la etiqueta [etiqueta].
  Future<void> elegirFecha(WidgetTester tester, String etiqueta, String opcion) async {
    await tester.ensureVisible(find.widgetWithText(DropdownButtonFormField<int?>, etiqueta));
    await tester.tap(find.widgetWithText(DropdownButtonFormField<int?>, etiqueta));
    await tester.pumpAndSettle();
    await tester.tap(find.text(opcion).last);
    await tester.pumpAndSettle();
  }

  const Size grande = Size(390, 7000);

  testWidgets('/armar con el demo: quedan 5 de 100, 7 de 10 fechas completas y Listo apagado',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    final SemanticsHandle h = tester.ensureSemantics();
    await abrir(tester, '/armar');
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('San de la cooperativa · RD\$1,000 por número · 10 fechas de RD\$100,000'),
        findsOneWidget);
    expect(find.text('Quedan 5 de 100'), findsOneWidget);
    expect(find.text('números sin dueño'), findsOneWidget);
    expect(find.text('7 de 10 fechas completas · 3 personas sin fecha · falta 1 teléfono'),
        findsOneWidget);
    expect(find.text('Falta el teléfono'), findsOneWidget);
    expect(find.text('Agregar persona'), findsOneWidget);
    expect(find.text('Acomodar a los que faltan (3)'), findsOneWidget);
    // Sin fecha
    expect(find.text('Sin turno todavía (3)'), findsOneWidget);
    expect(find.text('2 números · cobra RD\$20,000'), findsOneWidget);
    expect(find.text('3 números · cobra RD\$30,000'), findsOneWidget);
    expect(find.text('5 números · cobra RD\$50,000'), findsOneWidget);
    expect(find.text('No pidieron turno. Toca “Acomodar” y MiSan los reparte por sorteo.'),
        findsOneWidget);
    expect(find.text('Turno pedido'), findsNWidgets(3));
    // Fechas
    expect(find.text('jue 17 dic 2026'), findsOneWidget);
    expect(find.text('mié 28 abr 2027'), findsOneWidget);
    expect(find.text('Completa'), findsNWidgets(7));
    expect(find.text('Faltan 2'), findsOneWidget);
    expect(find.text('Faltan 3'), findsOneWidget);
    expect(find.text('Faltan 10'), findsOneWidget);
    expect(find.text('Yokasta R. · 5 números, Ana Lucía F. · 3 números, Ramón P. · 2 números'), findsOneWidget);
    expect(find.text('Nadie cobra todavía en esta fecha.'), findsOneWidget);
    expect(find.text('Caben 3: 1 persona de 3 · 3 personas de 1'), findsOneWidget);
    // Las completas van plegadas, sin lápiz y sin tira; las que faltan, con las dos.
    expect(find.byTooltip('Cambiar la fecha 1'), findsNothing);
    expect(find.byTooltip('Cambiar la fecha 9'), findsOneWidget);
    expect(find.bySemanticsLabel('7 de 10 números tomados'), findsOneWidget);
    expect(find.bySemanticsLabel('8 de 10 números tomados'), findsOneWidget);
    expect(find.bySemanticsLabel('10 de 10 números tomados'), findsNothing);
    // Barra de abajo
    expect(find.text('Faltan 5 números por repartir.'), findsOneWidget);
    expect(listoEncendido(tester), isFalse);
    expect(tester.takeException(), isNull);
    h.dispose();
    await cerrar(tester);
  });

  testWidgets('/armar: una fecha completa se abre y se cierra al tocar su línea',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    expect(find.text('Ramón Peña'), findsNothing);
    await tester.tap(find.text('Yokasta R. · 5 números, Ana Lucía F. · 3 números, Ramón P. · 2 números'));
    await tester.pump();
    expect(find.text('Ramón Peña'), findsOneWidget);
    expect(find.byTooltip('Cambiar la fecha 1'), findsOneWidget);
    expect(find.text('RD\$50,000'), findsWidgets);
    await tester.tap(find.text('Yokasta R. · 5 números, Ana Lucía F. · 3 números, Ramón P. · 2 números'));
    await tester.pump();
    expect(find.text('Ramón Peña'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/armar: «Acomodar a los que faltan (3)» las acomoda, muestra la clave y «Deshacer» las devuelve',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    expect(find.textContaining('se sortearon'), findsNothing);
    await tester.tap(find.text('Acomodar a los que faltan (3)'));
    await tester.pump();
    expect(find.text('Acomodé a 3.'), findsOneWidget);
    expect(find.text('Sin turno todavía (3)'), findsNothing);
    expect(find.text('Acomodar a los que faltan (3)'), findsNothing);
    expect(find.text('Faltan 5 números por repartir.'), findsOneWidget);
    expect(find.textContaining('Los que no pidieron turno se sortearon · clave '), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Deshacer'));
    await tester.pump();
    expect(find.text('Acomodar a los que faltan (3)'), findsOneWidget);
    expect(find.text('Sin turno todavía (3)'), findsOneWidget);
    expect(find.textContaining('se sortearon'), findsNothing);
    // Otra vez, y ahora se ve cómo se comprueba.
    await tester.tap(find.text('Acomodar a los que faltan (3)'));
    await tester.pump();
    expect(find.text('Cómo se comprueba'), findsOneWidget);
    await tester.tap(find.text('Cómo se comprueba'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Con esta clave y la misma lista, el sorteo siempre sale igual. Nadie puede cambiarlo sin que se note.'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar: agregar, acomodar y llegar a «Cuadra: 100 de 100»',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Al terminar de armar el san podrás enviarle su invitación por WhatsApp con un toque.'), findsOneWidget);
    await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
    await tester.enterText(campoDe('Teléfono'), '809-555-0190');
    await tester.pump();
    await tocarPaso(tester, 'Agregar medio número', 8);
    expect(find.text('¿Qué turno pidió?'), findsOneWidget);
    for (final String o in <String>['Ninguno', 'El primero', 'El último', 'Otro']) {
      expect(find.text(o), findsOneWidget);
    }
    expect(find.text('MiSan le da turno por sorteo, con los demás que no pidieron.'), findsOneWidget);
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Quedan 0 de 100'), findsOneWidget);
    expect(find.text('7 de 10 fechas completas · 4 personas sin fecha · falta 1 teléfono'),
        findsOneWidget);
    expect(find.text('Hay 4 personas sin fecha.'), findsOneWidget);
    expect(listoEncendido(tester), isFalse);
    // Acomodar: hay una combinación en que todos caben enteros y las 10 fechas cuadran.
    await tester.tap(find.text('Acomodar a los que faltan (4)'));
    await tester.pump();
    expect(find.text('Listo: acomodé a 4 y las 10 fechas cuadran.'), findsOneWidget);
    expect(find.text('Cuadra: 100 de 100'), findsOneWidget);
    expect(find.text('Falta 1 teléfono.'), findsOneWidget);
    expect(listoEncendido(tester), isFalse);
    await tester.pump(const Duration(seconds: 9));
    await tester.tap(find.text('Domingo Báez'));
    await tester.pumpAndSettle();
    await tester.enterText(campoDe('Teléfono'), '809-555-0191');
    await tester.pump();
    await tester.tapAt(const Offset(195, 10));
    await tester.pumpAndSettle();
    expect(find.text('Falta 1 teléfono.'), findsNothing);
    expect(find.text('Falta el teléfono'), findsNothing);
    expect(listoEncendido(tester), isTrue);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaSanNumeros), findsOneWidget);
    expect(find.text('Listo: armaste las 10 fechas.'), findsOneWidget);
    expect(sinTerminar.de('cooperativa'), isNull);
    expect(find.text('Invitar'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar: si alguien no cabe entero abre «Para que cuadre» y nadie queda en dos fechas',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    // Dos fechas de 5: 4, 4 y 2 no se pueden acomodar enteros (4 + 4 + 2 = 10, pero 2 no cabe).
    Miembro m(String n, String tel) => miembroImportado(n, tel);
    estado.guardarArmado(
      'cooperativa',
      Armado(
        fechas: <DateTime>[DateTime(2027, 1, 12), DateTime(2027, 2, 12)],
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba', '809-555-0101')),
          PersonaArmada('p2', m('Beto Prueba', '809-555-0102')),
          PersonaArmada('p3', m('Carla Prueba', '809-555-0103')),
        ],
        puestos: const <Puesto>[Puesto('p1', 4), Puesto('p2', 4), Puesto('p3', 2)],
        cupo: 10,
        porFecha: 5,
        tope: 5,
        cuota: 1000,
      ),
    );
    await abrir(tester, '/armar');
    await tester.tap(find.text('Acomodar a los que faltan (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Para que cuadre'), findsOneWidget);
    expect(find.textContaining('no le caben sus'), findsOneWidget);
    expect(find.textContaining('juntos.'), findsOneWidget);
    expect(find.text('Ahora no'), findsOneWidget);
    expect(find.text('Partir así'), findsNothing);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.text('Para que cuadre'), findsNothing);
    // Quien no cupo sigue sin fecha, con su nota; nadie se partió.
    expect(find.text('No cabe completo'), findsOneWidget);
    expect(find.text('Cuadra: 10 de 10'), findsNothing);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar: «¿Qué turno pidió?» tiene cuatro opciones y «El último» deja a la persona en la última fecha con «Turno pedido»',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
    await tester.pump();
    for (final String o in <String>['Ninguno', 'El primero', 'El último', 'Otro']) {
      expect(find.widgetWithText(FilterChip, o), findsOneWidget, reason: o);
    }
    // La fecha 1 está completa: «El primero» sale apagado y dice por qué.
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'El primero')).onSelected, isNull);
    expect(find.text('La fecha 1 está completa.'), findsOneWidget);
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'El último')).onSelected, isNotNull);
    await tester.tap(find.widgetWithText(FilterChip, 'El último'));
    await tester.pump();
    expect(find.text('Cobra el mié 28 abr 2027 · caben 10'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Otro'));
    await tester.pump();
    expect(find.text('Fecha'), findsWidgets);
    await tester.tap(find.widgetWithText(FilterChip, 'El último'));
    await tester.pump();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Quedan 4 de 100'), findsOneWidget);
    expect(find.text('Hansel Soto'), findsOneWidget);
    expect(find.text('Turno pedido'), findsNWidgets(4));
    expect(find.text('Sin turno todavía (3)'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/armar: «Agregar aquí» limita los números a lo que falta y «poner otra» deja la hoja',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    // La primera «Agregar aquí» es la de la fecha 9, a la que le faltan 3.
    await tester.tap(find.text('Agregar aquí').at(1));
    await tester.pumpAndSettle();
    expect(find.text('¿Qué turno pidió?'), findsOneWidget);
    expect(find.text('9 · lun 12 abr · caben 3'), findsOneWidget);
    await tocarPaso(tester, 'Agregar medio número', 10);
    expect(paso(tester, 'Agregar medio número').onPressed, isNull);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('3')), findsOneWidget);
    await tester.enterText(campoDe('Nombre'), 'Prueba Uno');
    await tester.pump();
    await tester.tap(find.text('Agregar y poner otra'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Agregar y poner otra'), findsOneWidget);
    expect(tester.widget<TextField>(campoDe('Nombre')).controller!.text, '');
    expect(find.text('Quedan 2 de 100'), findsOneWidget);
    expect(find.text('8 de 10 fechas completas · 3 personas sin fecha · faltan 2 teléfonos'), findsOneWidget);
    // La siguiente ya no puede pasar de lo que queda sin dueño.
    await tocarPaso(tester, 'Agregar medio número', 8);
    expect(paso(tester, 'Agregar medio número').onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('/armar: sin números por repartir, «Agregar persona» solo avisa',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
    await tester.pump();
    await tocarPaso(tester, 'Agregar medio número', 8);
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar persona'));
    await tester.pump();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Ya están los 100 números repartidos.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar: la razón de abajo es un botón que lleva a la primera fecha incompleta',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 700));
    final SemanticsHandle h = tester.ensureSemantics();
    await abrir(tester, '/armar');
    expect(find.bySemanticsLabel('Faltan 5 números por repartir., ir'), findsOneWidget);
    final Finder razon = find.text('Faltan 5 números por repartir.');
    expect(find.ancestor(of: razon, matching: find.byType(TextButton)), findsOneWidget);
    // La fecha 9 está abajo de la pantalla de 700 de alto: la fecha 1 sí se ve, la 9 no.
    expect(find.byTooltip('Cambiar la fecha 6').hitTestable(), findsNothing);
    await tester.tap(razon);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cambiar la fecha 6').hitTestable(), findsOneWidget);
    h.dispose();
    await cerrar(tester);
  });

  testWidgets('/armar: la razón «Hay 4 personas sin fecha.» lleva a «Sin fecha»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 700));
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
    await tester.pump();
    await tocarPaso(tester, 'Agregar medio número', 8);
    await tester.ensureVisible(find.text('Agregar'));
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hay 4 personas sin fecha.'));
    await tester.pumpAndSettle();
    expect(find.text('Sin turno todavía (4)').hitTestable(), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/armar: el «+» de Números se apaga al llegar al tope por persona',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    // El demo tiene tope 5 y quedan 5 sin dueño: con tope 5 el «+» se apaga en 5, no en 6.
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    await tocarPaso(tester, 'Agregar medio número', 8);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('5')), findsOneWidget);
    expect(paso(tester, 'Agregar medio número').onPressed, isNull);
    expect(paso(tester, 'Quitar medio número').onPressed, isNotNull);
    await cerrar(tester);
  });

  testWidgets('/armar con medio número: el contador va ½ → 1 → 2 (nunca 1½) y se apaga en el tope',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    expect(find.text('Va a medias con otra persona'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('1')), findsOneWidget);
    await tocarPaso(tester, 'Agregar medio número');
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('1½')), findsNothing);
    await tocarPaso(tester, 'Quitar medio número', 2);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('½')), findsOneWidget);
    expect(paso(tester, 'Quitar medio número').onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('/armar con medio número: «Va a medias» agrega a las dos personas con ½ en la misma vuelta',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar persona'));
    await tester.pumpAndSettle();
    await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
    await tester.pump();
    await tester.tap(find.text('Va a medias con otra persona'));
    await tester.pump();
    expect(find.text('Nombre de la otra persona'), findsOneWidget);
    await tester.enterText(campoDe('Nombre de la otra persona'), 'Marcos Peña');
    await tester.pump();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Hansel Soto'), findsOneWidget);
    expect(find.text('Marcos Peña'), findsOneWidget);
    expect(find.text('Quedan 4 de 100'), findsOneWidget);
    expect(find.text('Sin turno todavía (5)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar con medio número: si la fecha solo tiene lugar para medio, «Va a medias» lo dice',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    Miembro m(String n, String tel) => miembroImportado(n, tel);
    estado.guardarArmado(
      'cooperativa',
      Armado(
        fechas: <DateTime>[DateTime(2027, 1, 12), DateTime(2027, 2, 12)],
        personas: <PersonaArmada>[PersonaArmada('p1', m('Ana Prueba', '809-555-0101'))],
        puestos: const <Puesto>[Puesto('p1', 3, 0, true)],
        cupo: 8,
        porFecha: 4,
        tope: 4,
        cuota: 1000,
        escala: 2,
      ),
    );
    await abrir(tester, '/armar');
    await tester.tap(find.text('Agregar aquí').first);
    await tester.pumpAndSettle();
    await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
    await tester.pump();
    await tester.tap(find.text('Va a medias con otra persona'));
    await tester.pump();
    await tester.enterText(campoDe('Nombre de la otra persona'), 'Marcos Peña');
    await tester.pump();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('En la fecha 1 solo cabe medio número.'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/armar con medio número: la media casilla dice «9½ de 10 números tomados»',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    final SemanticsHandle h = tester.ensureSemantics();
    Miembro m(String n, String tel) => miembroImportado(n, tel);
    estado.guardarArmado(
      'cooperativa',
      Armado(
        fechas: <DateTime>[DateTime(2027, 1, 12), DateTime(2027, 2, 12)],
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba', '809-555-0101')),
          PersonaArmada('p2', m('Beto Prueba', '809-555-0102')),
        ],
        puestos: const <Puesto>[Puesto('p1', 19, 0, true), Puesto('p2', 10, 1, true)],
        cupo: 40,
        porFecha: 20,
        tope: 10,
        cuota: 1000,
        escala: 2,
      ),
    );
    await abrir(tester, '/armar');
    expect(find.bySemanticsLabel('9½ de 10 números tomados'), findsOneWidget);
    expect(find.bySemanticsLabel('5 de 10 números tomados'), findsOneWidget);
    expect(find.text('Quedan 5½ de 20'), findsOneWidget);
    h.dispose();
    await cerrar(tester);
  });

  testWidgets('/nuevo: «Lo mínimo que se puede llevar» y el medio número exige cuotas pares',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    await tester.tap(find.text('Por números'));
    await tester.pump();
    expect(find.text('Lo mínimo que se puede llevar'), findsOneWidget);
    expect(find.text('Un número'), findsOneWidget);
    expect(find.text('Medio número'), findsOneWidget);
    expect(find.text('Medio número paga RD\$500 por fecha y cobra RD\$5,000.'), findsNothing);
    await tester.tap(find.text('Medio número'));
    await tester.pump();
    expect(find.textContaining('Medio número paga RD\$500 por fecha y cobra RD\$5,000.'),
        findsOneWidget);
    await tester.enterText(find.byKey(const Key('cuota-numero')), '1001');
    await tester.enterText(find.byKey(const Key('reparte-fecha')), '100100');
    await tester.pump();
    expect(find.text('Con medio número, lo que paga cada número tiene que ser par.'), findsOneWidget);
    await cerrar(tester);
  });

  /// Abre «Que la gente elija» en el demo, abre la elección con [todas] las fechas o ninguna y
  /// cierra la hoja.
  Future<void> abrirEleccionDemo(WidgetTester tester, {bool todas = false}) async {
    await tester.tap(find.text('Que la gente elija'));
    await tester.pumpAndSettle();
    if (todas) {
      await tester.tap(find.text('Todas'));
      await tester.pump();
    }
    await tester.tap(find.text('Abrir y compartir'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 10));
    await tester.pumpAndSettle();
  }

  testWidgets('/armar: «Que la gente elija» abre sin fechas marcadas y «Abrir y compartir» da el enlace y el mensaje',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    expect(find.text('Elección abierta'), findsNothing);
    await tester.tap(find.text('Que la gente elija'));
    await tester.pumpAndSettle();
    expect(find.text('Mandas el enlace y cada quien pide sus números. Tú aceptas a cada persona.'),
        findsOneWidget);
    expect(find.text('Fechas que se pueden elegir'), findsOneWidget);
    expect(find.text('Las que no abras se reparten por sorteo.'), findsOneWidget);
    expect(find.text('9 · lun 12 abr · caben 3'), findsOneWidget);
    expect(
        tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).where((CheckboxListTile c) => c.value == true),
        isEmpty);
    expect(find.text('Se puede elegir hasta'), findsOneWidget);
    await tester.tap(find.text('Todas'));
    await tester.pump();
    expect(
        tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).where((CheckboxListTile c) => c.value == true),
        isNotEmpty);
    await tester.tap(find.text('Ninguna'));
    await tester.pump();
    expect(
        tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).where((CheckboxListTile c) => c.value == true),
        isEmpty);
    await tester.tap(find.text('Abrir y compartir'));
    await tester.pumpAndSettle();
    expect(find.text('misan.do/u/COOP2026'), findsOneWidget);
    expect(
        find.text(
            'Entra a San de la cooperativa en MiSan y pide tus números: misan.do/u/COOP2026. Se puede hasta el jue 10 dic.'),
        findsOneWidget);
    expect(find.text('Compartir por WhatsApp'), findsOneWidget);
    expect(find.text('Copiar enlace'), findsOneWidget);
    expect(find.text('Cerrar ahora y sortear'), findsOneWidget);
    await tester.tapAt(const Offset(195, 10));
    await tester.pumpAndSettle();
    expect(find.text('Elección abierta'), findsOneWidget);
    expect(find.text('La gente puede elegir hasta el jue 10 dic.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/armar: la fecha límite tiene que ser antes del primer pago',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Que la gente elija'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tiene que ser antes del primer pago'), findsNothing);
    await tester.tap(find.text('jue 10 dic 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.tap(find.text('ACEPTAR'));
    await tester.pumpAndSettle();
    expect(find.text('Tiene que ser antes del primer pago (jue 17 dic).'), findsOneWidget);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Abrir y compartir')).onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('/armar: una fecha límite pasada dice «Tiene que ser de hoy en adelante.»',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Que la gente elija'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('jue 10 dic 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('1')));
    await tester.tap(find.text('ACEPTAR'));
    await tester.pumpAndSettle();
    expect(find.text('Tiene que ser de hoy en adelante.'), findsOneWidget);
    expect(find.textContaining('Tiene que ser antes del primer pago'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/armar: «Llega un pedido» (demostración) → «Por aceptar», «Aceptar», «No» con «Deshacer» y las marcas',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await abrirEleccionDemo(tester, todas: true);
    expect(find.text('Se puede elegir'), findsNWidgets(3));
    expect(find.text('Por aceptar (1)'), findsNothing);
    await demo(tester, 'Llega un pedido');
    await tester.pump();
    expect(find.text('Por aceptar (1)'), findsOneWidget);
    expect(find.text('Nicolás Ferreira'), findsOneWidget);
    expect(find.textContaining('2 números · pidió el'), findsOneWidget);
    expect(find.text('Aceptar'), findsOneWidget);
    await tester.tap(find.text('Aceptar'));
    await tester.pump();
    expect(find.text('Por aceptar (1)'), findsNothing);
    // Eligió una fecha: al abrir la fecha se ve «Eligió este turno».
    await tester.tap(find.textContaining('Nicolás F. · 2 números'));
    await tester.pump();
    expect(find.text('Eligió este turno'), findsOneWidget);
    // El segundo pedido: que se lo rifen; «No» lo quita y «Deshacer» lo devuelve.
    await demo(tester, 'Llega un pedido');
    await tester.pump();
    expect(find.text('Por aceptar (1)'), findsOneWidget);
    expect(find.text('Yahaira Montás'), findsOneWidget);
    expect(find.textContaining('que se lo rifen'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pump();
    expect(find.text('Por aceptar (1)'), findsNothing);
    expect(find.text('Le dije que no a Yahaira Montás'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Deshacer'));
    await tester.pump();
    expect(find.text('Por aceptar (1)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar: con un pedido por aceptar no se cierra y «Cerrar ahora y sortear» cierra y sortea',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await abrirEleccionDemo(tester, todas: true);
    await demo(tester, 'Llega un pedido');
    await tester.pump();
    await demo(tester, 'Llega la fecha límite', volver: false);
    expect(find.text('Primero acepta o di que no a la persona que falta.'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Elección abierta'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.tap(find.text('Aceptar'));
    await tester.pump();
    await tester.tap(find.text('Elección abierta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar ahora y sortear'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Elección cerrada.'), findsOneWidget);
    expect(find.text('Elección abierta'), findsNothing);
    expect(find.text('Que la gente elija'), findsOneWidget);
    expect(find.text('Se puede elegir'), findsNothing);
    expect(find.textContaining('Los que no pidieron turno se sortearon · clave '), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('/armar: la excepción deja pasar del máximo, lleva marca y avisa al quitarla',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Domingo Báez'));
    await tester.pumpAndSettle();
    expect(find.text('Dejar que lleve más del máximo'), findsOneWidget);
    expect(find.text('Para cuando sobran números y alguien quiere otro.'), findsOneWidget);
    expect(paso(tester, 'Agregar medio número').onPressed, isNull);
    await tester.tap(find.text('Dejar que lleve más del máximo'));
    await tester.pump();
    expect(paso(tester, 'Agregar medio número').onPressed, isNotNull);
    await tocarPaso(tester, 'Agregar medio número');
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('6')), findsOneWidget);
    await tester.tap(find.text('Dejar que lleve más del máximo'));
    await tester.pump();
    expect(find.text('Bájale a 5 números antes de quitar la excepción.'), findsOneWidget);
    await tester.tapAt(const Offset(195, 10));
    await tester.pumpAndSettle();
    expect(find.text('Con excepción'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/importar: una fila por encima del máximo entra con excepción y la pantalla lo avisa',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 5000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tTeléfono\tNúmeros\n'
        'Ana Prueba\t809-555-0141\t12\n'
        'Beto Prueba\t829-555-0142\t8');
    await tester.pumpAndSettle();
    expect(find.text('A Ana Prueba le puse excepción: lleva más del máximo.'), findsOneWidget);
    expect(find.textContaining('A Beto Prueba le puse'), findsNothing);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Con excepción'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/foto: el ejemplo muestra 6 filas, una con «Falta el país de este celular.», y «Seguir» abre /armar con 6 personas',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 4000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/foto');
    expect(find.text('Leer una lista en foto'), findsOneWidget);
    expect(
        find.text(
            'Tómale una foto a tu lista en papel: nombre, números, fecha y teléfono. MiSan la lee y tú la revisas antes de crear el san.'),
        findsOneWidget);
    expect(find.text('Tomar o elegir foto'), findsOneWidget);
    expect(find.text('Cuando esto esté listo, la foto se mandará a un servicio que lee imágenes y no se guardará.'), findsOneWidget);
    expect(find.text('Esto fue lo que leí. Revísalo.'), findsNothing);
    await demo(tester, 'Usar una lista de ejemplo');
    await tester.pumpAndSettle();
    expect(find.text('Esto fue lo que leí. Revísalo.'), findsOneWidget);
    expect(find.text('Demostración: esta lista es un ejemplo.'), findsOneWidget);
    expect(find.text('Falta el país de este celular.'), findsOneWidget);
    expect(find.text('Daniela Rosario'), findsWidgets);
    expect(find.text('Esteban Cruz'), findsWidgets);
    expect(find.textContaining('En esta maqueta todavía no se leen fotos'), findsNothing);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Quedan 0 de 20'), findsOneWidget);
    expect(find.text('Turno pedido'), findsWidgets);
    expect(find.text('Sin turno todavía (2)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/nuevo: «Desde una foto» sin Plus abre la hoja de Plus y con Plus abre /foto',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    expect(find.text('Desde una foto'), findsOneWidget);
    await tester.tap(find.text('Desde una foto'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(find.text('Leer una lista en foto'), findsOneWidget);
    expect(find.textContaining('Demo: '), findsNothing);
    expect(accionesDemo.value.any((AccionDemo a) => a.id == 'lista-foto'), isTrue);
    await cerrar(tester);
  });

  testWidgets('/importar: «0,5», «½», «1/2» y «medio» hacen un san con medio número; «0.25» no',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 5000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tTeléfono\tNúmeros\n'
        'Ana Prueba\t809-555-0141\t5\n'
        'Beto Prueba\t829-555-0142\t0,5\n'
        'Carla Prueba\t849-555-0143\t½\n'
        'Dani Prueba\t809-555-0144\t1/2\n'
        'Eva Prueba\t809-555-0145\tmedio');
    await tester.pumpAndSettle();
    expect(find.text('Este san lleva medio número.'), findsOneWidget);
    expect(find.textContaining('medio número · cobra RD\$500'), findsWidgets);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tTeléfono\tNúmeros\n'
        'Ana Prueba\t809-555-0141\t5\n'
        'Beto Prueba\t829-555-0142\t0.25');
    await tester.pumpAndSettle();
    expect(find.text('Los números van de medio o enteros: ½, 1, 2, 3…'), findsOneWidget);
    expect(find.text('Este san lleva medio número.'), findsNothing);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('/importar: una fila con «último» llega a /armar en la última fecha con «Turno pedido»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 5000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tTeléfono\tNúmeros\tFecha\n'
        'Ana Prueba\t809-555-0141\t5\t27/01/2027\n'
        'Beto Prueba\t829-555-0142\t5\túltimo\n'
        'Carla Prueba\t849-555-0143\t5\t27/01/2027\n'
        'Dani Prueba\t809-555-0144\t5');
    await tester.pumpAndSettle();
    expect(find.text('No entendí esta fecha'), findsNothing);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Turno pedido'), findsWidgets);
    expect(find.text('Sin turno todavía (1)'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/armar: «Quitar del san» y «Deshacer» devuelven el estado',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Domingo Báez'));
    await tester.pumpAndSettle();
    expect(find.text('5 números · sin fecha todavía'), findsOneWidget);
    await tester.ensureVisible(find.text('Quitar del san'));
    await tester.tap(find.text('Quitar del san'));
    await tester.pumpAndSettle();
    expect(find.text('Domingo B. ya no está'), findsOneWidget);
    expect(find.text('Quedan 10 de 100'), findsOneWidget);
    expect(find.text('Sin turno todavía (2)'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pump();
    expect(find.text('Quedan 5 de 100'), findsOneWidget);
    expect(find.text('Sin turno todavía (3)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('P0: lo que se arma en /armar sigue igual al salir y volver',
      (WidgetTester tester) async {
    pantalla(tester, grande);
    await abrir(tester, '/armar');
    await tester.tap(find.text('Acomodar a los que faltan (3)'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
    await abrir(tester, '/armar');
    expect(find.text('Sin turno todavía (3)'), findsNothing);
    expect(find.textContaining('Los que no pidieron turno se sortearon · clave '), findsOneWidget);
    await cerrar(tester);
  });

  test('el demo de la cooperativa: 95 de 100 números, 7 fechas completas, Yokasta cobra 5 el 17 dic',
      () {
    final Armado a = armadoCooperativa();
    expect(a.fechas.length, 10);
    // El demo lleva medio número: todo en mitades (10 = 5 números).
    expect(a.escala, 2);
    expect(a.sinDueno, 10);
    expect(a.fechasCompletas, 7);
    expect(a.personasSinFecha, 3);
    final PersonaArmada yokasta =
        a.personas.firstWhere((PersonaArmada p) => p.miembro == Gente.yokasta);
    expect(a.puestos.where((Puesto p) => p.personaId == yokasta.id).single.numeros, 10);
    expect(a.puestos.where((Puesto p) => p.personaId == yokasta.id).single.fecha, 0);
    expect(a.cuota, 1000);
    expect(a.tope, 10);
  });

  testWidgets('/nuevo: «Por números» con «Quien organiza» lleva a /armar',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    await tester.tap(find.text('Por números'));
    await tester.pump();
    expect(find.text('¿Quién decide cuántos números lleva cada quien?'), findsOneWidget);
    expect(find.text('Quien organiza'), findsOneWidget);
    expect(find.text('Tú asignas los números de cada persona y MiSan te ayuda a cuadrar.'),
        findsOneWidget);
    expect(find.text('Cada quien al entrar'), findsOneWidget);
    expect(find.text('Cada invitado escoge cuántos lleva, hasta el tope.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
    await tester.pump();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    // Por números no se pregunta el orden: una línea dice cómo se arma.
    expect(find.text('El orden'), findsOneWidget);
    expect(
        find.text(
            'El orden lo armas en el paso siguiente: pones a quien pidió turno y MiSan sortea a los demás.'),
        findsOneWidget);
    expect(find.text('Sorteo en la app'), findsNothing);
    expect(find.text('Ya tienen el orden'), findsNothing);
    expect(find.text('Se rifa en cada entrega'), findsNothing);
    expect(find.text('¿Cómo se decide el orden?'), findsNothing);
    await tester.tap(find.text('Crear san'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Quedan 100 de 100'), findsOneWidget);
    expect(find.text('Agregar persona'), findsOneWidget);
    expect(find.text('Faltan 100 números por repartir.'), findsOneWidget);
    expect(listoEncendido(tester), isFalse);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/nuevo: san igual para todos tiene tres opciones de orden, sin papelitos ni acuerdo',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
    await tester.pump();
    final Finder cuota = find.widgetWithText(TextField, 'Cuota en RD\$');
    await tester.scrollUntilVisible(cuota, 150, scrollable: find.byType(Scrollable).first);
    await tester.enterText(cuota, '1000');
    await tester.pump();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo se decide el orden?'), findsOneWidget);
    expect(find.text('Sorteo en la app'), findsOneWidget);
    expect(find.text('Ya tienen el orden'), findsOneWidget);
    expect(find.text('Se rifa en cada entrega'), findsOneWidget);
    expect(find.text('Papelitos en persona'), findsNothing);
    expect(find.text('Lo acuerdan entre todos'), findsNothing);
    expect(find.text('¿Cómo eligen el orden?'), findsNothing);
    expect(find.text('Cuando estén todos, MiSan sortea y le manda a cada uno su número y su fecha.'),
        findsOneWidget);
    await tester.tap(find.text('Ya tienen el orden'));
    await tester.pump();
    expect(find.text('Cuando estén todos, MiSan sortea y le manda a cada uno su número y su fecha.'),
        findsNothing);
    await cerrar(tester);
  });

  testWidgets('/nuevo: «Cada quien al entrar» sigue a /invitar', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    await tester.tap(find.text('Por números'));
    await tester.pump();
    await tester.tap(find.text('Cada quien al entrar'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
    await tester.pump();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('El orden'), findsOneWidget);
    expect(find.text('Cuando se llene el cupo, MiSan sortea las fechas y guarda una clave para comprobarlo.'),
        findsOneWidget);
    expect(find.textContaining('El orden lo armas'), findsNothing);
    await tester.tap(find.text('Crear san'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsNothing);
    expect(find.textContaining('San de la cuadra'), findsWidgets);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/nuevo: «Crear san» borra el borrador y «Listo» en /armar también',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    bool hayBorrador() => sinTerminar.lista.any((SinTerminar x) => x.id.startsWith('nuevo-'));
    await abrir(tester, '/nuevo');
    await tester.tap(find.text('Por números'));
    await tester.pump();
    await tester.tap(find.text('Cada quien al entrar'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
    await tester.pump();
    await tester.pump();
    expect(hayBorrador(), isTrue);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear san'));
    await tester.pumpAndSettle();
    expect(hayBorrador(), isFalse);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/u/coop: Yokasta R. te apartó 5 números, sin contador', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/u/coop');
    expect(find.textContaining('te invitó a formar parte de «San de la cooperativa»'),
        findsOneWidget);
    expect(find.text('Yokasta R. te apartó 5 números'), findsOneWidget);
    expect(find.text('Pagas RD\$5,000 cada fecha · cobras RD\$50,000 una vez'), findsOneWidget);
    expect(find.text('¿Cuántos números vas a llevar?'), findsNothing);
    expect(find.text('Números'), findsNothing);
    expect(find.text('¿Estás de acuerdo?'), findsOneWidget);
    expect(find.text('Sí, entro con 5 números'), findsOneWidget);
    expect(find.text('No, gracias'), findsOneWidget);
    await tester.ensureVisible(find.text('Pedir otra cantidad'));
    await tester.tap(find.text('Pedir otra cantidad'));
    await tester.pump();
    expect(find.text('Le avisamos a Yokasta R. que quieres otra cantidad.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('/u/R9T4ALMC abierto: no hay «Pedir otra cantidad» ni «¿Cómo quieres cobrar?»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/u/R9T4ALMC');
    expect(find.text('¿Cuántos números vas a llevar?'), findsNothing);
    expect(find.text('Pedir otra cantidad'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Miembros del san repartido dice que los números los asignó quien organiza',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/san/contabilidad/miembros');
    expect(find.text('Los números los asignó quien organiza.'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- 0.9: Plus, plantillas, próximo san y Excel ----------

  Future<void> abrirMenu(WidgetTester tester, String opcion) async {
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(opcion));
    await tester.pumpAndSettle();
  }

  testWidgets('el menú ⋮ de Contabilidad y del barrio: quien administra ve las cuatro entradas',
      (WidgetTester tester) async {
    telefono(tester);
    for (final String ruta in <String>['/san/contabilidad', '/san/barrio', '/san/oficina']) {
      await abrir(tester, ruta);
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Estado de cuenta (PDF)'), findsOneWidget, reason: ruta);
      expect(find.text('Guardar como plantilla'), findsOneWidget, reason: ruta);
      expect(find.text('Exportar a Excel'), findsOneWidget, reason: ruta);
      expect(find.text('Preparar el próximo san'), findsOneWidget, reason: ruta);
      expect(find.text('Plus'), findsOneWidget, reason: ruta);
      await cerrar(tester);
    }
  });

  testWidgets('el menú ⋮ del san familiar (participas) solo trae el estado de cuenta',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/familiar');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Estado de cuenta (PDF)'), findsOneWidget);
    expect(find.text('Guardar como plantilla'), findsNothing);
    expect(find.text('Exportar a Excel'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sin Plus, «Exportar a Excel» abre la hoja y «Activar Plus» sigue a la función',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/contabilidad');
    expect(estado.plus, isFalse);
    await abrirMenu(tester, 'Exportar a Excel');
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    expect(find.text('Excel y los mensajes que MiSan manda solo por WhatsApp o SMS. RD\$199 al mes por san.'),
        findsOneWidget);
    expect(find.text('Ahora no'), findsOneWidget);
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(estado.plus, isTrue);
    expect(find.text('Descargamos San de Contabilidad.xlsx'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    // Con Plus, la función se abre directo.
    await abrirMenu(tester, 'Exportar a Excel');
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(find.text('Descargamos San de Contabilidad.xlsx'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('«Ahora no» cierra la hoja de Plus y no sigue', (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/contabilidad');
    await abrirMenu(tester, 'Exportar a Excel');
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(find.text('Descargamos San de Contabilidad.xlsx'), findsNothing);
    expect(estado.plus, isFalse);
    await cerrar(tester);
  });

  testWidgets('en Nuevo san, «Desde Excel» pide Plus y luego abre /importar',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    expect(find.text('Empezar'), findsOneWidget);
    expect(find.text('En blanco'), findsOneWidget);
    await tester.tap(find.text('Desde Excel'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(find.text('Traer desde Excel'), findsOneWidget);
    expect(find.text('Pegar'), findsOneWidget);
    expect(find.text('Subir archivo'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('guardar como plantilla y usarla en Nuevo san: 28 personas y «Quedan 0 de 100»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 3000));
    await abrir(tester, '/san/contabilidad');
    await abrirMenu(tester, 'Guardar como plantilla');
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(
        find.text(
            'San de Contabilidad · 28 personas · 100 números · mensual, el día 27 · RD\$1,000 el número'),
        findsOneWidget);
    await tester.tap(find.text('Guardar plantilla'));
    await tester.pumpAndSettle();
    expect(find.text('Plantilla guardada. La usas en Nuevo san → Desde una plantilla.'),
        findsOneWidget);
    expect(estado.plantillas.length, 1);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
    await abrir(tester, '/nuevo');
    await tester.tap(find.text('Desde una plantilla'));
    await tester.pumpAndSettle();
    expect(find.text('San de Contabilidad'), findsOneWidget);
    await tester.tap(find.text('San de Contabilidad'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Quedan 0 de 100'), findsOneWidget);
    expect(find.textContaining('28 personas sin fecha'), findsWidgets);
    expect(find.text('Sin turno todavía (28)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('Nuevo san → Desde una plantilla sin plantillas lo dice',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/nuevo');
    await tester.tap(find.text('Desde una plantilla'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no tienes plantillas. Guárdala desde el menú ⋮ de un san.'),
        findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/importar: el ejemplo en el formato de Excel corrige 2 fechas, calcula el valor y abre /armar',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 7000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    expect(find.text('Copia las columnas en Excel o Google Sheets (con los títulos) y pégalas aquí.'),
        findsOneWidget);
    expect(find.text('Descargar modelo'), findsOneWidget);
    expect(find.text('Un archivo listo para llenar en Excel y subirlo aquí.'), findsOneWidget);
    await demo(tester, 'Usar un ejemplo');
    await tester.pumpAndSettle();
    expect(
        find.text(
            '26 personas · 100 números · 10 fechas. Cada número paga RD\$1,000 por fecha y cobra RD\$10,000.'),
        findsOneWidget);
    expect(find.text('Corregí 2 fechas que Excel guardó con el día y el mes al revés. Revísalas.'),
        findsOneWidget);
    expect(
        find.text(
            'A 26 personas les falta el teléfono. Puedes seguir y ponerlos después: hacen falta para terminar.'),
        findsOneWidget);
    expect(find.text('¿Cuánto vale cada número?'), findsNothing);
    expect(find.text('Totales'), findsNothing);
    expect(find.textContaining('Corrige'), findsNothing);
    expect(find.text('Crear el san'), findsNothing);
    // La lista dice lo que cobra cada persona, no lo que paga por fecha.
    expect(find.text('5 números · cobra RD\$50,000 · 17 dic 2026'), findsOneWidget);
    expect(find.text('3 números · cobra RD\$30,000 · 17 dic 2026'), findsOneWidget);
    expect(find.textContaining('RD\$5,000 ·'), findsNothing);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.text('Cuadra: 100 de 100'), findsOneWidget);
    expect(find.text('Faltan 26 teléfonos.'), findsOneWidget);
    expect(listoEncendido(tester), isFalse);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/importar: «Descargar modelo» avisa y un teléfono malo apaga «Seguir»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 3000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    await tester.tap(find.text('Descargar modelo'));
    await tester.pump();
    expect(find.text('Descargamos Modelo MiSan.xlsx'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tTeléfono\tNúmeros\tFecha\n'
        'Ana\t809-555-0141\t5\t27/01/2027\n'
        'Beto\t12\t5\t27/01/2027');
    await tester.pumpAndSettle();
    expect(find.text('Falta el país de este celular.'), findsOneWidget);
    expect(find.text('Corrige 1 fila para seguir.'), findsOneWidget);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
    await tester.tap(find.text('Beto'));
    await tester.pumpAndSettle();
    final Finder campos =
        find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.enterText(campos.at(1), '829-555-0142');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('Falta el país de este celular.'), findsNothing);
    expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
    await cerrar(tester);
  });

  testWidgets('/importar: una fecha que no suma lo mismo se avisa y apaga el botón',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 3000));
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tTeléfono\tNúmeros\tFecha\n'
        'Ana\t809-555-0141\t5\t27/01/2027\n'
        'Beto\t829-555-0142\t5\t27/01/2027\n'
        'Carla\t849-555-0143\t4\t27/02/2027\n'
        'Dani\t809-555-0144\t5\t27/02/2027\n'
        'Elsa\t829-555-0145\t10\t27/03/2027');
    await tester.pumpAndSettle();
    expect(find.text('27 feb 2027 suma 9 números; las demás 10'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir'))
            .onPressed,
        isNull);
    await cerrar(tester);
  });

  testWidgets('/importar: «Subir archivo» tiene el botón y el texto', (WidgetTester tester) async {
    telefono(tester);
    estado.activarPlus('nuevo');
    await abrir(tester, '/importar');
    await tester.tap(find.text('Subir archivo'));
    await tester.pumpAndSettle();
    expect(find.text('Sube tu Excel (.xlsx) o un CSV.'), findsOneWidget);
    expect(find.text('Elegir archivo'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/proximo: preguntar, simular respuestas y crear el próximo san',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 4200));
    await abrir(tester, '/proximo');
    expect(find.text('Preparar el próximo san'), findsOneWidget);
    expect(find.text('San de Contabilidad · termina el ${fechaCorta(DateTime(2027, 8, 27))} 2027'),
        findsOneWidget);
    expect(find.text('28 personas · 100 números'), findsOneWidget);
    expect(find.text('Cómo preguntar'), findsOneWidget);
    expect(find.text('Ahora, lo mando yo'), findsOneWidget);
    expect(find.text('Lo envías por WhatsApp al grupo o a cada persona.'), findsOneWidget);
    expect(
        find.text('MiSan lo manda solo 15 días antes · ${fechaCorta(DateTime(2027, 8, 12))} 2027'),
        findsOneWidget);
    expect(
        find.text('MiSan lo manda solo un mes antes · ${fechaCorta(DateTime(2027, 7, 27))} 2027'),
        findsOneWidget);
    expect(find.text('Plus'), findsNothing);
    expect(find.text('Por dónde'), findsNothing);
    expect(find.text('El mensaje'), findsOneWidget);
    expect(
        find.textContaining(
            'Hola, Ana. El San de Contabilidad termina el 27 ago 2027. ¿Vas a participar en el próximo? '
            'Responde aquí: Sí, con mis 4 números · Sí, con otra cantidad · No. misan.do/p/CONTA — MiSan'),
        findsOneWidget);
    // Gratis y por defecto: lo manda quien organiza.
    expect(find.text('Enviar por WhatsApp'), findsOneWidget);
    await tester.tap(find.text('Copiar mensaje'));
    await tester.pump();
    expect(find.text('Mensaje copiado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    // Una automática es gratis: sale «Por dónde» y programa con notificación.
    await tester.tap(find.text('MiSan lo manda solo 15 días antes · ${fechaCorta(DateTime(2027, 8, 12))} 2027'));
    await tester.pump();
    expect(find.text('Por dónde'), findsOneWidget);
    expect(find.text('Notificación en la app'), findsOneWidget);
    expect(find.text('Correo (a quien lo tenga)'), findsOneWidget);
    expect(find.text('Plus'), findsNWidgets(2));
    expect(
        find.text(
            'La notificación y el correo son gratis. WhatsApp y SMS cuestan por mensaje: van con MiSan Plus.'),
        findsOneWidget);
    final String programar = 'Programar para el ${fechaCorta(DateTime(2027, 8, 12))}';
    expect(find.text(programar), findsOneWidget);
    expect(find.text('Enviar por WhatsApp'), findsNothing);
    await tester.tap(find.text(programar));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(estado.plus, isFalse);
    expect(find.text('Listo: el ${fechaCorta(DateTime(2027, 8, 12))} MiSan les pregunta por notificación.'),
        findsOneWidget);
    expect(find.text('Sí 0 · Otra cantidad 0 · No 0 · Sin responder 27'), findsOneWidget);
    expect(find.textContaining('Crear el próximo san'), findsNothing);
    await demo(tester, 'Simular respuestas');
    await tester.pumpAndSettle();
    expect(find.text('Sí 20 · Otra cantidad 2 · No 3 · Sin responder 2'), findsOneWidget);
    expect(find.text('Quiere 4 (antes 6)'), findsOneWidget);
    expect(find.text('Quiere 8; el tope es 6'), findsOneWidget);
    expect(find.text('Crear el próximo san con 23 personas'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.text('Crear el próximo san con 23 personas'));
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    expect(find.textContaining('San de Contabilidad · 2.ª ronda · RD\$1,000 por número'),
        findsOneWidget);
    // Los 5 que no (o no contestaron) son 8 números, más 2 de Junior M. que bajó a 4.
    expect(find.text('Quedan 10 de 100'), findsOneWidget);
    expect(find.text('Sin turno todavía (23)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('/proximo: «Enviar por WhatsApp» es gratis y pasa a las respuestas',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 4200));
    await abrir(tester, '/proximo');
    expect(estado.plus, isFalse);
    await tester.tap(find.text('Enviar por WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(find.text('Sí 0 · Otra cantidad 0 · No 0 · Sin responder 27'), findsOneWidget);
    expect(find.text('Enviar por WhatsApp'), findsNothing);
    expect(find.textContaining('Demo: '), findsNothing);
    expect(accionesDemo.value.any((AccionDemo a) => a.id == 'simular-respuestas'), isTrue);
    await cerrar(tester);
  });

  bool casilla(WidgetTester tester, String titulo) => tester
      .widget<Checkbox>(find.descendant(
          of: find.widgetWithText(Fila, titulo), matching: find.byType(Checkbox)))
      .value!;

  testWidgets('/proximo: WhatsApp sin Plus abre la hoja; notificación y correo no',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 4200));
    await abrir(tester, '/proximo');
    await tester.tap(find.text('MiSan lo manda solo un mes antes · ${fechaCorta(DateTime(2027, 7, 27))} 2027'));
    await tester.pump();
    expect(casilla(tester, 'Notificación en la app'), isTrue);
    expect(casilla(tester, 'Correo (a quien lo tenga)'), isFalse);
    await tester.tap(find.text('Correo (a quien lo tenga)'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(casilla(tester, 'Correo (a quien lo tenga)'), isTrue);
    // «Ahora no»: queda sin marcar.
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(casilla(tester, 'WhatsApp'), isFalse);
    // «Activar Plus»: queda marcada.
    await tester.tap(find.text('SMS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(estado.plus, isTrue);
    expect(casilla(tester, 'SMS'), isTrue);
    await tester.tap(find.text('Programar para el ${fechaCorta(DateTime(2027, 7, 27))}'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Listo: el ${fechaCorta(DateTime(2027, 7, 27))} MiSan les pregunta por notificación, correo y SMS.'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('/recordatorios/oficina: los interruptores funcionan gratis con notificación y correo',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/recordatorios/oficina');
    expect(find.text('San de la oficina: MiSan les recuerda la cuota a los miembros.'),
        findsOneWidget);
    expect(find.text('Por dónde'), findsOneWidget);
    expect(find.text('Activar Plus'), findsNothing);
    expect(estado.plus, isFalse);
    expect(estado.avisosDe('oficina')[0], isTrue);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(estado.avisosDe('oficina')[0], isFalse);
    estado.ponerAviso('oficina', 0, true);
    // Marcar WhatsApp sin Plus abre la hoja; el bloque viejo ya no está en la lista.
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    expect(find.text('RD\$199 al mes por san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/recordatorios: lista los tres sanes que administras', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/recordatorios');
    expect(find.text('Avisos a tu gente'), findsOneWidget);
    expect(find.text('MiSan les recuerda la cuota a los miembros de cada san que administras.'),
        findsOneWidget);
    expect(find.text('San de la oficina'), findsOneWidget);
    expect(find.text('Activos · por notificación'), findsOneWidget);
    expect(find.text('San de Contabilidad'), findsOneWidget);
    expect(find.text('San del barrio'), findsOneWidget);
    expect(find.text('Apagados'), findsNWidgets(2));
    await tester.tap(find.text('San de Contabilidad'));
    await tester.pumpAndSettle();
    expect(find.text('Recordatorios automáticos'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/recordatorios/contabilidad: vista previa propia y Plus solo para ese san',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/recordatorios/contabilidad');
    expect(
        find.text(
            'Hola, Eddy. Te recordamos que tus 4 números del San de Contabilidad (RD\$4,000) vencen el dom 27 dic. Esa fecha cobran Junior M. y Ana Lucía F. — MiSan'),
        findsOneWidget);
    expect(find.text('Cada miembro debe aceptar recibir mensajes por WhatsApp o SMS.'),
        findsNothing);
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(estado.plusEn('contabilidad'), isTrue);
    expect(estado.plusEn('oficina'), isFalse);
    expect(estado.canalesRecordatorioDe('contabilidad')[2], isTrue);
    expect(find.text('Cada miembro debe aceptar recibir mensajes por WhatsApp o SMS.'),
        findsOneWidget);
    await cerrar(tester);
  });

  test('Plus por san', () {
    final EstadoApp e = EstadoApp();
    expect(e.plus, isFalse);
    e.activarPlus('oficina');
    expect(e.plusEn('oficina'), isTrue);
    expect(e.plusEn('contabilidad'), isFalse);
    expect(e.plus, isTrue);
    e.desactivarPlus();
    expect(e.plus, isFalse);
    expect(e.sanesPlus, isEmpty);
  });

  testWidgets('requierePlus con un san sin Plus muestra la hoja y «Activar Plus» lo activa',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/san/barrio');
    await abrirMenu(tester, 'Exportar a Excel');
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(estado.plusEn('barrio'), isTrue);
    expect(estado.plusEn('contabilidad'), isFalse);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('Avisos a ti: «Por dónde», WhatsApp sin Plus ofrece Plus y no marca',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/como-te-avisamos');
    expect(find.text('Avisos a ti'), findsOneWidget);
    expect(find.text('Por dónde'), findsOneWidget);
    expect(find.text('Notificación en el teléfono'), findsOneWidget);
    expect(estado.resumenCanales, 'Por notificación');
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Los avisos a ti por WhatsApp o SMS vienen con Plus en cualquiera de tus sanes.'),
        findsOneWidget);
    expect(find.text('Ver MiSan Plus'), findsOneWidget);
    expect(estado.canales[2], isFalse);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    estado.activarPlus('barrio');
    await tester.pump();
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(estado.canales[2], isTrue);
    expect(estado.resumenCanales, 'Por notificación y WhatsApp');
    await cerrar(tester);
  });

  testWidgets('Avisos a ti: «Ver MiSan Plus» abre /plus', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/como-te-avisamos');
    await tester.tap(find.text('SMS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver MiSan Plus'));
    await tester.pumpAndSettle();
    expect(find.text('Con Plus · RD\$199 al mes por san'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Perfil: grupos, filas de avisos y plan', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 3000));
    await abrir(tester, '/perfil');
    for (final String t in <String>[
      'Tu cuenta de cobro',
      'Tu plan',
      'Avisos',
      'Seguridad y privacidad',
      'La app',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('4 sanes · administras 3'), findsOneWidget);
    expect(find.text('A ti'), findsOneWidget);
    expect(find.text('Por notificación'), findsOneWidget);
    expect(find.text('A tu gente'), findsOneWidget);
    expect(find.text('Recordatorios activos en 1 de 3 sanes'), findsOneWidget);
    expect(find.text('Unirme con un código'), findsNothing);
    expect(find.text('Estado de cuenta'), findsNothing);
    expect(find.text('Acerca de'), findsNothing);
    expect(find.text(textoVersion), findsOneWidget);
    expect(find.text('Encontrarme por mi número'), findsOneWidget);
    expect(find.text('MiSan gratis'), findsOneWidget);
    estado.activarPlus('oficina');
    await tester.pump();
    expect(find.text('MiSan Plus'), findsOneWidget);
    expect(find.text('Activo en San de la oficina'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/plus: tres sanes con «Activar» y «Plus activo» al activar el del barrio',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    await abrir(tester, '/plus');
    expect(find.text('Gratis'), findsWidgets);
    expect(find.text('Avisos por notificación y correo'), findsOneWidget);
    expect(find.text('Traer y sacar Excel'), findsOneWidget);
    expect(find.text('Leer una lista en foto'), findsOneWidget);
    expect(find.text('Activar'), findsNWidgets(3));
    await tester.tap(find.descendant(
        of: find.widgetWithText(Fila, 'San del barrio'), matching: find.text('Activar')));
    await tester.pump();
    expect(estado.plusEn('barrio'), isTrue);
    expect(find.text('Plus activo'), findsOneWidget);
    expect(find.text('Activar'), findsNWidgets(2));
    await tester.pump(const Duration(seconds: 4));
    await demo(tester, 'Quitar Plus');
    await tester.pump();
    expect(estado.plus, isFalse);
    await cerrar(tester);
  });

  test('quitar Plus desmarca WhatsApp y SMS en los avisos a ti y en los recordatorios', () {
    final EstadoApp e = EstadoApp();
    e.activarPlus('oficina');
    e.ponerCanal(2, true);
    e.ponerCanalRecordatorio('oficina', 2, true);
    e.ponerCanalRecordatorio('contabilidad', 3, true);
    expect(e.resumenCanales, 'Por notificación y WhatsApp');
    e.desactivarPlus();
    expect(e.canales[2], isFalse);
    expect(e.canalesRecordatorioDe('oficina')[2], isFalse);
    expect(e.canalesRecordatorioDe('contabilidad')[3], isFalse);
    expect(e.canalesRecordatorioDe('oficina')[0], isTrue);
    expect(e.resumenCanales, 'Por notificación');
  });

  test('esPantallaConBanda', () {
    expect(esPantallaConBanda('/perfil'), isTrue);
    expect(esPantallaConBanda('/inicio'), isTrue);
    expect(esPantallaConBanda('/como-te-avisamos'), isFalse);
  });

  // ---------- 0.9.1: pasada de pulido ----------

  /// Seis veces el 0: el PIN equivocado de la maqueta.
  Future<void> pinMalo(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.tap(find.text('0').last);
      await tester.pump();
    }
  }

  testWidgets('/bloqueo: 5 intentos, el aviso dice cuántos quedan y al final pide un código',
      (WidgetTester tester) async {
    telefono(tester);
    estado.registro.via = 'Correo';
    addTearDown(estado.registro.reiniciar);
    await abrir(tester, '/bloqueo');
    expect(find.widgetWithText(TextButton, '¿Olvidaste tu PIN?'), findsOneWidget);
    await pinMalo(tester);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Ese PIN no es. Te quedan 4 intentos.'), findsOneWidget);
    // Con el primer error sigue el botón de texto.
    expect(find.widgetWithText(TextButton, '¿Olvidaste tu PIN?'), findsOneWidget);
    await pinMalo(tester);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Ese PIN no es. Te quedan 3 intentos.'), findsOneWidget);
    // Desde el segundo error, botón tonal.
    expect(find.widgetWithText(TextButton, '¿Olvidaste tu PIN?'), findsNothing);
    expect(find.widgetWithText(FilledButton, '¿Olvidaste tu PIN?'), findsOneWidget);
    await pinMalo(tester);
    await tester.pump(const Duration(milliseconds: 700));
    await pinMalo(tester);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Ese PIN no es. Te queda 1 intento.'), findsOneWidget);
    expect(tester.widget<TecladoPin>(find.byType(TecladoPin)).activo, isTrue);
    await pinMalo(tester);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Por seguridad, entra con un código que te llega a tu correo.'),
        findsOneWidget);
    expect(find.textContaining('SMS'), findsNothing);
    expect(tester.widget<TecladoPin>(find.byType(TecladoPin)).activo, isFalse);
    expect(find.widgetWithText(FilledButton, 'Recibir un código'), findsOneWidget);
    expect(find.text('¿Olvidaste tu PIN?'), findsNothing);
    await tester.tap(find.text('Recibir un código'));
    await tester.pumpAndSettle();
    // Lleva al código del correo y después a crear otro PIN.
    expect(find.textContaining('Escribe el código que te llegó a '), findsOneWidget);
    await escribirCodigo(tester);
    expect(find.text('Crea tu PIN de 6 dígitos'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('entrar: el mismo conteo de intentos y, al final, «Recibir un código»',
      (WidgetTester tester) async {
    telefono(tester);
    estado.registro.via = 'Google';
    addTearDown(estado.registro.reiniciar);
    await abrir(tester, '/entrar/pin');
    for (int i = 1; i <= 5; i++) {
      await pinMalo(tester);
      await tester.tap(find.text('Entrar'));
      await tester.pump();
      if (i == 1) expect(find.text('Ese PIN no es. Te quedan 4 intentos.'), findsOneWidget);
      if (i == 4) expect(find.text('Ese PIN no es. Te queda 1 intento.'), findsOneWidget);
    }
    expect(find.text('Por seguridad, entra otra vez con Google.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Recibir un código'), findsOneWidget);
    expect(tester.widget<TecladoPin>(find.byType(TecladoPin)).activo, isFalse);
    await cerrar(tester);
  });

  testWidgets('la campana se llama «Avisos» y dice cuántos hay sin leer', (WidgetTester tester) async {
    telefono(tester);
    final SemanticsHandle h = tester.ensureSemantics();
    await abrir(tester, '/inicio');
    expect(find.bySemanticsLabel(RegExp(r'^Avisos, \d+ sin leer$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Notificaciones')), findsNothing);
    await cerrar(tester);
    await abrir(tester, '/avisos');
    expect(find.text('Avisos'), findsOneWidget);
    await cerrar(tester);
    await abrir(tester, '/como-te-avisamos');
    expect(find.text('Avisos a ti'), findsOneWidget);
    await cerrar(tester);
    pantalla(tester, const Size(390, 3000));
    await abrir(tester, '/perfil');
    expect(find.text('A ti'), findsOneWidget);
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('cada pantalla tiene un solo «Volver» y ninguna dice «Atrás»',
      (WidgetTester tester) async {
    telefono(tester);
    final SemanticsHandle h = tester.ensureSemantics();
    for (final String ruta in rutas) {
      await abrir(tester, ruta);
      final Finder volver = find.bySemanticsLabel(RegExp('Volver'));
      expect(volver.evaluate().length, lessThanOrEqualTo(1), reason: '$ruta: más de un «Volver»');
      if (volver.evaluate().length == 1) {
        final String etiqueta = tester.getSemantics(volver).label;
        expect('Volver'.allMatches(etiqueta).length, 1, reason: '$ruta: «$etiqueta»');
      }
      expect(find.bySemanticsLabel(RegExp('Atrás')), findsNothing, reason: ruta);
      await cerrar(tester);
    }
    h.dispose();
  });

  testWidgets('/proximo: la organizadora no está en la lista, las fechas llevan el año',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 4200));
    await abrir(tester, '/proximo');
    expect(find.text('San de Contabilidad · termina el vie 27 ago 2027'), findsOneWidget);
    expect(find.text('MiSan lo manda solo 15 días antes · jue 12 ago 2027'), findsOneWidget);
    expect(find.text('MiSan lo manda solo un mes antes · mar 27 jul 2027'), findsOneWidget);
    expect(find.textContaining('termina el 27 ago 2027.'), findsOneWidget);
    await tester.tap(find.text('Enviar por WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Tú sigues con tus 4 números.'), findsOneWidget);
    expect(find.text('Yokasta Rodríguez'), findsNothing);
    await demo(tester, 'Simular respuestas');
    await tester.pumpAndSettle();
    expect(find.text('Sí 20 · Otra cantidad 2 · No 3 · Sin responder 2'), findsOneWidget);
    expect(find.text('Yokasta Rodríguez'), findsNothing);
    // 22 que siguen más ella: 23 personas, con los números de ella.
    expect(find.text('Crear el próximo san con 23 personas'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('Ninguna pantalla dibuja «Demo: …»: todo está en Perfil › Demostración',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 4200));
    estado.activarPlus('nuevo');
    for (final String ruta in <String>[
      '/invitar', '/importar', '/proximo', '/sanes', '/plus', '/inicio', '/armar', '/foto',
    ]) {
      await abrir(tester, ruta);
      if (ruta == '/proximo') {
        await tester.tap(find.text('Enviar por WhatsApp'));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Demo: '), findsNothing, reason: ruta);
      await tester.pump(const Duration(seconds: 4));
      await cerrar(tester);
    }
    // Perfil lleva la fila y la pantalla dice de qué se trata.
    await abrir(tester, '/perfil');
    expect(find.text('Demostración'), findsOneWidget);
    await tester.tap(find.text('Demostración'));
    await tester.pumpAndSettle();
    expect(find.text('Esto solo existe en la maqueta.'), findsOneWidget);
    expect(find.text('Pasar 23 días'), findsOneWidget);
    expect(find.text('Pasar 7 días más'), findsOneWidget);
    expect(find.text('Quitar Plus'), findsOneWidget);
    expect(find.text('Ninguna por ahora'), findsOneWidget);
    await cerrar(tester);
    // Las de una pantalla abierta aparecen en la lista, cada una con su línea.
    await abrir(tester, '/invitar');
    expect(find.text('Demo: ver cuando estén todos'), findsNothing);
    final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Ver cuando estén todos'), 80,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('Ver cuando estén todos'), findsOneWidget);
    expect(find.text('Muestra la lista como quedaría con todas las personas dentro.'),
        findsOneWidget);
    await cerrar(tester);
    // Ningún texto viejo queda en el código.
    final StringBuffer fuente = StringBuffer();
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) fuente.write(f.readAsStringSync());
    }
    final String todo = fuente.toString();
    expect(todo.contains("'Demo: "), isFalse);
    expect(todo.contains("'Simular respuesta'"), isFalse);
    expect(todo.contains("'Simular confirmación'"), isFalse);
    expect(todo.contains("'Así se ve cuando estén todos'"), isFalse);
    expect(todo.contains("'Volver a como está ahora'"), isFalse);
  });

  testWidgets('/importar sin Plus abre la hoja: «Ahora no» vuelve y «Activar Plus» se queda',
      (WidgetTester tester) async {
    telefono(tester);
    expect(estado.plus, isFalse);
    await abrir(tester, '/importar');
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.text('Esto es de MiSan Plus'), findsNothing);
    expect(accionesDemo.value.any((AccionDemo a) => a.id == 'ejemplo-excel'), isFalse);
    expect(find.text('Nuevo san'), findsOneWidget);
    await cerrar(tester);
    await abrir(tester, '/importar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activar Plus'));
    await tester.pumpAndSettle();
    expect(estado.plus, isTrue);
    expect(accionesDemo.value.any((AccionDemo a) => a.id == 'ejemplo-excel'), isTrue);
    await cerrar(tester);
  });

  testWidgets('Confirmar pagos: el resumen de arriba usa los pagos por revisar',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/validar');
    expect(find.text('San de la oficina · cuota del ${fechaConDia(oficina.fechaCuota)}'),
        findsOneWidget);
    expect(find.text('Te deben llegar RD\$18,000 en 9 pagos.'), findsOneWidget);
    expect(find.text('Sin comprobante'), findsOneWidget);
    expect(find.text('Por revisar'), findsNWidgets(2));
    await cerrar(tester);
  });

  testWidgets('Estado de cuenta: «Período» arranca en la primera cuota y se puede acercar',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/estado');
    expect(find.text('Pellizca o toca dos veces para acercar.'), findsOneWidget);
    expect(find.text('30 sep – 3 dic 2026'), findsOneWidget);
    expect(find.textContaining('15 jul'), findsNothing);
    final Finder hoja = find.byType(InteractiveViewer);
    final InteractiveViewer visor = tester.widget<InteractiveViewer>(hoja);
    final TransformationController ctl = visor.transformationController!;
    expect(ctl.value.getMaxScaleOnAxis(), 1.0);
    await tester.tapAt(tester.getCenter(hoja));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(tester.getCenter(hoja));
    await tester.pumpAndSettle();
    expect(ctl.value.getMaxScaleOnAxis(), closeTo(2.0, 0.01));
    await tester.tapAt(tester.getCenter(hoja));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(tester.getCenter(hoja));
    await tester.pumpAndSettle();
    expect(ctl.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
    await cerrar(tester);
  });

  testWidgets('Inicio: «Cobrar» nombra a los atrasados como Turnos', (WidgetTester tester) async {
    pantalla(tester, const Size(390, 2400));
    // Otras pruebas pudieron marcar a alguien «No llegó»: la frase sale del mismo conjunto
    // que «Al día» de Turnos (atrasados y «No llegó»), sea cual sea hoy.
    final List<CuotaMiembro> atrasados = estado.cuotasOficina
        .where((CuotaMiembro q) =>
            q.estado == EstadoCuota.atrasado || q.estado == EstadoCuota.noLlego)
        .toList();
    expect(atrasados, isNotEmpty);
    final String esperado = atrasados.length == 1
        ? 'San de la oficina · ${oficina.fechaCuota} · ${atrasados.first.miembro.corto} está atrasado'
        : 'San de la oficina · ${oficina.fechaCuota} · ${atrasados.first.miembro.corto} y ${atrasados.length - 1} más están atrasados';
    await abrir(tester, '/inicio');
    // «Para organizar» muestra 3 tareas; el resto está tras «Ver N más».
    final Finder verMas = find.textContaining(RegExp(r'^Ver \d+ más$'));
    if (verMas.evaluate().isNotEmpty) {
      await tester.ensureVisible(verMas);
      await tester.tap(verMas);
      await tester.pumpAndSettle();
    }
    expect(find.text(esperado), findsOneWidget);
    expect(find.textContaining('tiene una atrasada'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Contabilidad › Este mes: «Para ti, que se lo pasas a Junior M.»',
      (WidgetTester tester) async {
    pantalla(tester, const Size(390, 5000));
    await abrir(tester, '/san/contabilidad/mes');
    expect(find.textContaining('Para ti, que se lo pasas a Junior M. (RD\$'), findsOneWidget);
    expect(find.textContaining('Para Yokasta R., que se lo pasa'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Apariencia: sin punto de color y con la elegida marcada',
      (WidgetTester tester) async {
    telefono(tester);
    await abrir(tester, '/apariencia');
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Apariencia: el color y el modo se guardan y vuelven al abrir la app',
      (WidgetTester tester) async {
    final AlmacenEnMemoria telefonoFalso = AlmacenEnMemoria();
    addTearDown(() {
      apariencia.usarAlmacen(const AlmacenNulo());
      apariencia.elegirPaleta('flamboyan');
      apariencia.elegirModo(ThemeMode.system);
    });
    apariencia.usarAlmacen(telefonoFalso);
    telefono(tester);
    await abrir(tester, '/apariencia');
    await tester.scrollUntilVisible(find.text('Cayena'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Cayena'));
    await tester.pump();
    await tester.tap(find.text('Oscuro'));
    await tester.pump();
    expect(telefonoFalso.datos['misan.paleta'], 'cayena');
    expect(telefonoFalso.datos['misan.modo'], 'dark');
    await cerrar(tester);
    // «Cerrar y abrir la app»: la memoria se borra y lo guardado se lee al arrancar.
    apariencia.usarAlmacen(const AlmacenNulo());
    apariencia.elegirPaleta('flamboyan');
    apariencia.elegirModo(ThemeMode.system);
    expect(apariencia.paletaId, 'flamboyan');
    apariencia.usarAlmacen(telefonoFalso);
    expect(apariencia.paletaId, 'cayena');
    expect(apariencia.modo, ThemeMode.dark);
    await abrir(tester, '/estado');
    final ThemeData t = Theme.of(tester.element(find.byType(Scaffold).first));
    expect(t.extension<ColoresMiSan>()!.primario, paletaPorId('cayena').oscuro.primario);
    await cerrar(tester);
  });

  // ---------- 0.12: el san sin terminar se guarda solo ----------

  group('sin terminar', () {
    testWidgets('nace al escribir en /nuevo, dice «Se guarda solo» y sobrevive a cerrar y abrir',
        (WidgetTester tester) async {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      sinTerminar.usarAlmacen(alm);
      sinTerminar.borrar('cooperativa');
      pantalla(tester, const Size(390, 2400));
      await abrir(tester, '/nuevo');
      expect(find.text('Se guarda solo'), findsOneWidget);
      expect(sinTerminar.lista, isEmpty);
      await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
      await tester.pump();
      await tester.pump();
      expect(sinTerminar.lista.length, 1);
      expect(sinTerminar.lista.single.nombre, 'San de la cuadra');
      await cerrar(tester);
      final GestorSinTerminar otra = GestorSinTerminar()..usarAlmacen(alm);
      expect(otra.lista.single.nombre, 'San de la cuadra');
      expect(otra.lista.single.paso, 0);
    });

    testWidgets('«Seguir» vuelve al mismo paso y a los mismos datos', (WidgetTester tester) async {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      sinTerminar.usarAlmacen(alm);
      sinTerminar.borrar('cooperativa');
      pantalla(tester, const Size(390, 2400));
      await abrir(tester, '/nuevo');
      await tester.enterText(find.byType(TextField).first, 'San de la cuadra');
      await tester.pump();
      final Finder cuota = find.widgetWithText(TextField, 'Cuota en RD\$');
      await tester.enterText(cuota, '1500');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 3'), findsOneWidget);
      await cerrar(tester);
      // Se cierra y se abre la app: el estado se lee del almacén.
      sinTerminar.usarAlmacen(alm);
      await abrir(tester, '/sanes');
      expect(find.text('Sin terminar'), findsOneWidget);
      expect(find.text('San de la cuadra'), findsOneWidget);
      expect(find.text('Vas por el paso 2 de 3'), findsOneWidget);
      expect(find.text('Lo tocaste hoy · se borra el 2 ene'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('Paso 1 de 3'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'San de la cuadra');
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Cuota en RD\$')).controller!.text, '1500');
      await cerrar(tester);
    });

    testWidgets('abrir «Nuevo san» empieza uno en blanco aunque haya uno guardado', (WidgetTester tester) async {
      pantalla(tester, const Size(390, 2400));
      await abrir(tester, '/nuevo');
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '');
      await cerrar(tester);
    });

    testWidgets('Inicio trae un renglón por san sin terminar, primero', (WidgetTester tester) async {
      pantalla(tester, grande);
      await abrir(tester, '/inicio');
      expect(find.text('Terminar de armar'), findsOneWidget);
      expect(find.text('San de la cooperativa · faltan 5 números'), findsOneWidget);
      await tester.tap(find.text('Terminar de armar'));
      await tester.pumpAndSettle();
      expect(find.text('Armar el san'), findsOneWidget);
      expect(find.text('Quedan 5 de 100'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('Sanes: las dos líneas, «Borrar» y «Deshacer»', (WidgetTester tester) async {
      pantalla(tester, grande);
      await abrir(tester, '/sanes');
      expect(find.text('Sin terminar'), findsOneWidget);
      expect(find.text('San de la cooperativa'), findsOneWidget);
      expect(find.text('Faltan 5 números por repartir · hay 3 personas sin fecha · falta 1 teléfono'),
          findsOneWidget);
      expect(find.text('Lo tocaste hace 5 días · se borra el 28 dic'), findsOneWidget);
      await tester.tap(find.text('Borrar'));
      await tester.pump();
      expect(find.text('Borré “San de la cooperativa”'), findsOneWidget);
      expect(find.text('Sin terminar'), findsNothing);
      expect(sinTerminar.lista, isEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Deshacer'));
      await tester.pump();
      expect(find.text('Sin terminar'), findsOneWidget);
      expect(sinTerminar.de('cooperativa'), isNotNull);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('al salir de /armar sin pop avisa «Quedó guardado»', (WidgetTester tester) async {
      pantalla(tester, grande);
      await abrir(tester, '/armar');
      expect(find.text('Se guarda solo'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('Quedó guardado. Lo sigues cuando quieras.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await cerrar(tester);
    });

    testWidgets('lo que se hace en /armar se guarda solo y se sigue donde iba', (WidgetTester tester) async {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      sinTerminar.usarAlmacen(alm);
      pantalla(tester, grande);
      await abrir(tester, '/armar');
      await tester.tap(find.text('Acomodar a los que faltan (3)'));
      await tester.pump();
      final String? clave = sinTerminar.de('cooperativa')!.clave;
      expect(clave, isNotNull);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
      estado.limpiarArmados();
      sinTerminar.usarAlmacen(alm);
      await abrir(tester, '/armar');
      expect(find.text('Sin turno todavía (3)'), findsNothing);
      expect(find.text('Los que no pidieron turno se sortearon · clave $clave'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('los botones de demostración: 23 días avisan en Avisos y 7 más borran', (WidgetTester tester) async {
      pantalla(tester, grande);
      await abrir(tester, '/sanes');
      await demo(tester, 'Pasar 23 días');
      await tester.pump();
      expect(sinTerminar.avisos.length, 1);
      await demo(tester, 'Pasar 7 días más');
      await tester.pump();
      expect(sinTerminar.lista, isEmpty);
      expect(find.text('Sin terminar'), findsNothing);
      await cerrar(tester);
      await abrir(tester, '/avisos');
      expect(find.text('Se borró “San de la cooperativa” porque llevaba 30 días sin terminar.'), findsOneWidget);
      expect(find.textContaining('se borra en 7 días'), findsOneWidget);
      await cerrar(tester);
    });
  });
}
