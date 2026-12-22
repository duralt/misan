import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/tema.dart' show construirTema, familiaTitulo, paletasMiSan;
import 'package:misan/pantallas/real/pagos_escritorio.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show PantallaPagarReal;
import 'package:misan/widgets/resumen_san.dart' show ResumenSanNumeros;
import 'package:misan/widgets/ficha_te_toca.dart';
import 'package:misan/widgets/linea_cobros.dart';
import 'package:misan/widgets/ronda.dart' show LeyendaRonda, MarcaDeuda;
import 'package:misan/widgets/marco_escritorio.dart';
import 'package:misan/widgets/selector_secciones.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// E2–E5 · Las pantallas rediseñadas para computadora (Inicio, un san por dentro y Pagos), a 1280×800 y otros
/// anchos; y a 390×844 siguen como hoy. Datos inventados.
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  void ventana(WidgetTester tester, double ancho, double alto) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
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

  /// Elena M. está en dos sanes: «San de la oficina» (organiza Marisol R.; Elena debe la cuota de una fecha ya
  /// pasada y le toca confirmar un pago de Yudelka P.) y uno que ella organiza y se está armando. [gente] cambia
  /// cuántas personas tiene el de la oficina (una fecha por persona).
  ///
  /// [monto] es la cuota de Elena (y lo que ya pagó); con [completo], además una cuota «más adelante», una fecha en
  /// que cobra (Te llegan [monto]), un cambio de turno por responder y una división pendiente.
  ServidorFalso servidorDeElena({
    int gente = 4,
    String nombreLargo = 'San de diciembre',
    String nombreOficina = 'San de la oficina',
    int monto = 2000,
    bool completo = false,
  }) {
    final ServidorFalso f = servidorConSesion(nombre: 'Elena', apellido: 'Marte');
    const List<String> nombres = <String>[
      'Marisol Reyes', 'Elena Marte', 'Ramón Tejada', 'Yudelka Peña', 'Carlos Díaz', 'Nelly Cruz', 'Julio Abreu',
      'Rosa Vidal',
    ];
    f.tablas['sanes']!.add(filaSan(nombre: nombreOficina, cupo: gente, numerosPorFecha: 1, tope: 1, cuota: 2000));
    f.tablas['sanes']!.add(filaSan(id: 's-2', nombre: nombreLargo, estado: 'formando', organizadoraId: 'p-1', cupo: 10));
    f.tablas['miembros'] = <Map<String, Object?>>[
      for (int i = 0; i < gente; i++)
        filaMiembro('m-${i + 1}', 's-1', i == 1 ? 'p-1' : 'p-${i + 10}', '${nombres[i % 8]}${i >= 8 ? ' ${i ~/ 8 + 1}' : ''}',
            1,
            rol: i == 0 ? 'organizadora' : 'miembro'),
      filaMiembro('m-90', 's-2', 'p-1', 'Elena Marte', 1, rol: 'organizadora'),
    ];
    f.tablas['fechas'] = <Map<String, Object?>>[
      filaFecha('f-1', 's-1', 1, '2020-01-15', entregada: true),
      for (int i = 1; i < gente; i++) filaFecha('f-${i + 1}', 's-1', i + 1, '${2030 + i ~/ 12}-${(i % 12 + 1).toString().padLeft(2, '0')}-15'),
    ];
    f.tablas['cobros'] = <Map<String, Object?>>[
      for (int i = 0; i < gente; i++) filaCobro('c-${i + 1}', 'f-${i + 1}', 'm-${i + 1}', 1),
    ];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2020-01-15', 'f-1', 1, 'm-2', 'Elena Marte', monto),
      if (completo) ...<Map<String, Object?>>[
        cuota('2030-03-15', 'f-3', 3, 'm-2', 'Elena Marte', monto),
        <String, Object?>{
          ...cuota('2030-02-15', 'f-2', 2, 'm-2', 'Elena Marte', 0),
          'al_dia': true,
          'bruto': monto,
          'neto': monto,
        },
      ],
      cuota('2020-01-15', 'f-1', 1, 'm-3', 'Ramón Tejada', 2000, enviado: 2000),
    ];
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      <String, Object?>{
        'para_miembro_id': 'm-1',
        'para_nombre': 'Marisol Reyes',
        'monto': 2000,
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
        'monto': 2000,
        'estado': 'enviado',
        'captura_path': null,
        'enviado': '2030-02-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      },
      // Una cuota que Elena ya pagó y Marisol confirmó.
      <String, Object?>{
        'id': 'g-2',
        'fecha_id': 'f-1',
        'de_miembro_id': 'm-2',
        'para_miembro_id': 'm-1',
        'tipo': 'cuota',
        'monto': monto,
        'estado': 'confirmado',
        'captura_path': null,
        'enviado': '2020-01-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      },
    ];
    if (completo) {
      f.respuestasRpc['mis_cambios'] = <Map<String, Object?>>[
        <String, Object?>{
          'id': 'k-1', 'san_id': 's-1', 'san_nombre': nombreOficina, 'estado': 'pedido',
          'de_miembro_id': 'm-3', 'de_nombre': 'Ramón Tejada', 'con_miembro_id': 'm-2', 'con_nombre': 'Elena Marte',
          'fecha_de_id': 'f-3', 'fecha_de': '2030-03-15', 'fecha_con_id': 'f-2', 'fecha_con': '2030-02-15',
          'mi_papel': 'me_piden', 'puedo_responder': true, 'puedo_aprobar': false, 'puedo_cancelar': false,
          'creado': '2026-12-08T10:00:00Z', 'resuelto': null,
        },
      ];
      f.respuestasRpc['mis_divisiones'] = <Map<String, Object?>>[
        <String, Object?>{
          'id': 'd-1', 'san_id': 's-1', 'san_nombre': nombreOficina, 'san_empezado': true, 'estado': 'esperando',
          'de_miembro_id': 'm-2', 'de_nombre': 'Elena Marte', 'para_nombre': 'Rosa Vidal',
          'para_telefono': '+18095550199', 'numeros': 0.5, 'numeros_quedan': 0.5, 'cuota_a': 1000, 'cuota_b': 1000,
          'llega_a': 4000, 'llega_b': 4000, 'fecha_cobro': '2030-02-15', 'monto': null, 'devuelto': null,
          'falta': null, 'acepta_persona': null, 'acepta_organiza': null, 'mi_papel': 'divido',
          'puedo_responder': false, 'puedo_aprobar': false, 'puedo_cancelar': true, 'puedo_pagar': false,
          'creada': '2026-12-09T10:00:00Z', 'resuelta': null, 'clave': 'Q7W2-ZX9P',
        },
      ];
    }
    return f;
  }

  /// Ningún monto de [cifra] sale cortado ni con «…».
  /// La cifra cabe entera en su caja: su ancho natural (en una línea) no pasa del ancho que le dieron.
  bool cifraCabe(RenderParagraph p) => p.getMaxIntrinsicWidth(double.infinity) <= p.size.width + 0.5;

  void montoEntero(WidgetTester tester, String cifra) {
    final Iterable<RenderParagraph> ps = tester
        .renderObjectList<RenderParagraph>(find.byType(RichText))
        .where((RenderParagraph p) => p.text.toPlainText().contains(cifra));
    expect(ps, isNotEmpty, reason: cifra);
    for (final RenderParagraph p in ps) {
      expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
      expect(p.text.toPlainText().contains('…'), isFalse);
    }
    // En la tabla la cifra va en una sola línea: tiene que caber entera en su caja (si no, se recortaría en el borde).
    final Iterable<RenderParagraph> enTabla = tester
        .renderObjectList<RenderParagraph>(
            find.descendant(of: find.byType(FilaTablaPago), matching: find.byType(RichText)))
        .where((RenderParagraph p) => p.text.toPlainText().contains(cifra));
    expect(enTabla, isNotEmpty, reason: 'la cifra en la tabla');
    for (final RenderParagraph p in enTabla) {
      expect(cifraCabe(p), isTrue, reason: '${p.text.toPlainText()} mide ${p.getMaxIntrinsicWidth(double.infinity)} '
          'y su caja ${p.size.width}');
    }
  }

  Finder enColumna(Finder f) => find.ancestor(of: f, matching: find.byType(ColumnaCentrada));

  group('E2 · Inicio', () {
    testWidgets('a 1280×800: saludo, «Te toca» en tarjetas, «Para organizar» y la rejilla de sanes, sin desbordes',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      prepararReal(servidorDeElena());
      ventana(tester, 1280, 800);
      await abrir(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Hola, Elena'), findsOneWidget);
      // Inicio va a lo ancho, no en la columna de 640.
      expect(enColumna(find.text('Hola, Elena')), findsNothing);
      expect(tester.getSize(find.text('Tus sanes')).width, greaterThan(0));
      for (final String titulo in <String>['Hola, Elena', 'Te toca', 'Tus sanes']) {
        expect(tester.getSemantics(find.text(titulo)), containsSemantics(isHeader: true), reason: titulo);
      }
      // «Te toca» en fichas con la cifra grande.
      expect(find.byType(FichaTeToca), findsNWidgets(2));
      final Finder cuotas = find.byType(FichaTeToca).first;
      // F51: la cifra grande es el monto (como en el teléfono) y debajo cuántas cuotas.
      expect(find.descendant(of: cuotas, matching: find.text('1 cuota por pagar')), findsOneWidget);
      expect(find.descendant(of: cuotas, matching: find.text('RD\$2,000')), findsOneWidget);
      expect(find.descendant(of: cuotas, matching: find.textContaining('1 atrasada')), findsOneWidget);
      final Finder pagos = find.byType(FichaTeToca).last;
      expect(find.descendant(of: pagos, matching: find.text('pago por confirmar')), findsOneWidget);
      expect(find.descendant(of: pagos, matching: find.text('Revisa si te llegó el dinero.')), findsOneWidget);
      expect(tester.getTopLeft(cuotas).dy, closeTo(tester.getTopLeft(pagos).dy, 1));
      expect(tester.getSemantics(cuotas), containsSemantics(isButton: true));
      expect(find.text('Para organizar (1)'), findsOneWidget);
      expect(find.text('San de la oficina'), findsWidgets);
      expect(find.widgetWithText(OutlinedButton, 'Calculadora'), findsOneWidget);
      expect(find.bySemanticsLabel('Avisos'), findsOneWidget);
      // Las dos tarjetas de sanes van lado a lado.
      final Finder oficina = find.text('San de la oficina').last;
      final Finder diciembre = find.text('San de diciembre').last;
      expect(tester.getTopLeft(oficina).dy, closeTo(tester.getTopLeft(diciembre).dy, 1));
      // «Sanes» lleva a la pestaña de los sanes.
      await tester.tap(find.widgetWithText(TextButton, 'Sanes'));
      await tester.pumpAndSettle();
      expect(pestanaPrincipal.value, 1);
      h.dispose();
      await cerrar(tester);
    });

    testWidgets('a 1280×800 cada ficha de «Te toca» lleva a donde lleva su fila', (WidgetTester tester) async {
      prepararReal(servidorDeElena());
      ventana(tester, 1280, 800);
      await abrir(tester);
      await tester.tap(find.byType(FichaTeToca).last);
      await tester.pumpAndSettle();
      expect(rutaVisible.value, '/validar');
      expect(tester.takeException(), isNull);
      await cerrar(tester);
      await abrir(tester);
      await tester.tap(find.byType(FichaTeToca).first);
      await tester.pumpAndSettle();
      expect(pestanaPrincipal.value, 2);
      expect(find.text('PAGAR MI CUOTA'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('a 390×844 Inicio es el del teléfono: cabecera, ficha «Te toca», barra de abajo y una sola columna',
        (WidgetTester tester) async {
      prepararReal(servidorDeElena());
      ventana(tester, 390, 844);
      await abrir(tester);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(RielEscritorio), findsNothing);
      expect(tester.getSize(find.byType(Scaffold).first).width, 390);
      expect(find.bySemanticsLabel('Hola, Elena'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Pagar mi cuota'), findsOneWidget);
      expect(find.text('RD\$2,000'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('sin sanes: los tres caminos (nuevo, pasar uno que ya empezó, unirme con un código) a lo ancho', (WidgetTester tester) async {
      prepararReal(servidorConSesion(nombre: 'Rosa', apellido: 'Vidal'));
      ventana(tester, 1280, 800);
      await abrir(tester);
      expect(find.text('Empezar un san nuevo'), findsOneWidget);
      expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
      expect(find.text('Unirme con un código'), findsWidgets);
      expect(find.text('Nada por ahora'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });
  group('E3 · un san por dentro', () {
    testWidgets('a 1280×800: el nombre grande y Cobros con Miembros lado a lado, sin desbordes',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      prepararReal(servidorDeElena());
      ventana(tester, 1280, 800);
      await abrir(tester, '/san/s-1');
      expect(tester.takeException(), isNull);
      expect(rutaVisible.value, '/san/s-1');
      expect(find.byType(RielEscritorio), findsOneWidget);
      expect(enColumna(find.text('Miembros')), findsNothing);
      expect(tester.getSemantics(find.text('San de la oficina').first), containsSemantics(isHeader: true));
      expect(tester.getSemantics(find.text('Miembros')), containsSemantics(isHeader: true));
      final Rect cobros = tester.getRect(find.text('Cobros').first);
      final Rect miembros = tester.getRect(find.text('Miembros'));
      expect(miembros.left, greaterThan(cobros.right));
      expect(find.textContaining('Yudelka'), findsWidgets);
      await tester.tap(find.text('Ahora').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Miembros'), findsOneWidget);
      h.dispose();
      await cerrar(tester);
    });

    testWidgets('a 390×844 el san sigue con sus tres secciones y sin riel', (WidgetTester tester) async {
      prepararReal(servidorDeElena());
      ventana(tester, 390, 844);
      await abrir(tester, '/san/s-1');
      expect(find.byType(RielEscritorio), findsNothing);
      for (final String n in <String>['Cobros', 'Ahora', 'Miembros']) {
        expect(find.text(n), findsWidgets, reason: n);
      }
      expect(tester.getSize(find.byType(Scaffold).first).width, 390);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });
  group('E4 · Pagos', () {
    testWidgets('a 1280×800: tabla con sus tres secciones y el panel «Pagar mi cuota» a la derecha, sin desbordes',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      prepararReal(servidorDeElena());
      ventana(tester, 1280, 800);
      await abrir(tester, '/pagos');
      expect(tester.takeException(), isNull);
      expect(pestanaPrincipal.value, 2);
      expect(tester.getSemantics(find.text('Pagos').last), containsSemantics(isHeader: true));
      expect(enColumna(find.text('Para ahora')), findsNothing);
      // «1 pago por confirmar» arriba, como botón (lleva a confirmar).
      expect(find.widgetWithText(OutlinedButton, '1 pago por confirmar'), findsOneWidget);
      expect(find.text('1 pago por confirmar'), findsOneWidget);
      // La tabla: encabezados y secciones reales.
      for (final String c in <String>['FECHA', 'SAN', '¿A QUIÉN?', 'MONTO', 'ESTADO', 'COMPROBANTE']) {
        expect(find.text(c), findsOneWidget, reason: c);
      }
      for (final String t in <String>['Para ahora', 'Ya pagados']) {
        expect(tester.getSemantics(find.text(t)), containsSemantics(isHeader: true), reason: t);
      }
      expect(tester.getRect(find.text('Ya pagados')).top, greaterThan(tester.getRect(find.text('Para ahora')).bottom));
      expect(find.byType(FilaTablaPago), findsNWidgets(2));
      expect(find.descendant(of: find.byType(FilaTablaPago).first, matching: find.text('Atrasada')), findsOneWidget);
      expect(find.descendant(of: find.byType(FilaTablaPago).first, matching: find.text('San de la oficina')),
          findsOneWidget);
      expect(find.descendant(of: find.byType(FilaTablaPago).last, matching: find.text('Confirmado')), findsOneWidget);
      expect(tester.getSize(find.byType(FilaTablaPago).first).height, greaterThanOrEqualTo(44));
      // Sin elegir: el panel muestra el primer pago de «Para ahora».
      expect(find.text('PAGAR MI CUOTA'), findsOneWidget);
      expect(find.textContaining('Te toca pagar'), findsOneWidget);
      expect(tester.getRect(find.text('PAGAR MI CUOTA')).left, greaterThan(tester.getRect(find.text('COMPROBANTE')).right));
      expect(tester.getSemantics(find.byType(FilaTablaPago).first), containsSemantics(isSelected: true));
      // Elegir otra fila la marca.
      await tester.tap(find.byType(FilaTablaPago).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSemantics(find.byType(FilaTablaPago).last), containsSemantics(isSelected: true));
      expect(find.text('PAGAR MI CUOTA'), findsOneWidget);
      h.dispose();
      await cerrar(tester);
    });

    testWidgets('a 390×844 Pagos sigue en una columna con la barra de abajo', (WidgetTester tester) async {
      prepararReal(servidorDeElena());
      ventana(tester, 390, 844);
      await abrir(tester, '/pagos');
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.bySemanticsLabel('Para ahora'), findsOneWidget);
      // El pago por confirmar sale en «Te enviaron», con su «Revisar».
      expect(find.bySemanticsLabel('Te enviaron'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Revisar'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });
  group('E6a · un san por dentro como la maqueta', () {
    testWidgets('a 1280×800: cabecera con acciones, Cobros en línea con leyenda, y Este mes con Miembros a la vez',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      prepararReal(servidorDeElena());
      ventana(tester, 1280, 800);
      await abrir(tester, '/san/s-1');
      expect(tester.takeException(), isNull);
      // Acciones que ya existían, ahora a la vista arriba (Elena no organiza: «Mi cuadre»).
      expect(find.widgetWithText(OutlinedButton, 'Mi cuadre'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Descargar Excel completo del san'), findsOneWidget);
      expect(find.byTooltip('Más opciones'), findsOneWidget);
      // 0.41.0 (F52): «En marcha» no lleva píldora; «Participas», sin «Por números».
      expect(find.text('En marcha'), findsNothing);
      // Cobros: una línea de lado a lado, un puesto por fecha, con la leyenda de la ronda (F3).
      expect(find.byType(LineaDeCobros), findsOneWidget);
      expect(find.byType(PuestoDeCobroVista), findsNWidgets(4));
      final Finder leyenda = find.byType(LeyendaRonda);
      expect(leyenda, findsOneWidget);
      for (final String l in <String>['Ya cobró', 'Debe', 'Próxima', 'Tú']) {
        expect(find.descendant(of: leyenda, matching: find.text(l)), findsOneWidget, reason: l);
      }
      expect(find.descendant(of: find.byType(LineaDeCobros), matching: find.text('Tú')), findsOneWidget);
      expect(find.descendant(of: find.byType(LineaDeCobros), matching: find.text('Próxima')), findsOneWidget);
      // La fecha 1 ya cobró y Elena (la sesión) debe su cuota: «Tú debes», con la marca de deuda.
      expect(find.descendant(of: find.byType(LineaDeCobros), matching: find.text('Tú debes')), findsOneWidget);
      expect(find.byType(MarcaDeuda), findsWidgets);
      expect(find.descendant(of: find.byType(LineaDeCobros), matching: find.text('Marisol R.')), findsOneWidget);
      // Todo a la vez, sin pestañas.
      expect(find.byType(SelectorSecciones), findsNothing);
      for (final String t in <String>['Cobros', 'Ahora', 'Miembros']) {
        expect(tester.getSemantics(find.text(t)), containsSemantics(isHeader: true), reason: t);
      }
      expect(find.textContaining('Cuotas del'), findsOneWidget);
      expect(find.text('Atrasadas'), findsOneWidget);
      // Los puestos van en una sola fila, de izquierda a derecha.
      final List<Rect> puestos = <Rect>[
        for (int i = 0; i < 4; i++) tester.getRect(find.byType(PuestoDeCobroVista).at(i)),
      ];
      for (int i = 1; i < puestos.length; i++) {
        expect(puestos[i].top, closeTo(puestos[0].top, 1));
        expect(puestos[i].left, greaterThan(puestos[i - 1].left));
        expect(puestos[i].height, greaterThanOrEqualTo(44));
      }
      // Miembros a la derecha de Este mes.
      expect(tester.getRect(find.text('Miembros')).left, greaterThan(tester.getRect(find.text('Ahora')).right));
      // Tocar un puesto abre esa fecha con todo lo de hoy.
      await tester.tap(find.byType(PuestoDeCobroVista).at(1));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      h.dispose();
      await cerrar(tester);
    });

    testWidgets('20 turnos: la línea se parte en dos filas, sin desbordes', (WidgetTester tester) async {
      prepararReal(servidorDeElena(gente: 20));
      ventana(tester, 1280, 800);
      await abrir(tester, '/san/s-1');
      expect(tester.takeException(), isNull);
      expect(find.byType(PuestoDeCobroVista), findsNWidgets(20));
      final double primero = tester.getRect(find.byType(PuestoDeCobroVista).first).top;
      final double ultimo = tester.getRect(find.byType(PuestoDeCobroVista).last).top;
      expect(ultimo, greaterThan(primero));
      final Set<double> filas = <double>{
        for (int i = 0; i < 20; i++) tester.getRect(find.byType(PuestoDeCobroVista).at(i)).top.roundToDouble(),
      };
      expect(filas.length, 2);
      await cerrar(tester);
    });
  });
  group('Revisión · montos enteros y 1024 exactos', () {
    for (final Size tam in const <Size>[Size(1024, 768), Size(1440, 900)]) {
      testWidgets('a ${tam.width.toInt()}×${tam.height.toInt()}: Pagos con las tres secciones, el panel y montos de '
          'siete cifras enteros', (WidgetTester tester) async {
        prepararReal(servidorDeElena(monto: 9999999, completo: true));
        ventana(tester, tam.width, tam.height);
        await abrir(tester, '/pagos');
        expect(tester.takeException(), isNull);
        for (final String t in <String>['Para ahora', 'Más adelante', 'Ya pagados', 'PAGAR MI CUOTA']) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        expect(find.text('Te llegan'), findsOneWidget);
        montoEntero(tester, 'RD\$9,999,999');
        expect(tester.takeException(), isNull);
        await cerrar(tester);
      });

    }

    testWidgets('prueba del ayudante: una cifra en una caja más angosta NO cabe', (WidgetTester tester) async {
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(width: 40, child: Text('RD\$9,999,999.00', softWrap: false)),
        ),
      ));
      final RenderParagraph p = tester.renderObject<RenderParagraph>(find.byType(RichText));
      expect(cifraCabe(p), isFalse);
    });

    for (final ({double ancho, double escala}) caso in const <({double ancho, double escala})>[
      (ancho: 1024, escala: 1.0),
      (ancho: 1440, escala: 1.0),
      (ancho: 1024, escala: 1.3),
    ]) {
      testWidgets('a ${caso.ancho.toInt()} con letra ×${caso.escala}: una fila con RD\$9,999,999.00 y «Te llegan» '
          'no corta el monto y los nombres conservan 80 px', (WidgetTester tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = caso.escala;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // El ancho de la tabla en esa ventana: 1024 → 688 (panel debajo); 1440 → 732 (panel al lado).
        final double ancho = caso.ancho < 1100 ? 688 : 732;
        const String san = 'San de la familia y los amigos del barrio que se junta cada quincena';
        const String quien = 'Yudelka Peña de los Santos y Carlos Díaz';
        await tester.pumpWidget(MaterialApp(
          theme: construirTema(paletasMiSan.first, Brightness.light),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: ancho,
                child: Column(children: <Widget>[
                  FilaTablaPago(
                    fecha: DateTime(2030, 1, 15),
                    san: san,
                    aQuien: quien,
                    monto: 'RD\$9,999,999.00',
                    encimaDelMonto: 'Te llegan',
                    estado: EstadoEnTabla.cobras,
                  ),
                  FilaTablaPago(
                    fecha: DateTime(2030, 1, 15),
                    san: 'San de la oficina',
                    aQuien: 'Ramón T.',
                    monto: 'RD\$9,999,999.00',
                    estado: EstadoEnTabla.porConfirmar,
                  ),
                ]),
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
        montoEntero(tester, 'RD\$9,999,999.00');
        expect(tester.getSize(find.text(san)).width, greaterThanOrEqualTo(80));
        expect(tester.getSize(find.text(quien)).width, greaterThanOrEqualTo(80));
      });
    }

    testWidgets('a 1024×768: el san con nombre largo y las dos tarjetas (cambios y divisiones), sin desbordes',
        (WidgetTester tester) async {
      prepararReal(servidorDeElena(
        completo: true,
        nombreOficina: 'San de la oficina de contabilidad y finanzas del segundo piso',
      ));
      ventana(tester, 1024, 768);
      await abrir(tester, '/san/s-1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Cambios de turno'), findsOneWidget);
      expect(find.text('Divisiones'), findsOneWidget);
      // Angosto: las tarjetas bajan debajo del encabezado y el nombre conserva al menos 360 px.
      final Rect nombre = tester.getRect(find.text('San de la oficina de contabilidad y finanzas del segundo piso').first);
      expect(nombre.width, greaterThanOrEqualTo(360));
      expect(tester.getRect(find.text('Cambios de turno')).top, greaterThan(nombre.bottom));
      await cerrar(tester);
    });
  });

  group('E5 · repaso', () {
    for (final Size tam in const <Size>[Size(1024, 768), Size(1440, 900), Size(1920, 1080)]) {
      testWidgets('a ${tam.width.toInt()}×${tam.height.toInt()}: riel, contenido con tope de 1120 y sin desbordes',
          (WidgetTester tester) async {
        prepararReal(servidorDeElena());
        ventana(tester, tam.width, tam.height);
        await abrir(tester);
        expect(find.byType(RielEscritorio), findsOneWidget);
        final Finder seccion = find.ancestor(of: find.text('Tus sanes'), matching: find.byType(DecoratedBox)).first;
        expect(tester.getRect(seccion).width, lessThanOrEqualTo(anchoMaximoTrabajo));
        expect(tester.getRect(seccion).left, greaterThanOrEqualTo(anchoRiel));
        await tester.tap(find.descendant(of: find.byType(RielEscritorio), matching: find.text('Pagos')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.descendant(of: find.byType(RielEscritorio), matching: find.text('Sanes')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await cerrar(tester);
        await abrir(tester, '/san/s-1');
        expect(tester.takeException(), isNull);
        await cerrar(tester);
      });
    }

    testWidgets('nombres largos y un san de 20 personas a 1024×768', (WidgetTester tester) async {
      prepararReal(servidorDeElena(
        gente: 20,
        nombreLargo: 'San de diciembre de la familia y los amigos del barrio que se junta cada quincena',
      ));
      ventana(tester, 1024, 768);
      await abrir(tester);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
      await abrir(tester, '/san/s-1');
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Rosa Vidal'), findsWidgets);
      await cerrar(tester);
      await abrir(tester, '/san/s-2');
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('sin sanes, Pagos y Sanes vacíos a 1280×800', (WidgetTester tester) async {
      prepararReal(servidorConSesion(nombre: 'Julio', apellido: 'Abreu'));
      ventana(tester, 1280, 800);
      await abrir(tester, '/pagos');
      expect(find.text('Nada por ahora'), findsWidgets);
      await tester.tap(find.descendant(of: find.byType(RielEscritorio), matching: find.text('Sanes')));
      await tester.pumpAndSettle();
      expect(find.text('Aquí verás tus sanes'), findsOneWidget);
      expect(find.descendant(of: find.byType(RielEscritorio), matching: find.text('Julio A.')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });

  // Va al final: carga las letras reales (Plex y Fraunces) para medir como en el navegador; las pruebas de arriba
  // siguen midiendo con la letra de prueba.
  group('Acabado como la maqueta (letras reales)', () {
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

    /// Elena con su cuenta de transferencia a la vista y una cuota en la fecha de «Este mes».
    ServidorFalso servidorAcabado() {
      final ServidorFalso f = servidorDeElena();
      f.respuestasRpc['cuenta_para_pagar'] = <String, Object?>{
        'banco': 'Banco Ejemplo',
        'tipo': 'ahorro',
        'numero': '000-000000-1',
        'titular': 'Marisol Reyes',
        'documento': '',
        'forma_de_cobro': 'transferencia',
      };
      f.tablas['estado_cuotas']!.add(cuota('2030-02-15', 'f-2', 2, 'm-2', 'Elena Marte', 2000));
      return f;
    }

    /// El texto de [p] va en un solo renglón (su ancho natural cabe en su caja).
    bool unRenglon(RenderParagraph p) => p.getMaxIntrinsicWidth(double.infinity) <= p.size.width + 0.5;

    for (final Size tam in const <Size>[Size(1024, 768), Size(1440, 900)]) {
      final String t = '${tam.width.toInt()}×${tam.height.toInt()}';
      testWidgets('a $t: en el panel de Pagos ningún botón parte su texto y «Copiar» va junto a su dato',
          (WidgetTester tester) async {
        prepararReal(servidorAcabado());
        ventana(tester, tam.width, tam.height);
        await abrir(tester, '/pagos');
        expect(tester.takeException(), isNull);
        final Finder panel = find.byType(PantallaPagarReal);
        expect(panel, findsOneWidget);
        expect(find.descendant(of: panel, matching: find.text('Cobra por transferencia')), findsOneWidget);
        final Iterable<RenderParagraph> enBotones = tester.renderObjectList<RenderParagraph>(find.descendant(
          of: find.descendant(of: panel, matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton)),
          matching: find.byType(RichText),
        ));
        expect(enBotones, isNotEmpty);
        for (final RenderParagraph p in enBotones) {
          expect(unRenglon(p), isTrue, reason: '«${p.text.toPlainText()}» parte en dos líneas');
        }
        for (final String dato in <String>['Cuenta 000-000000-1', 'Monto RD\$2,000']) {
          final Rect r = tester.getRect(find.descendant(of: panel, matching: find.text(dato)));
          expect(unRenglon(tester.renderObject<RenderParagraph>(find.descendant(of: panel, matching: find.text(dato)))),
              isTrue, reason: dato);
          final bool junto = find
              .descendant(of: panel, matching: find.text('Copiar'))
              .evaluate()
              .map((Element e) => tester.getRect(find.byElementPredicate((Element x) => x == e)))
              .any((Rect c) => (c.center.dy - r.center.dy).abs() < 12 && c.left > r.left);
          expect(junto, isTrue, reason: '«Copiar» junto a $dato');
        }
        await cerrar(tester);
      });

      testWidgets('a $t: en «Ahora» «Pagar la del …» va en la misma fila que su monto',
          (WidgetTester tester) async {
        prepararReal(servidorAcabado());
        ventana(tester, tam.width, tam.height);
        await abrir(tester, '/san/s-1');
        expect(tester.takeException(), isNull);
        final List<Rect> botones = <Rect>[
          for (final Element e
              in find.ancestor(of: find.textContaining('Pagar la del'), matching: find.byType(FilledButton)).evaluate())
            tester.getRect(find.byElementPredicate((Element x) => x == e)),
        ];
        final List<Rect> montos = <Rect>[
          for (final Element e in find.text('RD\$2,000').evaluate())
            tester.getRect(find.byElementPredicate((Element x) => x == e)),
        ];
        expect(botones, isNotEmpty);
        expect(
          botones.any((Rect b) => montos.any((Rect m) => (b.center.dy - m.center.dy).abs() < 12 && b.left > m.right)),
          isTrue,
        );
        await cerrar(tester);
      });

      testWidgets('a $t: la ficha de cada san lleva el nombre en la letra de títulos', (WidgetTester tester) async {
        prepararReal(servidorAcabado());
        ventana(tester, tam.width, tam.height);
        await abrir(tester);
        expect(tester.takeException(), isNull);
        final Text nombre = tester.widget<Text>(
            find.descendant(of: find.byType(ResumenSanNumeros).first, matching: find.text('San de la oficina')));
        expect(nombre.style?.fontFamily, familiaTitulo);
        await cerrar(tester);
      });
    }

    testWidgets('a 1440×900: en «Miembros» la línea de cada persona va en un renglón', (WidgetTester tester) async {
      prepararReal(servidorAcabado());
      ventana(tester, 1440, 900);
      await abrir(tester, '/san/s-1');
      expect(tester.takeException(), isNull);
      final Finder miembros = find.ancestor(of: find.text('Miembros'), matching: find.byType(Column)).first;
      final Iterable<RenderParagraph> lineas = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .where((RenderParagraph p) => RegExp(r'^\d+ número').hasMatch(p.text.toPlainText()));
      expect(lineas, isNotEmpty);
      expect(lineas.any((RenderParagraph p) => p.text.toPlainText().contains('por fecha')), isTrue);
      for (final RenderParagraph p in lineas) {
        expect(unRenglon(p), isTrue, reason: p.text.toPlainText());
      }
      expect(miembros, findsOneWidget);
      await cerrar(tester);
    });
  });
}
