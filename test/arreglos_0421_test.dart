import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/arranque_real.dart';
import 'package:misan/pantallas/real/mi_fecha_real.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.42.1: «cabía 1», la entrada «Tu fecha de cobro» en el san que se arma y el texto de cómo volver.
void main() {
  // Con las letras de verdad: hay pruebas de que algo cabe en un renglón a 390 px.
  setUpAll(() async {
    Future<void> cargar(String familia, List<String> archivos) async {
      final FontLoader l = FontLoader(familia);
      for (final String a in archivos) {
        l.addFont(Future<ByteData>.value(ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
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

  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta) async {
    prepararReal(f);
    // Alto de sobra: las dos fechas del san quedan construidas sin desplazar.
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  ServidorFalso sanEn(String estado) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0]['estado'] = estado;
    return f;
  }

  for (final (int cabian, String frase) in <(int, String)>[(1, 'cabía 1'), (2, 'cabían 2')]) {
    testWidgets('lo que pedí, sin salir: «$frase»', (WidgetTester tester) async {
      final ServidorFalso f = sanEn('formando');
      f.respuestasRpc['mi_sorteo'] = <String, Object?>{
        'pidio_fecha': '2030-01-15',
        'salio': false,
        'pidieron': 3,
        'cabian': cabian,
      };
      await abrir(tester, f, '/mi-fecha/s-1');
      expect(find.text('Pediste el 15 de enero. La pidieron 3 personas y $frase: se sorteó y no saliste.'),
          findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('lo que pedí, saliendo: «$frase»', (WidgetTester tester) async {
      final ServidorFalso f = sanEn('formando');
      f.respuestasRpc['mi_sorteo'] = <String, Object?>{
        'pidio_fecha': '2030-02-15',
        'salio': true,
        'pidieron': 3,
        'cabian': cabian,
      };
      await abrir(tester, f, '/mi-fecha/s-1');
      expect(find.text('Pediste el 15 de febrero y saliste: la pidieron 3 personas y $frase.'), findsOneWidget);
      await cerrar(tester);
    });
  }

  testWidgets('san que se arma y con fecha: «Tu fecha de cobro» lleva a /mi-fecha', (WidgetTester tester) async {
    await abrir(tester, sanEn('formando'), '/san/s-1');
    expect(find.text('Cambiar mi turno'), findsNothing);
    final Finder enlace = find.widgetWithText(TextButton, 'Tu fecha de cobro');
    expect(enlace, findsOneWidget);
    await tester.ensureVisible(enlace);
    await tester.pumpAndSettle();
    await tester.tap(enlace);
    await tester.pumpAndSettle();
    expect(find.text('Te toca el 15 de febrero'), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.text('Te toca el 15 de febrero')))!.settings.name, '/mi-fecha/s-1');
    await cerrar(tester);
  });

  testWidgets('con el san activo no sale «Tu fecha de cobro»', (WidgetTester tester) async {
    await abrir(tester, sanEn('activo'), '/san/s-1');
    expect(find.text('Tu cobro'), findsOneWidget);
    expect(find.text('Tu fecha de cobro'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sin fecha asignada no sale «Tu fecha de cobro»', (WidgetTester tester) async {
    final ServidorFalso f = sanEn('formando');
    f.tablas['fechas'] = <Map<String, Object?>>[];
    f.tablas['cobros'] = <Map<String, Object?>>[];
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Todavía no hay fechas'), findsOneWidget);
    expect(find.text('Tu fecha de cobro'), findsNothing);
    await cerrar(tester);
  });

  const String base = 'La otra persona tiene que aceptar y después lo aprueba quien organiza. ';
  for (final (String estado, String texto) in <(String, String)>[
    ('formando', '${base}Puedes pedirlo más tarde: entra al san y toca «Tu fecha de cobro».'),
    ('activo', '${base}Puedes pedirlo más tarde en «Cambiar mi turno».'),
  ]) {
    testWidgets('cómo pedir el cambio más tarde, con el san $estado', (WidgetTester tester) async {
      final ServidorFalso f = sanEn(estado);
      f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
        <String, Object?>{'miembro_id': 'm-1', 'nombre': 'Berta L.', 'fecha_id': 'f-1', 'fecha': '2030-01-15'},
      ];
      await abrir(tester, f, '/mi-fecha/s-1');
      expect(find.text(texto), findsOneWidget);
      await cerrar(tester);
    });
  }

  Map<String, Object?> invitacion({required int libres}) => <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'por_numeros',
        'frecuencia': 'mensual',
        'cuota': 2500,
        'cupo': 8,
        'numeros_por_fecha': 2,
        'tope_por_persona': 2,
        'organizadora': 'Berta Luna',
        'lugares_libres': libres,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      };

  for (final (int libres, String frase) in <(int, String)>[(1, 'Queda 1 número'), (3, 'Quedan 3 números')]) {
    testWidgets('invitación: «$frase»', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion(libres: libres)];
      await abrir(tester, f, '/u/ABCDEFGH');
      expect(find.text(frase), findsOneWidget);
      await cerrar(tester);
    });
  }

  testWidgets('«¿Cuántas fechas dura el san?»: cada renglón en una línea, con el valor a la derecha',
      (WidgetTester tester) async {
    await abrir(tester, servidorConSesion(), '/nuevo');
    if (find.text('¿Qué quieres hacer?').evaluate().isNotEmpty) await tocarTexto(tester, 'Crear un san');
    await escribirCampo(tester, 'Nombre del san', 'San de prueba');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'No, cada quien lleva los números que quiera');
    await escribirCampo(tester, 'Cada número paga (RD\$)', '2500');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Mensual');
    await seguirPregunta(tester);
    await seguirPregunta(tester); // primer pago
    await escribirCampo(tester, 'Números', '8');
    await seguirPregunta(tester);
    expect(find.text('¿Cuántas fechas dura el san?'), findsOneWidget);
    for (final String etiqueta in <String>[
      'En cada fecha se reúnen',
      'Cobran en cada fecha',
      'Cada número cobra',
      'Termina',
    ]) {
      final Finder renglon = find.ancestor(of: find.text(etiqueta), matching: find.byType(Wrap)).first;
      final Finder textos = find.descendant(of: renglon, matching: find.byType(Text));
      expect(textos, findsNWidgets(2), reason: etiqueta);
      final Rect a = tester.getRect(textos.first);
      final Rect b = tester.getRect(textos.last);
      expect(a.height, lessThan(30), reason: etiqueta);
      expect(b.height, lessThan(30), reason: etiqueta);
      expect(b.center.dy, moreOrLessEquals(a.center.dy, epsilon: 1), reason: etiqueta);
      expect(b.right, moreOrLessEquals(tester.getRect(renglon).right, epsilon: 1), reason: etiqueta);
    }
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('invitación, paso 2: «Cambiar» va en el mismo renglón que lo que llevo', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion(libres: 4)];
    f.respuestasRpc['fechas_para_pedir'] = <String, Object?>{
      'pide_fecha': true,
      'libres': 4,
      'opciones': <Object?>[1, 2],
      'fechas': <Object?>[
        <String, Object?>{'n': 1, 'fecha': '2030-01-30', 'pedidas': 0},
      ],
    };
    await abrir(tester, f, '/u/ABCDEFGH');
    await tocarTexto(tester, 'Aceptar invitación');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byTooltip('Uno más'));
    await tester.pumpAndSettle();
    await tocarTexto(tester, 'Seguir');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    final Finder llevas = find.textContaining('Llevas 2 números · cobras');
    expect(llevas, findsOneWidget);
    final Rect texto = tester.getRect(llevas);
    final Rect cambiar = tester.getRect(find.widgetWithText(TextButton, 'Cambiar'));
    expect(texto.height, lessThan(30));
    expect(cambiar.center.dy, moreOrLessEquals(texto.center.dy, epsilon: 2));
    expect(cambiar.left, greaterThanOrEqualTo(texto.right));
    await cerrar(tester);
  });

  testWidgets('«Tu fecha de cobro»: cada «Cobra el …» cabe en un renglón a 390 px', (WidgetTester tester) async {
    final ServidorFalso f = sanEn('formando');
    f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-1', 'nombre': 'Berta L.', 'fecha_id': 'f-1', 'fecha': '2030-09-30'},
      <String, Object?>{'miembro_id': 'm-4', 'nombre': 'Dora S.', 'fecha_id': 'f-1', 'fecha': '2030-11-30'},
    ];
    await abrir(tester, f, '/mi-fecha/s-1');
    for (final String fecha in <String>['30 de septiembre', '30 de noviembre']) {
      final Finder cobra = find.textContaining('Cobra el $fecha');
      expect(cobra, findsOneWidget);
      expect(tester.getSize(cobra).height, lessThan(25), reason: fecha);
    }
    final Finder botones = find.widgetWithText(OutlinedButton, 'Pedir cambio');
    expect(botones, findsNWidgets(2));
    expect(tester.getSize(botones.first).height, greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  /// San por números de dos, completo y sin fechas todavía.
  ServidorFalso sinFechas({required String orden, required bool organizo}) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        cupo: 2,
        numerosPorFecha: 1,
        medios: false,
        estado: 'formando',
        orden: orden,
        organizadoraId: organizo ? 'p-1' : 'p-2'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: organizo ? 'organizadora' : 'miembro'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1, rol: organizo ? 'miembro' : 'organizadora'),
    ];
    return f;
  }

  testWidgets('antes de la rifa, quien organiza: se le manda a «Sortear»', (WidgetTester tester) async {
    await abrir(tester, sinFechas(orden: 'sorteo_app', organizo: true), '/san/s-1');
    expect(find.text('Las fechas salen con la rifa. Cuando estén todos, toca «Sortear».'), findsOneWidget);
    expect(find.text('Falta sortear las fechas: toca «Sortear».'), findsOneWidget);
    expect(find.text('Falta poner quién cobra en cada fecha.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('antes de la rifa, un miembro: las fechas salen con la rifa', (WidgetTester tester) async {
    await abrir(tester, sinFechas(orden: 'sorteo_app', organizo: false), '/san/s-1');
    expect(find.text('Las fechas salen cuando quien organiza haga la rifa.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('con las fechas a mano los textos siguen como estaban', (WidgetTester tester) async {
    await abrir(tester, sinFechas(orden: 'a_mano', organizo: true), '/san/s-1');
    expect(find.text('Toca «Agregar personas» para poner la gente y las fechas.'), findsOneWidget);
    expect(find.text('Falta poner quién cobra en cada fecha.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('abrir la app en frío en «/mi-fecha/<san>» abre «Tu fecha de cobro»', (WidgetTester tester) async {
    expect(rutaDelEnlace('/mi-fecha/s-1'), '/mi-fecha/s-1');
    expect(rutaDelEnlace('/mi-fecha/'), isNull);
    prepararReal(sanEn('formando'));
    telefonoReal(tester);
    await tester.pumpWidget(ArranqueReal(
      iniciar: () => Future<void>.delayed(const Duration(milliseconds: 300)),
      app: MisanApp(rutaInicial: rutaDelEnlace('/mi-fecha/s-1')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaMiFechaReal), findsOneWidget);
    expect(find.text('Te toca el 15 de febrero'), findsOneWidget);
    await cerrar(tester);
  });
}
