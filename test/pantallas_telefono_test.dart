import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show PantallaPagarReal;
import 'package:misan/real/sesion_real.dart' show guardarInvitacion, usarAlmacenDeInvitacion;
import 'package:misan/tema.dart';
import 'package:misan/widgets/banda.dart';
import 'package:misan/widgets/marca.dart';
import 'package:misan/widgets/piezas_telefono.dart';
import 'package:misan/widgets/tarjeta_san.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

// 0.37.0: las pantallas del teléfono con la nueva organización (docs/maquetas/pantallas). Datos inventados.

Map<String, Object?> _cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
        {int enviado = 0, int confirmado = 0}) =>
    <String, Object?>{
      'san_id': 's-1',
      'fecha_id': fechaId,
      'n': n,
      'fecha': fecha,
      'miembro_id': miembro,
      'nombre': nombre,
      'debe': debe,
      'enviado': enviado,
      'confirmado': confirmado,
      'al_dia': confirmado >= debe,
      'bruto': 0,
      'cuota_propia': 0,
      'ganancia': 0,
      'neto': 0,
      'cubierto': 0,
      'debe_a_quien_cubrio': 0,
    };

/// Ana debe la cuota del 15 ene (ya pasó) en «San de la Oficina del Centro», le toca confirmar el pago que le mandó
/// Dora, y está en un segundo san que se está armando.
ServidorFalso servidorCompleto() {
  final ServidorFalso f = servidorConSesion();
  ponerSanDeEjemplo(f, nombre: 'San de la Oficina del Centro');
  f.tablas['sanes']!.add(filaSan(id: 's-2', nombre: 'San de los Primos', estado: 'formando', organizadoraId: 'p-1'));
  f.tablas['miembros']!.add(filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'));
  f.tablas['estado_cuotas'] = <Map<String, Object?>>[
    _cuota('2020-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000),
    _cuota('2030-02-15', 'f-2', 2, 'm-4', 'Dora Sosa', 0),
  ];
  f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
    <String, Object?>{
      'para_miembro_id': 'm-1',
      'para_nombre': 'Berta Luna',
      'monto': 1000,
      'estado': 'pendiente',
      'via': 'directo',
      'cubierta_por': null,
    },
  ];
  f.tablas['pagos'] = <Map<String, Object?>>[
    <String, Object?>{
      'id': 'g-1',
      'fecha_id': 'f-2',
      'de_miembro_id': 'm-4',
      'para_miembro_id': 'm-2',
      'tipo': 'cuota',
      'monto': 500,
      'estado': 'enviado',
      'captura_path': 'p-4/g-1.jpg',
      'enviado': '2030-02-14T10:00:00Z',
    },
  ];
  return f;
}

/// Sin desbordes ni otras excepciones; si hay, dice cuál (con el widget que lo causó).
void sinDesbordes(WidgetTester tester) {
  final Object? e = tester.takeException();
  expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : '$e');
}

void main() {
  tearDown(() => apariencia.elegirModo(ThemeMode.system));

  Future<void> abrir(WidgetTester tester, String ruta) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Teléfono de [ancho] px (alto de sobra: se construye todo), con letra 1.3× y el modo pedido.
  void telefono(WidgetTester tester, double ancho, ThemeMode modo, {double alto = 2400}) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    apariencia.elegirModo(modo);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final double ancho in <double>[320, 360, 412]) {
    for (final ThemeMode modo in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Inicio a $ancho px en ${modo.name}, letra 1.3×: sin desbordes y con todo lo suyo',
          (WidgetTester tester) async {
        prepararReal(servidorCompleto());
        telefono(tester, ancho, modo);
        await abrir(tester, '/');
        sinDesbordes(tester);
        expect(find.byType(BandaPestana), findsNothing);
        expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'^Avisos')), findsOneWidget);
        // La ficha «Te toca»: monto, cuota y san, atrasada y «Pagar mi cuota».
        expect(find.text('TE TOCA'), findsOneWidget);
        expect(find.text('RD\$1,000'), findsOneWidget);
        expect(find.text('Cuota del miércoles 15 ene · San de la Oficina del Centro'), findsOneWidget);
        expect(find.text('1 atrasada'), findsOneWidget); // F50
        expect(find.widgetWithText(FilledButton, 'Pagar mi cuota'), findsOneWidget);
        // Lo demás que me toca, y lo de organizar.
        expect(find.text('Pago por confirmar'), findsOneWidget);
        expect(find.text('Revisa si te llegó el dinero.'), findsOneWidget);
        expect(find.bySemanticsLabel('Para organizar (1)'), findsOneWidget);
        expect(find.text('Se está armando: falta empezarlo'), findsOneWidget);
        // Tus sanes: las tarjetas con su píldora, «Nuevo san», «Unirme con un código» y «Calculadora».
        expect(find.bySemanticsLabel('Tus sanes'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Ver todos'), findsOneWidget);
        expect(find.byType(TarjetaSan), findsNWidgets(2));
        // «Compartir invitación» solo en el san que Ana organiza y se está armando.
        expect(find.byTooltip('Compartir invitación'), findsOneWidget);
        expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('En marcha')), findsNothing); // F52: «En marcha» sin píldora
        expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('Armándose')), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Unirme con un código'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Calculadora'), findsOneWidget);
        // La barra de abajo sigue con sus cuatro pestañas.
        for (final String n in <String>['Inicio', 'Sanes', 'Pagos', 'Perfil']) {
          expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(n)), findsOneWidget, reason: n);
        }
        await cerrar(tester);
      });
    }
  }

  testWidgets('Inicio: «Pagar mi cuota» abre esa cuota; «Pago por confirmar», la revisión; «Ver todos», la pestaña Sanes',
      (WidgetTester tester) async {
    prepararReal(servidorCompleto());
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/');
    await tester.tap(find.widgetWithText(FilledButton, 'Pagar mi cuota'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaPagarReal), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pago por confirmar'));
    await tester.pumpAndSettle();
    expect(find.byType(CabeceraPestana), findsNothing);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Ver todos'));
    await tester.pumpAndSettle();
    expect(find.text('Sanes'), findsWidgets);
    expect(find.widgetWithText(OutlinedButton, 'Nuevo san'), findsOneWidget);
    expect(find.text('Tus cuotas y lo que falta confirmar'), findsNothing);
    expect(find.byType(CabeceraPestana), findsOneWidget);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    await cerrar(tester);
  });

  testWidgets('Inicio sin sanes: «Nuevo san» junto a «Tus sanes» abre la hoja de crear o unirme', (WidgetTester tester) async {
    // Con una invitación sin terminar en Inicio ya no es «primera vez» (esa tiene sus tres caminos a la vista).
    usarAlmacenDeInvitacion(AlmacenEnMemoria());
    guardarInvitacion('K7M2QX9P');
    addTearDown(() => usarAlmacenDeInvitacion(const AlmacenNulo()));
    prepararReal(servidorConSesion());
    telefono(tester, 320, ThemeMode.light);
    await abrir(tester, '/');
    expect(find.widgetWithText(TextButton, 'Ver todos'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Nuevo san'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Empezar un san nuevo')), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Pasar un san que ya empezó')), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Unirme con un código')), findsOneWidget);
    await cerrar(tester);
  });

  /// Con un san terminado y otro cancelado además de los dos vivos.
  ServidorFalso conTerminados() {
    final ServidorFalso f = servidorCompleto();
    f.tablas['sanes']!.add(filaSan(id: 's-3', nombre: 'San del Verano Pasado', estado: 'terminado'));
    f.tablas['sanes']!.add(filaSan(id: 's-4', nombre: 'San Que No Fue', estado: 'cancelado'));
    f.tablas['miembros']!.add(filaMiembro('m-31', 's-3', 'p-1', 'Ana Pérez', 1));
    f.tablas['miembros']!.add(filaMiembro('m-41', 's-4', 'p-1', 'Ana Pérez', 1));
    return f;
  }

  testWidgets('Inicio lista solo los sanes vivos; Sanes, todos (los terminados aparte, al final)', (WidgetTester tester) async {
    prepararReal(conTerminados());
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/');
    expect(find.byType(TarjetaSan), findsNWidgets(2));
    expect(find.text('San del Verano Pasado'), findsNothing);
    expect(find.text('San Que No Fue'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Ver todos'));
    await tester.pumpAndSettle();
    expect(find.byType(TarjetaSan), findsNWidgets(4));
    expect(find.bySemanticsLabel('Terminados'), findsOneWidget);
    final double terminados = tester.getTopLeft(find.text('TERMINADOS')).dy;
    expect(tester.getTopLeft(find.text('San del Verano Pasado')).dy, greaterThan(terminados));
    expect(tester.getTopLeft(find.text('San Que No Fue')).dy, greaterThan(terminados));
    expect(tester.getTopLeft(find.text('San de los Primos')).dy, lessThan(terminados));
    expect(find.text('Terminado'), findsOneWidget);
    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Nuevo san'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Unirme con un código'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Calculadora'), findsOneWidget);
    sinDesbordes(tester);
    await cerrar(tester);
  });

  testWidgets('Sanes sin terminados: no hay etiqueta «Terminados»', (WidgetTester tester) async {
    prepararReal(servidorCompleto());
    telefono(tester, 320, ThemeMode.dark);
    await abrir(tester, '/sanes');
    sinDesbordes(tester);
    expect(find.byType(TarjetaSan), findsNWidgets(2));
    expect(find.bySemanticsLabel('Terminados'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«Compartir invitación» en la tarjeta abre la hoja «Invitar» y no abre el san', (WidgetTester tester) async {
    prepararReal(servidorCompleto());
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/');
    final Finder boton = find.byTooltip('Compartir invitación');
    expect(boton, findsOneWidget);
    // Está en la tarjeta del san que se arma, no en la del que está en marcha.
    expect(find.descendant(of: find.widgetWithText(TarjetaSan, 'San de los Primos'), matching: boton), findsOneWidget);
    expect(tester.getSize(boton).height, greaterThanOrEqualTo(44));
    expect(find.bySemanticsLabel('Compartir invitación'), findsOneWidget);
    await tester.tap(boton);
    await tester.pumpAndSettle();
    expect(find.text('Invitar a San de los Primos'), findsOneWidget);
    // Un solo destino: la pantalla del san no se abrió debajo de la hoja.
    expect(find.text('Cobros', skipOffstage: false), findsNothing);
    await cerrar(tester);
  });

  testWidgets('quien no organiza o con el san en marcha no ve «Compartir invitación»', (WidgetTester tester) async {
    final ServidorFalso f = servidorCompleto();
    // San de los Primos ya en marcha: ni Ana como organizadora lo puede compartir.
    f.tablas['sanes']![1]['estado'] = 'activo';
    prepararReal(f);
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/');
    expect(find.byTooltip('Compartir invitación'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Inicio sin nada: un solo bloque «Empieza tu primer san» con tres caminos', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefono(tester, 320, ThemeMode.dark);
    await abrir(tester, '/');
    sinDesbordes(tester);
    expect(find.text('Nada por ahora'), findsNothing);
    expect(find.text('Todavía no estás en ningún san.'), findsNothing);
    expect(find.text('EMPIEZA TU PRIMER SAN'), findsOneWidget);
    expect(find.text('Empezar un san nuevo'), findsOneWidget);
    expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
    expect(find.text('Unirme con un código'), findsOneWidget);
    expect(find.text('TE TOCA'), findsNothing);
    await cerrar(tester);
  });

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  for (final double ancho in <double>[320, 360, 412]) {
    for (final ThemeMode modo in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Pagos a $ancho px en ${modo.name}, letra 1.3×: los dos números, Para ahora, Te enviaron y Más adelante',
          (WidgetTester tester) async {
        prepararReal(servidorCompleto());
        telefono(tester, ancho, modo);
        await abrir(tester, '/pagos');
        sinDesbordes(tester);
        expect(find.byType(BandaPestana), findsNothing);
        expect(find.text('Tus cuotas y lo que falta confirmar'), findsOneWidget);
        expect(find.bySemanticsLabel('Por pagar ahora: RD\$1,000, 1 cuota'), findsOneWidget);
        expect(find.bySemanticsLabel('Por confirmar: 1, pago que te enviaron'), findsOneWidget);
        expect(find.bySemanticsLabel('Para ahora'), findsOneWidget);
        expect(find.text('Cuota del miércoles 15 ene 2020'), findsOneWidget); // F47: lejos, con año
        expect(find.text('Atrasada'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Pagar'), findsOneWidget);
        expect(find.bySemanticsLabel('Te enviaron'), findsOneWidget);
        expect(find.text('Dora Sosa · RD\$500'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Revisar'), findsOneWidget);
        // «Te enviaron» no confirma con un toque: no hay «Me llegó» en Pagos.
        expect(find.text('Me llegó'), findsNothing);
        await cerrar(tester);
      });
    }
  }

  testWidgets('Pagos: «Revisar» abre la revisión de hoy y no confirma nada; «Pagar» abre «Pagar mi cuota»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorCompleto();
    prepararReal(f);
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/pagos');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Revisar'));
    await tester.pumpAndSettle();
    expect(find.text('Me llegó'), findsWidgets);
    expect(veces(f, 'revisar_pago'), 0);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Pagar'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaPagarReal), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Pagos vacío: «Nada por ahora», sin los números de arriba', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefono(tester, 320, ThemeMode.dark);
    await abrir(tester, '/pagos');
    sinDesbordes(tester);
    expect(find.text('Nada por ahora'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Por pagar ahora')), findsNothing);
    await cerrar(tester);
  });

  for (final double ancho in <double>[320, 360, 412]) {
    for (final ThemeMode modo in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('San que se arma a $ancho px en ${modo.name}, letra 1.3×: sin desbordes, «Para empezar…» y la fila de abajo',
          (WidgetTester tester) async {
        prepararReal(servidorCompleto());
        telefono(tester, ancho, modo);
        await abrir(tester, '/san/s-2');
        sinDesbordes(tester);
        expect(find.text('San de los Primos'), findsOneWidget);
        expect(tester.getSemantics(find.text('San de los Primos')), containsSemantics(isHeader: true));
        expect(find.byTooltip('Compartir invitación'), findsOneWidget);
        expect(find.byTooltip('Volver'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Invitar'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Ver quiénes faltan'), findsOneWidget);
        expect(find.textContaining('Aceptaron '), findsOneWidget);
        expect(find.text('Empezar el san'), findsOneWidget);
        expect(find.text('Cobros'), findsOneWidget);
        await cerrar(tester);
      });

      testWidgets('San en marcha a $ancho px en ${modo.name}, letra 1.3×: datos en píldoras y las fechas, sin compartir',
          (WidgetTester tester) async {
        prepararReal(servidorCompleto());
        telefono(tester, ancho, modo);
        await abrir(tester, '/san/s-1');
        sinDesbordes(tester);
        expect(find.text('San de la Oficina del Centro'), findsOneWidget);
        expect(find.byTooltip('Compartir invitación'), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Invitar'), findsNothing);
        expect(find.text('Empezar el san'), findsNothing);
        expect(find.bySemanticsLabel('Fechas'), findsOneWidget);
        expect(find.text('Cobros'), findsOneWidget);
        await cerrar(tester);
      });
    }
  }

  testWidgets('«Compartir invitación» en la cabecera del san abre la misma hoja «Invitar»', (WidgetTester tester) async {
    prepararReal(servidorCompleto());
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/san/s-2');
    await tester.tap(find.byTooltip('Compartir invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Invitar a San de los Primos'), findsOneWidget);
    await cerrar(tester);
  });

  for (final double ancho in <double>[320, 360, 412]) {
    for (final ThemeMode modo in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('«Pagar mi cuota» a $ancho px en ${modo.name}, letra 1.3×: el monto al centro, los dos pasos y «Ya pagué»',
          (WidgetTester tester) async {
        prepararReal(servidorCompleto());
        telefono(tester, ancho, modo);
        await abrir(tester, '/pagos');
        await tester.tap(find.widgetWithText(FilledButton, 'Pagar'));
        await tester.pumpAndSettle();
        sinDesbordes(tester);
        expect(find.byType(PantallaPagarReal), findsOneWidget);
        expect(find.bySemanticsLabel('Cuota del miércoles 15 ene'), findsOneWidget);
        expect(find.text('Te toca pagar RD\$1,000'), findsOneWidget);
        expect(find.text('Copiar el monto'), findsOneWidget);
        expect(find.bySemanticsLabel('1 · Envíaselo a Berta Luna'), findsOneWidget);
        expect(find.text('Para Berta Luna'), findsOneWidget);
        expect(find.bySemanticsLabel('2 · Adjunta el comprobante'), findsOneWidget);
        expect(find.text('Adjuntar comprobante'), findsOneWidget);
        expect(find.text('Ya pagué'), findsOneWidget);
        await cerrar(tester);
      });
    }
  }

  testWidgets('Inicio lleva la marca a la izquierda del saludo, decorativa y con gorrito en Navidad', (WidgetTester tester) async {
    prepararReal(servidorConSesion(nombre: 'Maximiliana Esperanza del Carmen'));
    telefono(tester, 320, ThemeMode.light);
    await abrir(tester, '/');
    sinDesbordes(tester);
    final Finder marca = find.byType(MarcaMiSan);
    expect(marca, findsOneWidget);
    expect(tester.widget<MarcaMiSan>(marca).tam, 40);
    expect(tester.widget<MarcaMiSan>(marca).navidad, esTemporadaNavidad(DateTime.now()));
    expect(tester.getCenter(marca).dx, lessThan(tester.getTopLeft(find.text('Hola,')).dx));
    expect(find.descendant(of: find.byType(ExcludeSemantics), matching: marca), findsOneWidget);
    // El nombre largo va en un renglón con puntos suspensivos.
    final Text nombre = tester.widget<Text>(find.text('Maximiliana Esperanza del Carmen'));
    expect(nombre.maxLines, 1);
    expect(nombre.overflow, TextOverflow.ellipsis);
    await cerrar(tester);
  });

  test('la marca lleva gorrito en temporada de Navidad y no fuera de ella', () {
    expect(esTemporadaNavidad(DateTime(2026, 12, 17)), isTrue);
    expect(esTemporadaNavidad(DateTime(2026, 7, 17)), isFalse);
  });

  testWidgets('San que se arma: abajo no se repite lo del bloque; lo que el bloque no dice, sí', (WidgetTester tester) async {
    final ServidorFalso f = servidorCompleto();
    // San de los Primos: Ana organiza con Dora invitada (falta que acepte) y cupo lleno.
    f.tablas['miembros']!.add(filaMiembro('m-10', 's-2', 'p-4', 'Dora Sosa', 3, estado: 'invitado'));
    prepararReal(f);
    telefono(tester, 360, ThemeMode.light);
    await abrir(tester, '/san/s-2');
    sinDesbordes(tester);
    expect(find.textContaining('Para empezar'), findsOneWidget);
    expect(find.textContaining('Aceptaron '), findsOneWidget);
    expect(find.textContaining('Falta que acepten'), findsNothing);
    expect(find.textContaining(': hay '), findsNothing);
    await cerrar(tester);

    // Solo quien organiza: la razón «Agrega al menos otra persona.» no la dice el bloque, así que sale abajo.
    final ServidorFalso g = servidorConSesion();
    g.tablas['sanes']!.add(filaSan(id: 's-2', nombre: 'San de los Primos', estado: 'formando', organizadoraId: 'p-1'));
    g.tablas['miembros'] = <Map<String, Object?>>[filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1, rol: 'organizadora')];
    prepararReal(g);
    await abrir(tester, '/san/s-2');
    sinDesbordes(tester);
    expect(find.text('Agrega al menos otra persona.'), findsOneWidget);
    expect(find.byTooltip('Agrega al menos otra persona.'), findsOneWidget);
    await cerrar(tester);
  });
}
