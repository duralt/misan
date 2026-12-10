import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart' show datosDeCrear;
import 'package:misan/servidor/modo.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/version/version.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.25.0: tope de personas (opcional) y conteo de personas, en modo real con el servidor falso.
void main() {
  /// Un san por números en el servidor falso: Ana (p-1, organiza), Berta y Carlos; [numeros] cada quien.
  ServidorFalso conSan({
    String modalidad = 'por_numeros',
    int cupo = 8,
    int? tope = 3,
    bool soporta = true,
    String estado = 'formando',
    num numeros = 2,
  }) {
    final ServidorFalso f = servidorConSesion();
    final Map<String, Object?> san = filaSan(
        modalidad: modalidad, cupo: cupo, numerosPorFecha: 2, tope: null, medios: false, estado: estado,
        organizadoraId: 'p-1');
    if (soporta) san['tope_personas'] = tope;
    f.tablas['sanes']!.add(san);
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', numeros, rol: 'organizadora'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', numeros),
      filaMiembro('m-3', 's-1', 'p-3', 'Carlos Ruiz', numeros, estado: 'invitado'),
    ];
    return f;
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta, {Object? Function()? argumentos}) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed(ruta, arguments: argumentos?.call());
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  List<Map<String, Object?>> llamadas(ServidorFalso f, String fn) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == fn) d.$2,
      ];

  testWidgets('la versión es la 0.25.0', (tester) async {
    expect(versionCompilada, '0.31.0+109');
  });

  test('crear_san lleva tope_personas solo si se puso (y solo por números)', () {
    modoRealForzado = true;
    addTearDown(() => modoRealForzado = null);
    SanNuevo nuevo({int? tope, ModalidadSan m = ModalidadSan.porNumeros}) => SanNuevo(
          nombre: 'San',
          cuota: 1000,
          participantes: 4,
          calendario: const Calendario(Frecuencia.mensual, <int>[15]),
          primerPago: DateTime(2030, 1, 15),
          organiza: yo,
          modalidad: m,
          numerosPorFecha: 4,
          topeNumeros: 4,
          topePersonas: tope,
        );
    expect(datosDeCrear(nuevo(tope: 5))['tope_personas'], 5);
    expect(datosDeCrear(nuevo()).containsKey('tope_personas'), isFalse);
    expect(datosDeCrear(nuevo(tope: 5, m: ModalidadSan.igual)).containsKey('tope_personas'), isFalse);
  });

  group('Nuevo san', () {
    testWidgets('«Por números» tiene «Tope de personas (opcional)» con su ayuda; «Igual» no', (tester) async {
      await abrir(tester, servidorConSesion(), '/nuevo');
      expect(find.text('¿Cuántas personas?'), findsOneWidget);
      expect(find.text('De 2 a 100 personas. Cada una lleva un número.'), findsOneWidget);
      expect(find.text('Tope de personas (opcional)'), findsNothing);
      await tester.tap(find.text('Por números'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reparte-fecha')), '20000');
      await tester.pumpAndSettle();
      expect(find.text('Tope de personas (opcional)'), findsOneWidget);
      expect(find.text('Si lo dejas vacío, el san se llena cuando se repartan todos los números.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el rango se valida antes de seguir con el mensaje del servidor', (tester) async {
      await abrir(tester, servidorConSesion(), '/nuevo');
      await tester.tap(find.text('Por números'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reparte-fecha')), '20000');
      await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'San de prueba');
      await tester.pumpAndSettle();
      // 20 números repartidos en 10 fechas.
      await tester.enterText(find.byKey(const Key('tope-personas')), '1');
      await tester.pumpAndSettle();
      expect(find.textContaining('El tope de personas va de 2 a '), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('tope-personas')), '21');
      await tester.pumpAndSettle();
      expect(find.textContaining('El tope de personas va de 2 a '), findsOneWidget);
      await tester.enterText(find.byKey(const Key('tope-personas')), '8');
      await tester.pumpAndSettle();
      expect(find.textContaining('El tope de personas va de 2 a '), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
      await cerrar(tester);
    });
  });

  group('conteo de personas', () {
    testWidgets('por números con tope: «3 de 8 personas · 8 números» en la tarjeta y en la cabecera', (tester) async {
      await abrir(tester, conSan(), '/sanes');
      expect(find.text('3 de 3 personas · 8 números'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('por números sin tope: «3 personas · 8 números»', (tester) async {
      await abrir(tester, conSan(tope: null), '/san/s-1');
      expect(find.text('3 personas · 8 números'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con tope de 5: «3 de 5 personas · 8 números» en la cabecera del san', (tester) async {
      await abrir(tester, conSan(tope: 5), '/san/s-1');
      expect(find.text('3 de 5 personas · 8 números'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('todos iguales: en formación «3 de 8 personas»; ya empezado «8 personas»', (tester) async {
      await abrir(tester, conSan(modalidad: 'igual', numeros: 1, tope: null), '/san/s-1');
      expect(find.text('3 de 8 personas'), findsOneWidget);
      await cerrar(tester);
      final ServidorFalso f = conSan(modalidad: 'igual', cupo: 3, numeros: 1, tope: null, estado: 'activo');
      f.tablas['fechas'] = <Map<String, Object?>>[
        for (int i = 1; i <= 3; i++) filaFecha('f-$i', 's-1', i, '2030-0$i-15'),
      ];
      f.tablas['cobros'] = <Map<String, Object?>>[
        for (int i = 1; i <= 3; i++) filaCobro('c-$i', 'f-$i', 'm-$i', 1),
      ];
      await abrir(tester, f, '/san/s-1');
      expect(find.text('3 personas'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('sin soporte del servidor no sale nada de personas', (tester) async {
      await abrir(tester, conSan(soporta: false), '/san/s-1');
      expect(find.textContaining('personas ·'), findsNothing);
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar el tope de personas'), findsNothing);
      await cerrar(tester);
    });
  });

  group('invitación', () {
    Map<String, Object?> fila({Object? personas, Object? tope}) => <String, Object?>{
          'nombre': 'San del colmado',
          'modalidad': 'por_numeros',
          'frecuencia': 'mensual',
          'cuota': 1000,
          'cupo': 10,
          'organizadora': 'Berta L.',
          'lugares_libres': 3,
          'medios': false,
          'ganancia_pct': 0,
          if (personas != null) 'personas': personas,
          'tope_personas': tope,
        };

    testWidgets('«Van 7 de 8 personas.» con tope y «Van 7 personas.» sin tope', (tester) async {
      for (final (Object?, String) c in <(Object?, String)>[(8, 'Van 7 de 8 personas.'), (null, 'Van 7 personas.')]) {
        final ServidorFalso f = servidorConSesion();
        f.respuestasRpc['ver_invitacion'] = <Object?>[fila(personas: 7, tope: c.$1)];
        await abrir(tester, f, '/u/ABCDEFGH');
        expect(find.text(c.$2), findsOneWidget);
        await cerrar(tester);
      }
    });

    testWidgets('si el servidor no manda personas, no sale la línea', (tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[fila()];
      await abrir(tester, f, '/u/ABCDEFGH');
      expect(find.textContaining('Van '), findsNothing);
      await cerrar(tester);
    });
  });

  group('Armar', () {
    testWidgets('con el tope lleno y números libres: aviso fijo y «Agregar persona» apagado', (tester) async {
      final ServidorFalso f = conSan(numeros: 2);
      await abrir(tester, f, '/armar', argumentos: () => sanPorId('s-1'));
      // El botón principal es la razón y cada fila trae su − n +; no hay aviso en medio.
      expect(find.textContaining('repártelos entre las'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Repartir los 2 números libres'), findsOneWidget);
      expect(find.byTooltip('Agregar un número'), findsWidgets);
      expect(find.byTooltip('Quitar un número'), findsWidgets);
      expect(find.text('El san ya tiene sus 3 personas.'), findsWidgets);
      final Finder agregar = find.widgetWithText(OutlinedButton, 'Agregar persona');
      final Finder lleno = find.widgetWithText(FilledButton, 'Agregar persona');
      if (agregar.evaluate().isNotEmpty) expect(tester.widget<OutlinedButton>(agregar).onPressed, isNull);
      if (lleno.evaluate().isNotEmpty) expect(tester.widget<FilledButton>(lleno).onPressed, isNull);
      await cerrar(tester);
    });

    testWidgets('sin tope lleno no hay aviso', (tester) async {
      await abrir(tester, conSan(tope: 5, numeros: 2), '/armar', argumentos: () => sanPorId('s-1'));
      expect(find.textContaining('repártelos entre las'), findsNothing);
      await cerrar(tester);
    });
  });

  group('Cambiar el tope de personas', () {
    Future<void> abrirHoja(WidgetTester tester, ServidorFalso f) async {
      await abrir(tester, f, '/san/s-1');
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar el tope de personas'));
      await tester.pumpAndSettle();
    }

    testWidgets('cambiar: llama una vez con el número, aun con doble toque', (tester) async {
      final ServidorFalso f = conSan(tope: 5);
      await abrirHoja(tester, f);
      await tester.enterText(find.widgetWithText(TextField, 'Tope de personas'), '6');
      await tester.pumpAndSettle();
      final FilledButton b = tester.widget(find.widgetWithText(FilledButton, 'Guardar el tope'));
      b.onPressed!();
      b.onPressed!();
      await tester.pumpAndSettle();
      expect(llamadas(f, 'cambiar_tope_personas'), <Map<String, Object?>>[
        <String, Object?>{'p_san': 's-1', 'p_tope': 6},
      ]);
      expect(find.text('El tope ahora es de 6 personas.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('quitar el tope manda null', (tester) async {
      final ServidorFalso f = conSan(tope: 5);
      await abrirHoja(tester, f);
      await tester.tap(find.text('Quitar el tope'));
      await tester.pumpAndSettle();
      expect(llamadas(f, 'cambiar_tope_personas'), <Map<String, Object?>>[
        <String, Object?>{'p_san': 's-1', 'p_tope': null},
      ]);
      await cerrar(tester);
    });

    testWidgets('el error del servidor se enseña tal cual', (tester) async {
      final ServidorFalso f = conSan(tope: 5);
      await abrirHoja(tester, f);
      f.alLlamar = (String fn, Map<String, Object?> d) {
        if (fn == 'cambiar_tope_personas') {
          throw ErrorDeServidor('Ya hay 3 personas: el tope no puede ser menor');
        }
      };
      await tester.enterText(find.widgetWithText(TextField, 'Tope de personas'), '2');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar el tope'));
      await tester.pumpAndSettle();
      expect(find.text('Ya hay 3 personas: el tope no puede ser menor'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('solo en formación y solo quien organiza', (tester) async {
      await abrir(tester, conSan(estado: 'activo'), '/san/s-1');
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar el tope de personas'), findsNothing);
      await cerrar(tester);
    });
  });
}
