import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/demostracion.dart';
import 'package:misan/pantallas/comprobar.dart';
import 'package:misan/pantallas/dividir.dart';
import 'package:misan/sin_terminar.dart' show armadoAJson, armadoDeJson;

/// 0.15.8: cada persona cobra en una sola fecha («partir» ya no existe), «Para que cuadre» y
/// «Cómo se comprueba».
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El estado se crea la primera vez que se toca: que sea con los roles normales.
    estado.reiniciarCanalesRecordatorio();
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
    rolesDePrueba = null;
    estado.limpiarArmados();
    estado.limpiarDivisiones();
    estado.reiniciarCanalesRecordatorio();
  });

  Future<void> abrir(WidgetTester tester, String ruta, {double alto = 3000}) async {
    tester.view.physicalSize = Size(390, alto);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Miembro m(String nombre) => miembroImportado(nombre, '809-555-0100');

  /// Un armado a mano: (nombre, números, fecha, pidió, eligió).
  Armado armar(
    List<(String, int, int?, bool, bool)> filas, {
    required List<DateTime> fechas,
    required int porFecha,
    int escala = 1,
  }) =>
      Armado(
        fechas: fechas,
        personas: <PersonaArmada>[
          for (int i = 0; i < filas.length; i++) PersonaArmada('p${i + 1}', m(filas[i].$1)),
        ],
        puestos: <Puesto>[
          for (int i = 0; i < filas.length; i++)
            Puesto('p${i + 1}', filas[i].$2, filas[i].$3, filas[i].$4, filas[i].$5),
        ],
        cupo: fechas.length * porFecha,
        porFecha: porFecha,
        tope: porFecha,
        cuota: 1000,
        escala: escala,
      );

  final List<DateTime> tres = <DateTime>[
    DateTime(2027, 2, 28),
    DateTime(2027, 4, 12),
    DateTime(2027, 4, 28),
  ];
  String f(int i) => fechaCorta(tres[i]);

  group('cada persona cobra en una sola fecha', () {
    test('el texto «Partir» ya no existe en lib/', () {
      for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final String fuente = e.readAsStringSync();
        expect(fuente.contains('Partir'), isFalse, reason: e.path);
        expect(fuente.contains('partirEn'), isFalse, reason: e.path);
      }
    });

    test('«acomodar» mueve a quien no pidió turno para abrir sitio y no parte a nadie', () {
      // A (6) en la fecha 1 y C (3) en la 2, sin pedir: B (8) solo cabe si alguno se mueve.
      final Armado a = armar(<(String, int, int?, bool, bool)>[
        ('Ana Prueba', 6, 0, false, false),
        ('Beto Prueba', 8, null, false, false),
        ('Carla Prueba', 3, 1, false, false),
      ], fechas: tres.sublist(0, 2), porFecha: 10);
      final ResultadoAcomodo r = a.acomodar(semilla: 'MOVE-0001');
      expect(r.sinLugar, isEmpty);
      expect(r.movidos, isNotEmpty);
      expect(r.armado.fechaDe('p2'), isNotNull);
      for (final PersonaArmada p in r.armado.personas) {
        expect(r.armado.puestos.where((Puesto x) => x.personaId == p.id).length, 1, reason: p.nombre);
      }
      expect(r.armado.personasPartidas, isEmpty);
      for (int i = 0; i < 2; i++) {
        expect(r.armado.ocupadosEn(i), lessThanOrEqualTo(10));
      }
    });

    test('«acomodar» no mueve a quien pidió turno ni a quien eligió', () {
      final Armado a = armar(<(String, int, int?, bool, bool)>[
        ('Ana Prueba', 6, 0, true, false),
        ('Beto Prueba', 8, null, false, false),
        ('Carla Prueba', 3, 1, false, true),
      ], fechas: tres.sublist(0, 2), porFecha: 10);
      final ResultadoAcomodo r = a.acomodar(semilla: 'MOVE-0002');
      expect(r.movidos, isEmpty);
      expect(r.sinLugar.single.nombre, 'Beto Prueba');
      expect(r.armado.fechaDe('p1'), 0);
      expect(r.armado.fechaDe('p3'), 1);
      expect(r.armado.fechaDe('p2'), isNull);
      expect(r.armado.notaSinFecha('p2'), 'No cabe completo');
    });

    test('el tope por fecha: nadie lleva más de lo que se cobra en una fecha', () {
      final Armado a = armar(<(String, int, int?, bool, bool)>[('Ana Prueba', 5, 0, false, false)],
          fechas: tres, porFecha: 10);
      expect(() => a.cambiarPuesto(0, numeros: 11, fecha: 0), throwsArgumentError);
      expect(textoTopePorFecha(10, 1),
          'Una persona no puede llevar más números de los que se cobran en una fecha (10).');
      expect(textoTopePorFecha(20, 2),
          'Una persona no puede llevar más números de los que se cobran en una fecha (10).');
    });

    test('el cambio más pequeño: una sola persona que pidió turno', () {
      final Armado a = armar(<(String, int, int?, bool, bool)>[
        ('Wanda Prueba', 3, 0, true, false),
        ('Ana Prueba', 5, 0, false, true),
        ('Pedro Prueba', 7, 1, false, true),
        ('Massiel Prueba', 10, 2, false, true),
        ('Raul Prueba', 5, null, false, false),
      ], fechas: tres, porFecha: 10);
      final CambioPropuesto? c = a.cambioMasPequeno('p5');
      expect(c, isNotNull);
      expect(c!.quien, 'p1');
      expect(c.desde, 0);
      expect(c.hasta, 1);
      expect(c.fechaParaQuien, 0);
      final Armado hecho = a.aplicarCambio(c);
      expect(hecho.fechaDe('p5'), 0);
      expect(hecho.fechaDe('p1'), 1);
      expect(hecho.marcas['p1'], Armado.marcaCambiado);
      expect(hecho.sinMarca('p1').marcas, isEmpty);
      expect(a.cantidadesQueCaben('p5'), <int>[3, 2, 1]);
    });

    test('sin un cambio de una persona, no hay propuesta', () {
      final Armado a = armar(<(String, int, int?, bool, bool)>[
        ('Fijo Uno', 3, 0, true, false),
        ('Fijo Dos', 3, 1, true, false),
        ('Raul Prueba', 3, null, false, false),
      ], fechas: tres.sublist(0, 2), porFecha: 5);
      expect(a.cambioMasPequeno('p3'), isNull);
      expect(a.cantidadesQueCaben('p3'), <int>[2, 1]);
      expect(a.lineaPuestosLibres, 'Quedan 2 puestos el ${f(0)} y 2 el ${f(1)}.');
    });

    test('«SanNuevo» exige medio número o enteros en lo que lleva cada persona', () {
      SanNuevo con(int tope) => SanNuevo(
            nombre: 'San de prueba',
            cuota: 1000,
            participantes: 10,
            calendario: calendarioDeFrecuencia('mensual'),
            primerPago: DateTime(2027, 1, 12),
            organiza: Gente.yokasta,
            modalidad: ModalidadSan.porNumeros,
            topeNumeros: tope,
            numerosPorFecha: 20,
            medios: true,
          );
      expect(() => con(3), throwsArgumentError);
      expect(con(4).topeNumeros, 4);
      expect(con(1).topeNumeros, 1);
    });
  });

  group('Excel y san guardado', () {
    test('quien aparece en dos fechas se marca y no se junta', () {
      final List<FilaImportada> filas = <FilaImportada>[
        const FilaImportada(
            nombre: 'Ana Prueba', telefono: '809-555-0101', numeros: 2, fechaTexto: '12/01/2027'),
        const FilaImportada(
            nombre: 'Beto Prueba', telefono: '809-555-0102', numeros: 2, fechaTexto: '12/01/2027'),
        const FilaImportada(
            nombre: 'Ana Prueba', telefono: '809-555-0101', numeros: 2, fechaTexto: '12/02/2027'),
        const FilaImportada(
            nombre: 'Carla Prueba', telefono: '809-555-0103', numeros: 1, fechaTexto: '12/02/2027'),
        const FilaImportada(
            nombre: 'Carla Prueba', telefono: '809-555-0103', numeros: 1, fechaTexto: '12/02/2027'),
      ];
      // Ana está en dos fechas (filas 0 y 2); Carla repite en la misma fecha: no cuenta.
      expect(filasEnDosFechas(filas), <int>{0, 2});
      expect(filas.length, 5);
    });

    test('un san guardado con alguien en dos fechas abre con esa persona en «Sin turno todavía»', () {
      final Armado cortado = Armado(
        fechas: <DateTime>[for (int i = 0; i < 10; i++) DateTime(2027, 1 + i, 12)],
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba')),
          PersonaArmada('p2', m('Beto Prueba')),
        ],
        puestos: const <Puesto>[Puesto('p1', 5, 0), Puesto('p1', 5, 1), Puesto('p2', 90)],
        cupo: 100,
        porFecha: 10,
        tope: 100,
        cuota: 1000,
      );
      expect(cortado.personasPartidas.single.id, 'p1');
      expect(cortado.cuadra, isFalse);
      final San guardado = sanArmado(contabilidad, cortado);
      expect(guardado.personasEnDosFechas.single.nombre, 'Ana Prueba');
      final Armado abierto = armadoInicial(guardado);
      expect(abierto.personasPartidas, isEmpty);
      expect(abierto.fechaDe('p1'), isNull);
      expect(abierto.numerosDe('p1'), 10);
      expect(abierto.notaSinFecha('p1'), textoUnaFecha);
      expect(textoUnaFecha, 'Cada persona cobra en una sola fecha.');
    });

    test('un san sin terminar viejo con alguien en dos fechas se abre sin romperse', () {
      final Armado cortado = Armado(
        fechas: tres,
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba')),
          PersonaArmada('p2', m('Beto Prueba')),
        ],
        puestos: const <Puesto>[Puesto('p1', 3, 0), Puesto('p1', 2, 1), Puesto('p2', 4, 2)],
        cupo: 30,
        porFecha: 10,
        tope: 10,
        cuota: 1000,
      );
      final Map<String, Object?> guardado =
          jsonDecode(jsonEncode(armadoAJson(cortado))) as Map<String, Object?>;
      final Armado abierto = armadoDeJson(guardado);
      expect(abierto.personasPartidas, isEmpty);
      expect(abierto.fechaDe('p1'), isNull);
      expect(abierto.numerosDe('p1'), 5);
      expect(abierto.fechaDe('p2'), 2);
      expect(abierto.notaSinFecha('p1'), 'Cada persona cobra en una sola fecha.');
      // Y la marca sobrevive a guardar y abrir otra vez.
      final Armado otra = armadoDeJson(jsonDecode(jsonEncode(armadoAJson(abierto))) as Map<String, Object?>);
      expect(otra.notaSinFecha('p1'), 'Cada persona cobra en una sola fecha.');
    });

    testWidgets('abrir ese san en /armar muestra la nota en la fila de esa persona',
        (WidgetTester tester) async {
      final Armado cortado = Armado(
        fechas: <DateTime>[for (int i = 0; i < 10; i++) DateTime(2027, 1 + i, 12)],
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba')),
          PersonaArmada('p2', m('Beto Prueba')),
        ],
        puestos: const <Puesto>[Puesto('p1', 5, 0), Puesto('p1', 5, 1), Puesto('p2', 90)],
        cupo: 100,
        porFecha: 10,
        tope: 100,
        cuota: 1000,
      );
      await abrir(tester, '/inicio');
      tester.state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed('/armar', arguments: sanArmado(contabilidad, cortado));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Cada persona cobra en una sola fecha.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });

  group('«Para que cuadre»', () {
    void preparar() {
      estado.guardarArmado(
        'cooperativa',
        armar(<(String, int, int?, bool, bool)>[
          ('Wanda Prueba', 3, 0, true, false),
          ('Ana Prueba', 5, 0, false, true),
          ('Pedro Prueba', 7, 1, false, true),
          ('Massiel Prueba', 10, 2, false, true),
          ('Raul Prueba', 5, null, false, false),
        ], fechas: tres, porFecha: 10),
      );
    }

    testWidgets('abre con sus líneas y ofrece las tres salidas', (WidgetTester tester) async {
      preparar();
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a quien falta'));
      expect(find.text('Para que cuadre'), findsOneWidget);
      expect(find.text('A Raul P. no le caben sus 5 números juntos.'), findsOneWidget);
      expect(find.text('Quedan 2 puestos el ${f(0)} y 3 el ${f(1)}.'), findsOneWidget);
      expect(find.text('Mover a alguien que pidió turno'), findsOneWidget);
      expect(find.text('Si Wanda P. pasa del ${f(0)} al ${f(1)}, Raul P. cabe completo el ${f(0)}.'),
          findsOneWidget);
      expect(find.text('Hacer el cambio'), findsOneWidget);
      expect(find.text('Cambiar los números de Raul P.'), findsOneWidget);
      expect(find.text('Caben 3, 2 o 1.'), findsOneWidget);
      expect(find.text('Dejar esos puestos abiertos'), findsOneWidget);
      expect(find.text('Ahora no'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('«Hacer el cambio» mueve a una persona, la marca y Raul J. cabe completo',
        (WidgetTester tester) async {
      preparar();
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a quien falta'));
      await tocar(tester, find.text('Hacer el cambio'));
      expect(find.text('Para que cuadre'), findsNothing);
      expect(find.textContaining('Sin turno todavía'), findsNothing);
      expect(find.text('Turno cambiado · avísale'), findsOneWidget);
      await tocar(tester, find.text('Ya le avisé'));
      expect(find.text('Turno cambiado · avísale'), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('«Cambiar los números» abre a esa persona', (WidgetTester tester) async {
      preparar();
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a quien falta'));
      await tocar(tester, find.text('Cambiar los números de Raul P.'));
      expect(find.text('Para que cuadre'), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('«Dejar esos puestos abiertos» deja a la persona sin fecha y los puestos a la vista',
        (WidgetTester tester) async {
      preparar();
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a quien falta'));
      await tocar(tester, find.text('Dejar esos puestos abiertos'));
      expect(find.text('Para que cuadre'), findsNothing);
      expect(find.text('Sin turno todavía (1)'), findsOneWidget);
      expect(find.text('No cabe completo'), findsOneWidget);
      expect(find.text('Agregar persona'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('sin un cambio de una persona, esa salida no aparece', (WidgetTester tester) async {
      estado.guardarArmado(
        'cooperativa',
        armar(<(String, int, int?, bool, bool)>[
          ('Fijo Uno', 3, 0, true, false),
          ('Fijo Dos', 3, 1, true, false),
          ('Raul Prueba', 3, null, false, false),
        ], fechas: tres.sublist(0, 2), porFecha: 5),
      );
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a quien falta'));
      expect(find.text('A Raul P. no le caben sus 3 números juntos.'), findsOneWidget);
      expect(find.text('Mover a alguien que pidió turno'), findsNothing);
      expect(find.text('Hacer el cambio'), findsNothing);
      expect(find.text('Caben 2 o 1.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });
  });

  group('«Cómo se comprueba»', () {
    Armado conSorteo() => armar(<(String, int, int?, bool, bool)>[
          ('Ana Prueba', 5, 0, true, false),
          ('Beto Prueba', 5, null, false, false),
          ('Carla Prueba', 5, null, false, false),
          ('Dina Prueba', 5, null, false, false),
        ], fechas: tres.sublist(0, 2), porFecha: 10);

    testWidgets('la hoja trae la clave, la frase, las cifras y «Repetir el sorteo» da «Sale igual»',
        (WidgetTester tester) async {
      estado.guardarArmado('cooperativa', conSorteo());
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a los que faltan (3)'));
      final String clave = estado.claveDeArmado('cooperativa')!;
      expect(find.textContaining(clave), findsOneWidget);
      await tocar(tester, find.text('Cómo se comprueba'));
      expect(find.text('Clave del sorteo'), findsOneWidget);
      expect(find.textContaining(clave), findsNWidgets(2));
      expect(
          find.text(
              'Con esta clave y la misma lista, el sorteo siempre sale igual. Nadie puede cambiarlo sin que se note.'),
          findsOneWidget);
      expect(find.text('Se sortearon 3 personas · 1 pidió su turno y no entró al sorteo.'),
          findsOneWidget);
      await tocar(tester, find.text('Copiar'));
      expect(find.text('Clave copiada'), findsOneWidget);
      await tocar(tester, find.text('Repetir el sorteo'));
      expect(find.text('Sale igual: 3 de 3 personas en la misma fecha.'), findsOneWidget);
      await tocar(tester, find.text('Entendido'));
      expect(find.text('Clave del sorteo'), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('tocar la clave de la línea la copia', (WidgetTester tester) async {
      estado.guardarArmado('cooperativa', conSorteo());
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Acomodar a los que faltan (3)'));
      final String clave = estado.claveDeArmado('cooperativa')!;
      await tocar(tester, find.textContaining('Los que no pidieron turno se sortearon · clave $clave'));
      expect(find.text('Clave copiada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    test('«Repetir el sorteo» dice «Ya no sale igual» si después se movió a alguien a mano', () {
      final Armado antes = conSorteo();
      const String clave = 'TEST-0001';
      final Armado tras = antes.acomodar(semilla: clave).armado;
      Map<String, int?> pantalla(Armado a) =>
          <String, int?>{for (final PersonaArmada p in a.personas) p.miembro.nombre: a.fechaDe(p.id)};
      final RepeticionSorteo igual = repetirSorteo(antes, clave, pantalla(tras));
      expect(igual.saleIgual, isTrue);
      expect(igual.texto, 'Sale igual: 3 de 3 personas en la misma fecha.');
      // Se mueve a Carla a la otra fecha, a mano.
      final int i = tras.puestos.indexWhere((Puesto p) => p.personaId == 'p3');
      final int otra = tras.puestos[i].fecha == 0 ? 1 : 0;
      final Armado movido = tras.cambiarPuesto(i, numeros: 5, fecha: otra);
      final RepeticionSorteo distinto = repetirSorteo(antes, clave, pantalla(movido));
      expect(distinto.saleIgual, isFalse);
      expect(distinto.texto, 'Ya no sale igual: después del sorteo se movió a 1 persona a mano.');
      expect(distinto.movidos, <String>['Carla P.']);
    });

    testWidgets('quien solo participa abre la hoja, ve la clave y repite el sorteo',
        (WidgetTester tester) async {
      rolesDePrueba = <String, Rol>{for (final San s in sanesTodos) s.id: Rol.participas};
      await abrir(tester, '/san/oficina', alto: 4000);
      await tocar(tester, find.text('Orden por sorteo en la app'));
      expect(find.text('Cómo se comprueba'), findsOneWidget);
      expect(find.text('KLK6-PSJY'), findsOneWidget);
      expect(find.text('Repetir el sorteo'), findsOneWidget);
      await tocar(tester, find.text('Repetir el sorteo'));
      expect(find.text('Sale igual: 10 de 10 personas en la misma fecha.'), findsOneWidget);
      expect(find.text('Cambiar turnos'), findsNothing);
      await cerrar(tester);
    });
  });

  test('en cada san de la demostración con clave, repetir el sorteo sale igual', () {
    for (final San san in <San>[oficina, contabilidad]) {
      final String clave = san.clave!;
      expect(san.orden, OrdenSan.sorteo);
      final RepeticionSorteo r;
      if (san.porNumeros) {
        final SorteoGuardado g = estado.sorteoDe(san.id)!;
        expect(g.clave, clave);
        r = repetirSorteo(g.antes, clave, <String, int?>{
          for (int f = 0; f < san.cobros.length; f++)
            for (final Cobro c in san.cobros[f]) c.miembro.nombre: f,
        });
        expect(r.total, san.participaciones.length, reason: san.id);
      } else {
        r = repetirOrdenDeTurnos(san, clave);
      }
      expect(r.saleIgual, isTrue, reason: san.id);
    }
  });

  group('demostración de dividir', () {
    Future<void> tocarDemo(WidgetTester tester, String titulo) async {
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (BuildContext _) => const PantallaDemostracion()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.scrollUntilVisible(find.text(titulo), 80, scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text(titulo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
    }

    testWidgets('«Ver la invitación que recibe la otra persona» abre lo que ve esa persona',
        (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      await tocarDemo(tester, 'Ver la invitación que recibe la otra persona');
      expect(find.byType(PantallaDivisionInvitada), findsOneWidget);
      expect(find.text('Aceptar'), findsOneWidget);
      expect(find.text('No aceptar'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con el san ya andando se crea una solicitud y se abre su estado',
        (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      await tocarDemo(tester, 'Pedir dividir con el san ya andando');
      expect(estado.divisiones.where((DivisionDeNumero d) => d.contexto.empezo), hasLength(1));
      expect(find.byType(PantallaDivision), findsOneWidget);
      await cerrar(tester);
    });
  });
}
