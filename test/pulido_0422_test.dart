import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/real/personas_san.dart';
import 'package:misan/real/sesion_real.dart' show guardarInvitacion, usarAlmacenDeInvitacion;
import 'package:misan/widgets/seleccion.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.42.2: pulido del paso a paso y de la invitación.
void main() {
  // Con las letras de verdad: así «cabe en un renglón» se mide como en el teléfono.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  /// Abre una invitación por enlace a un san por números y toca «Aceptar invitación».
  Future<void> aceptarInvitacion(WidgetTester tester, String nombre) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': nombre,
        'modalidad': 'por_numeros',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 8,
        'numeros_por_fecha': 2,
        'tope_por_persona': 2,
        'organizadora': 'Berta Luna',
        'lugares_libres': 7,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
        'personas': 1,
      }
    ];
    await abrir(tester, f, '/u/ABCDEFGH');
    expect(find.text('Va 1 persona'), findsOneWidget);
    await tocarTexto(tester, 'Aceptar invitación');
    await tester.pump(const Duration(milliseconds: 700));
  }

  void botonesGrandes(WidgetTester tester) {
    expect(find.byType(BotonesContador), findsOneWidget);
    for (final IconData icono in <IconData>[Icons.remove_rounded, Icons.add_rounded]) {
      final Finder boton = find.descendant(
          of: find.byType(BotonesContador), matching: find.widgetWithIcon(IconButton, icono));
      final Size s = tester.getSize(boton);
      expect(s.width, greaterThanOrEqualTo(44));
      expect(s.height, greaterThanOrEqualTo(44));
    }
  }

  testWidgets('P1: el selector de la invitación usa los mismos botones que el del tope', (WidgetTester tester) async {
    await aceptarInvitacion(tester, 'Navidad');
    expect(find.byTooltip('Uno menos'), findsOneWidget);
    expect(find.byTooltip('Uno más'), findsOneWidget);
    botonesGrandes(tester);
    await cerrar(tester);

    await abrir(tester, servidorConSesion(), '/nuevo');
    await llegarAlResumen(tester, porNumeros: true, porFecha: '10', maximoMenos: 0);
    await tocarTexto(tester, 'Máximo por persona');
    botonesGrandes(tester);
    await cerrar(tester);
  });

  testWidgets('P7: al aceptar, la pregunta no repite quién invita ni el san', (WidgetTester tester) async {
    await aceptarInvitacion(tester, 'San de la oficina');
    expect(find.text('¿Estás de acuerdo?'), findsOneWidget);
    expect(find.textContaining('te invitó'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('P2: en la invitación pendiente de Inicio, «San …» no se lee «al san San …»',
      (WidgetTester tester) async {
    usarAlmacenDeInvitacion(AlmacenEnMemoria());
    addTearDown(() => usarAlmacenDeInvitacion(const AlmacenNulo()));
    for (final (String, String) caso in <(String, String)>[
      ('San de la oficina', 'Berta Luna te invitó a San de la oficina'),
      ('Navidad', 'Berta Luna te invitó al san Navidad'),
    ]) {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[
        <String, Object?>{
          'nombre': caso.$1,
          'modalidad': 'igual',
          'frecuencia': 'quincenal',
          'cuota': 1000,
          'cupo': 6,
          'organizadora': 'Berta Luna',
          'lugares_libres': 2,
        }
      ];
      guardarInvitacion('ABCDEFGH');
      await abrir(tester, f, '/inicio');
      expect(find.text(caso.$2), findsOneWidget);
      await cerrar(tester);
    }
  });

  test('P2 y P3: las frases', () {
    expect(textoTeInvito('', 'SAN G2'), 'Te invitaron a SAN G2');
    expect(textoTeInvito('', 'Sanjuanero'), 'Te invitaron al san Sanjuanero');
    expect(textoVanEnInvitacion(1, null), 'Va 1 persona');
    expect(textoVanEnInvitacion(3, 8), 'Van 3 de 8 personas');
  });

  testWidgets('P4 y P5: por números, las etiquetas del resumen caben en un renglón', (WidgetTester tester) async {
    await abrir(tester, servidorConSesion(), '/nuevo');
    await llegarAlResumen(tester, porNumeros: true, porFecha: '10', cadaQuienElige: true);
    void unRenglon(String etiqueta) =>
        expect(tester.getSize(find.text(etiqueta)).height, lessThan(30), reason: '«$etiqueta» se partió');
    expect(find.text('Lo sortea la app'), findsOneWidget);
    unRenglon('¿Quién cobra primero?');
    unRenglon('Reparte los números');
    await tocarTexto(tester, 'Lo sortea la app');
    await tocarTexto(tester, 'Yo pongo las fechas');
    expect(find.text('Tú pones las fechas'), findsOneWidget);
    unRenglon('¿Quién cobra primero?');
    await cerrar(tester);
  });

  testWidgets('P5: en «igual para todos» el resumen usa las mismas palabras', (WidgetTester tester) async {
    await abrir(tester, servidorConSesion(), '/nuevo');
    await llegarAlResumen(tester);
    expect(find.text('Lo sortea la app'), findsOneWidget);
    expect(find.text('Sorteo de la app'), findsNothing);
    await tocarTexto(tester, 'Lo sortea la app');
    await tocarTexto(tester, 'Yo pongo las fechas');
    expect(find.text('Tú pones las fechas'), findsOneWidget);
    expect(find.text('Lo pones tú'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('P6: la ayuda del día del mes termina en punto', (WidgetTester tester) async {
    await abrir(tester, servidorConSesion(), '/nuevo');
    if (find.text('¿Qué quieres hacer?').evaluate().isNotEmpty) await tocarTexto(tester, 'Crear un san');
    await escribirCampo(tester, 'Nombre del san', 'San inventado');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
    await escribirCampo(tester, 'Cuota en RD\$', '1000');
    await seguirPregunta(tester);
    for (final String frecuencia in <String>['Quincenal', 'Mensual']) {
      await tocarTexto(tester, frecuencia);
      expect(find.text('Si el mes no tiene ese día, se paga el último día del mes.'), findsOneWidget);
    }
    await cerrar(tester);
  });
}
