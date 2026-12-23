import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/calculadora.dart' show errorDeCalculadora;
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show filasDeSan;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/cuadre_real.dart' show filasDelCuadreReal;
import 'package:misan/pantallas/real/division_real.dart' show textoCuentaNoDa;
import 'package:misan/real/exportar_real.dart' show filasDeSanReal;
import 'package:misan/pantallas/real/pagos_real.dart' show resumenDePagosReal;
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor_supabase.dart' show cabecerasDeLaApp;
import 'package:misan/version/version.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.44.0: lo que se ve de los sanes en dólares. Datos inventados.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta, {double alto = 2400}) async {
    prepararReal(f);
    tester.view.physicalSize = Size(390, alto);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder opcion(Moneda m) => find.byKey(ValueKey<String>('moneda-${m.codigo}'));

  bool marcada(WidgetTester tester, String nombre) => tester
      .widget<Semantics>(find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == nombre))
      .properties
      .selected!;

  List<String> pintado(WidgetTester tester) => <String>[
        for (final RichText r in tester.widgetList<RichText>(find.byType(RichText))) r.text.toPlainText(),
      ];

  List<Map<String, Object?>> llamadas(ServidorFalso f, String funcion) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == funcion) d.$2,
      ];

  const String pastilla = 'En dólares · US\$';

  testWidgets('el selector sale en pesos; en dólares cambian rótulo, ayuda y sugeridos, y crear manda USD',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['crear_san'] = 's-9';
    await abrir(tester, f, '/nuevo', alto: 1600);
    if (find.text('¿Qué quieres hacer?').evaluate().isNotEmpty) await tocarTexto(tester, 'Crear un san');
    await escribirCampo(tester, 'Nombre del san', 'San de viaje');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Sí, todos pagan y cobran igual');

    expect(marcada(tester, 'Pesos'), isTrue);
    expect(marcada(tester, 'Dólares'), isFalse);
    expect(find.text('Todos pagan y cobran en dólares. MiSan no convierte monedas.'), findsNothing);
    expect(find.text('RD\$5,000'), findsOneWidget);
    await escribirCampo(tester, 'Cuota en RD\$', '100');

    await tocar(tester, opcion(Moneda.usd));
    expect(marcada(tester, 'Dólares'), isTrue);
    expect(marcada(tester, 'Pesos'), isFalse);
    expect(find.text('Todos pagan y cobran en dólares. MiSan no convierte monedas.'), findsOneWidget);
    for (final String m in <String>['US\$50', 'US\$100', 'US\$200', 'US\$500']) {
      expect(find.text(m), findsOneWidget, reason: m);
    }
    expect(find.text('RD\$5,000'), findsNothing);
    // El número escrito se conserva.
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Cuota en US\$')).controller!.text, '100');

    await seguirPregunta(tester);
    await tocarTexto(tester, 'Quincenal');
    await seguirPregunta(tester);
    await seguirPregunta(tester); // primer pago
    await seguirPregunta(tester); // personas
    await tocarTexto(tester, 'Que lo sortee la app');
    if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) {
      await tocarTexto(tester, 'Directo a quien cobra');
    }
    if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('Cuota por persona'), findsOneWidget);
    expect(find.text('US\$100'), findsOneWidget);
    await tocarTexto(tester, 'Crear san');
    final Map<Object?, Object?> p = llamadas(f, 'crear_san').single['p']! as Map<Object?, Object?>;
    expect(p['moneda'], 'USD');
    expect(p['cuota'], 100);
    await cerrar(tester);
  });

  testWidgets('editar un san y pasarlo a dólares manda solo lo que cambió', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(<String, Object?>{
      ...filaSan(
          nombre: 'San Enero',
          modalidad: 'igual',
          estado: 'formando',
          organizadoraId: 'p-1',
          medios: false,
          dias: <int>[30],
          cupo: 10,
          numerosPorFecha: 1,
          tope: 1,
          primerPago: '2030-01-30'),
      'tope_personas': null,
      'pide_fecha': false,
    });
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    await abrir(tester, f, '/san/s-1');
    await tocar(tester, find.byTooltip('Más opciones'));
    await tocar(tester, find.text('Editar el san'));
    await tocar(tester, find.text('Cuota por persona'));
    await tocar(tester, opcion(Moneda.usd));
    await tester.enterText(find.byType(TextField), '100');
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Guardar y volver'));
    expect(find.text('US\$100'), findsOneWidget);
    await tocar(tester, find.text('Guardar cambios'));
    expect(llamadas(f, 'editar_san'), <Map<String, Object?>>[
      <String, Object?>{
        'p_san': 's-1',
        'p': <String, Object?>{'cuota': 100, 'moneda': 'USD'},
      },
    ]);
    await cerrar(tester);
  });

  testWidgets('la calculadora tiene el mismo selector', (WidgetTester tester) async {
    await abrir(tester, servidorConSesion(), '/calculadora', alto: 3000);
    expect(marcada(tester, 'Pesos'), isTrue);
    await tocar(tester, opcion(Moneda.usd));
    expect(find.widgetWithText(TextField, 'Cuota por número en US\$'), findsOneWidget);
    expect(pintado(tester).where((String t) => t.contains('US\$10,000')), isNotEmpty);
    expect(pintado(tester).where((String t) => t.contains('RD\$')).length, 1); // solo la opción «RD$» del selector
    await cerrar(tester);
  });

  Map<String, Object?> invitacion(Object? moneda, {Map<String, Object?> mas = const <String, Object?>{}}) =>
      <String, Object?>{
        'nombre': 'San de la familia',
        'modalidad': 'igual',
        'frecuencia': 'mensual',
        'dias': <int>[30],
        'primera_fecha': '2030-01-30',
        'cuota': moneda == null ? null : 100,
        'cupo': 6,
        'numeros_por_fecha': 1,
        'tope_por_persona': 1,
        'organizadora': 'Berta Luna',
        'lugares_libres': 4,
        'medios': false,
        'ganancia_pct': 0,
        'moneda': moneda,
        ...mas,
      };

  testWidgets('la invitación de un san en dólares lleva la pastilla', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion('USD')];
    await abrir(tester, f, '/u/ABCDEFGH');
    expect(find.text(pastilla), findsOneWidget);
    expect(find.textContaining('Cobras US\$600 una vez'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en pesos no sale la pastilla', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion('DOP')];
    await abrir(tester, f, '/u/ABCDEFGH');
    expect(find.text(pastilla), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con la moneda nula la invitación no pinta importes ni pastilla', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      invitacion(null, mas: <String, Object?>{'personal': true, 'para_nombre': 'Ana', 'numeros': 1, 'estado': 'activo'}),
    ];
    await abrir(tester, f, '/u/ABCDEFGH');
    expect(find.text('Organiza Berta Luna'), findsOneWidget);
    expect(find.text(pastilla), findsNothing);
    expect(pintado(tester).where((String t) => t.contains('RD\$') || t.contains('US\$')), isEmpty);
    await cerrar(tester);
  });

  Map<String, Object?> division(String moneda) => <String, Object?>{
        'id': 'd-1', 'san_id': 's-1', 'san_nombre': 'San de ejemplo', 'san_empezado': false, 'estado': 'esperando',
        'de_miembro_id': 'm-2', 'de_nombre': 'Ana', 'para_nombre': null, 'para_telefono': null, 'numeros': 0.5,
        'numeros_quedan': 0.5, 'cuota_a': 50, 'cuota_b': 50, 'llega_a': 100, 'llega_b': 100,
        'fecha_cobro': '2030-02-15', 'monto': null, 'devuelto': null, 'falta': null, 'acepta_persona': null,
        'acepta_organiza': null, 'mi_papel': 'me_invitan', 'puedo_responder': true, 'puedo_aprobar': false,
        'puedo_cancelar': false, 'puedo_pagar': false, 'creada': '2026-12-09T10:00:00Z', 'resuelta': null,
        'clave': 'ABCDEFGHJKLM', 'moneda': moneda,
      };

  for (final Moneda m in Moneda.values) {
    testWidgets('la división de un número en ${m.palabra}: pastilla solo en dólares', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_division'] = <Map<String, Object?>>[division(m.codigo)];
      await abrir(tester, f, '/d/ABCDEFGHJKLM');
      expect(find.text(pastilla), m == Moneda.usd ? findsOneWidget : findsNothing);
      expect(find.textContaining('Pagarías ${m.escribe(50)} cada fecha'), findsOneWidget);
      await cerrar(tester);
    });
  }

  testWidgets('cuotas por pagar en las dos monedas no se desbordan a 390 de ancho', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']!.add(<String, Object?>{...filaSan(id: 's-2', nombre: 'San de viaje'), 'moneda': 'USD'});
    f.tablas['miembros']!.addAll(<Map<String, Object?>>[
      filaMiembro('m-8', 's-2', 'p-2', 'Berta Luna', 2, rol: 'organizadora'),
      filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1),
    ]);
    f.tablas['fechas']!.add(filaFecha('f-9', 's-2', 1, '2030-01-15'));
    Map<String, Object?> cuota(String san, String fecha, String miembro, int debe) => <String, Object?>{
          'san_id': san, 'fecha_id': fecha, 'n': 1, 'fecha': '2020-01-15', 'miembro_id': miembro,
          'nombre': 'Ana Pérez', 'debe': debe, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0,
          'cuota_propia': 0, 'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
        };
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('s-1', 'f-1', 'm-2', 3500000),
      cuota('s-2', 'f-9', 'm-9', 100000),
    ];
    await abrir(tester, f, '/inicio', alto: 844);
    expect(find.text('RD\$3,500,000 y US\$100,000'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  test('el Excel de un san en dólares dice la moneda en los importes; en pesos queda como estaba', () {
    San san(Moneda m) => sanEnFormacion(SanNuevo(
          nombre: 'San de prueba',
          cuota: 100,
          participantes: 4,
          calendario: const Calendario(Frecuencia.mensual, <int>[15]),
          primerPago: DateTime(2030, 1, 15),
          organiza: yo,
          moneda: m,
        ));
    expect(filasDeSan(san(Moneda.usd)).first, containsAll(<String>['Paga por fecha (US\$)', 'Cobra en total (US\$)']));
    expect(filasDeSan(san(Moneda.dop)).first, containsAll(<String>['Paga por fecha', 'Cobra en total']));
    final List<String> celdas = filasDeSanReal(san(Moneda.usd)).expand((List<String> f) => f).toList();
    expect(celdas, containsAll(<String>['Cuota por número (US\$)', 'Cobra en total (US\$)', 'Debe (US\$)']));
    expect(filasDelCuadreReal(const <Never>[], moneda: Moneda.usd).first, contains('Pagado (US\$)'));
    expect(filasDelCuadreReal(const <Never>[], moneda: Moneda.dop).first, contains('Pagado'));
  });

  test('de un san desconocido no se escribe «RD\$»', () {
    expect(monedaDe('san-que-no-existe'), isNull);
    expect(dineroDe('san-que-no-existe', 1500), '1,500');
    expect(sumaDeMonedas(<Moneda?, int>{null: 1500}), '1,500');
  });

  test('lo de un san desconocido va al final y sin símbolo', () {
    expect(sumaDeMonedas(<Moneda?, int>{null: 100}), '100');
    expect(sumaDeMonedas(<Moneda?, int>{null: 100, Moneda.dop: 3500}), 'RD\$3,500 y 100');
    expect(sumaDeMonedas(<Moneda?, int>{null: 100, Moneda.usd: 50, Moneda.dop: 3500}), 'RD\$3,500 y US\$50 y 100');
  });

  testWidgets('una cuota de un san que no está en la lista no revienta ni se pinta con «RD\$»', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['miembros']!.add(filaMiembro('m-9', 's-x', 'p-1', 'Ana Pérez', 1));
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-x', 'fecha_id': 'f-x', 'n': 1, 'fecha': '2020-01-15', 'miembro_id': 'm-9',
        'nombre': 'Ana Pérez', 'debe': 500, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0,
        'cuota_propia': 0, 'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
      },
    ];
    await abrir(tester, f, '/inicio');
    // El san no vino en la lista, pero se da por «en marcha» para que su cuota entre en la cuenta.
    sanesReales.estadoDe['s-x'] = 'activo';
    sanesReales.cambio();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(resumenDePagosReal().total, <Moneda?, int>{null: 500});
    expect(find.text('500'), findsOneWidget);
    expect(pintado(tester).where((String t) => t.contains('RD\$500')), isEmpty);
    await cerrar(tester);
  });

  test('los mensajes dicen «dólares» donde decían «pesos»', () {
    expect(errorDeCalculadora(10, null, moneda: Moneda.usd), 'Pon la cuota por número, en dólares.');
    expect(errorDeCalculadora(10, null, moneda: Moneda.dop), 'Pon la cuota por número, en pesos.');
    expect(textoCuentaNoDa(Moneda.usd), contains('no da dólares enteros'));
  });

  test('cada petición lleva la versión en «x-misan-app»', () {
    expect(cabecerasDeLaApp, <String, String>{'x-misan-app': versionCorta});
    expect(File('lib/servidor/servidor_supabase.dart').readAsStringSync(), contains('headers: cabecerasDeLaApp'));
  });
}
