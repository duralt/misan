import 'dart:convert' show jsonDecode, utf8;
import 'dart:io' show File;
import 'dart:math' show Random, min;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show archivosDescargados;
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/idioma.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/reparto.dart';
import 'package:misan/real/detalle_cobro.dart' show EstadoDeAporte;
import 'package:misan/real/exportar_real.dart';
import 'package:misan/real/reparto_real.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/grupo.dart' show Fila;
import 'package:misan/xlsx/escribir_xlsx.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.46.0: «¿Quién le paga a quién?» y la regla de un solo pago por persona. Datos inventados.
List<List<List<int>>> _plan(List<int> deudas, List<int> netos) => <List<List<int>>>[
      for (final List<ParteDeReparto> p in repartoUnPago(deudas, netos))
        <List<int>>[for (final ParteDeReparto t in p) <int>[t.cobrador, t.monto]],
    ];

/// Cada pagador con un solo pago: `_uno([0, 3], [0, 2])`.
List<List<List<int>>> _uno(List<List<int>> l) => <List<List<int>>>[for (final List<int> x in l) <List<int>>[x]];

/// Fuerza bruta: la primera asignación exacta en orden lexicográfico (o nula).
List<int>? _primeroLex(List<int> deudas, List<int> netos) {
  final List<int> falta = List<int>.of(netos);
  final List<int> r = <int>[];
  bool baja(int i) {
    if (i == deudas.length) return true;
    for (int j = 0; j < netos.length; j++) {
      if (falta[j] < deudas[i]) continue;
      falta[j] -= deudas[i];
      r.add(j);
      if (baja(i + 1)) return true;
      r.removeLast();
      falta[j] += deudas[i];
    }
    return false;
  }

  return baja(0) ? r : null;
}

Map<String, Object?> _fila(String cobra, String cobraNombre, int neto, String de, String deNombre, int monto,
        {String estado = 'falta', String via = 'directo', String fecha = 'f-1', int n = 1, String dia = '2030-01-15'}) =>
    <String, Object?>{
      'fecha_id': fecha,
      'n': n,
      'fecha': dia,
      'cobra_id': cobra,
      'cobra_nombre': cobraNombre,
      'cobra_numeros': 2,
      'cobra_neto': neto,
      'neto_de_la_fecha': neto,
      'de_miembro_id': de,
      'de_nombre': deNombre,
      'monto': monto,
      'via': via,
      'estado': estado,
      'cuando': null,
      'sin_app': false,
      'ord': 0,
    };

List<Map<String, Object?>> _filasDelServidor() => <Map<String, Object?>>[
      _fila('m-1', 'Berta L.', 2000, 'm-2', 'Ana P.', 1000, estado: 'confirmado'),
      _fila('m-1', 'Berta L.', 2000, 'm-3', 'Carlos R.', 500, estado: 'por_confirmar'),
      _fila('m-1', 'Berta L.', 2000, 'm-4', 'Dora S.', 500),
    ];

ServidorFalso _sanDondeOrganizo() {
  final ServidorFalso f = servidorConSesion();
  ponerSanDeEjemplo(f);
  f.tablas['sanes']!.single['organizadora_id'] = 'p-1';
  f.tablas['miembros']![0]['rol'] = 'miembro';
  f.tablas['miembros']![1]['rol'] = 'organizadora';
  f.respuestasRpc['reparto_del_san'] = _filasDelServidor();
  return f;
}

Future<void> _cerrar(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 9));
}

/// Entra al san como quien organiza y toca la fila de «Ahora».
Future<void> _abrirReparto(WidgetTester tester) async {
  await _abrir(tester, '/san/s-1');
  await tester.tap(find.text('Ahora'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('¿Quién le paga a quién?'));
  await tester.pumpAndSettle();
}

Future<void> _abrir(WidgetTester tester, String ruta) async {
  await tester.pumpWidget(MisanApp(rutaInicial: ruta));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void _pantalla(WidgetTester tester, Size talla) {
  tester.view.physicalSize = talla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String _crudo(Uint8List b) => utf8.decode(b, allowMalformed: true);

void main() {
  group('la regla: los 8 casos del diseño', () {
    final Map<String, (List<int>, List<int>, List<List<List<int>>>)> casos =
        <String, (List<int>, List<int>, List<List<List<int>>>)>{
      'A': (<int>[3, 2, 1, 1], <int>[7], _uno(<List<int>>[[0, 3], [0, 2], [0, 1], [0, 1]])),
      'B': (<int>[5, 4, 3, 3, 2, 2, 1], <int>[12, 8],
          _uno(<List<int>>[[0, 5], [0, 4], [0, 3], [1, 3], [1, 2], [1, 2], [1, 1]])),
      'C': (<int>[6, 5, 5, 4, 4, 3, 3], <int>[15, 15],
          _uno(<List<int>>[[0, 6], [0, 5], [1, 5], [0, 4], [1, 4], [1, 3], [1, 3]])),
      'D': (<int>[2, 2, 2, 2, 1, 1, 1, 1], <int>[6, 4, 2],
          _uno(<List<int>>[[0, 2], [0, 2], [0, 2], [1, 2], [1, 1], [1, 1], [2, 1], [2, 1]])),
      'E': (<int>[2, 2, 2], <int>[3, 3], <List<List<int>>>[
        <List<int>>[<int>[0, 2]],
        <List<int>>[<int>[0, 1], <int>[1, 1]],
        <List<int>>[<int>[1, 2]],
      ]),
      'F': (<int>[10, 5, 5, 4, 3, 3, 2, 2, 1, 1, 1, 1, 1, 1], <int>[18, 13, 9],
          _uno(<List<int>>[
            [0, 10], [0, 5], [1, 5], [1, 4], [0, 3], [1, 3], [2, 2], [2, 2], [1, 1], [2, 1], [2, 1], [2, 1], [2, 1], [2, 1]
          ])),
      'G': (<int>[3, 2], <int>[4], <List<List<int>>>[
        <List<int>>[<int>[0, 3]],
        <List<int>>[<int>[0, 1]],
      ]),
      'H': (<int>[4, 3, 3, 2, 2, 2], <int>[8, 8],
          _uno(<List<int>>[[0, 4], [1, 3], [1, 3], [0, 2], [0, 2], [1, 2]])),
    };
    for (final MapEntry<String, (List<int>, List<int>, List<List<List<int>>>)> c in casos.entries) {
      test('caso ${c.key}', () => expect(_plan(c.value.$1, c.value.$2), c.value.$3));
    }

    test('en casos chicos al azar es la primera asignación exacta y siempre cuadra', () {
      final Random r = Random(7);
      for (int k = 0; k < 1500; k++) {
        final List<int> deudas = <int>[for (int i = 0, n = 1 + r.nextInt(8); i < n; i++) 1 + r.nextInt(5)]
          ..sort((int a, int b) => b - a);
        final int total = deudas.fold(0, (int a, int b) => a + b);
        final int m = min(1 + r.nextInt(4), total);
        final Set<int> cortes = <int>{0, total};
        while (cortes.length < m + 1) {
          cortes.add(1 + r.nextInt(total - 1));
        }
        final List<int> c = cortes.toList()..sort();
        final List<int> netos = <int>[for (int i = 0; i < m; i++) c[i + 1] - c[i]]..sort((int a, int b) => b - a);
        final List<List<ParteDeReparto>> plan = repartoUnPago(deudas, netos);
        final List<int>? lex = _primeroLex(deudas, netos);
        if (lex != null) {
          expect(<int>[for (final List<ParteDeReparto> p in plan) p.single.cobrador], lex, reason: '$deudas $netos');
        }
        final List<int> recibe = List<int>.filled(m, 0);
        for (int i = 0; i < plan.length; i++) {
          expect(plan[i].fold(0, (int a, ParteDeReparto t) => a + t.monto), deudas[i]);
          for (final ParteDeReparto t in plan[i]) {
            recibe[t.cobrador] += t.monto;
          }
        }
        expect(recibe, netos, reason: '$deudas');
      }
    });

    test('si las sumas no coinciden o no hay cobradores, sale el voraz', () {
      expect(_plan(<int>[3, 2], <int>[2, 2]), <List<List<int>>>[
        <List<int>>[<int>[0, 2], <int>[1, 1]],
        <List<int>>[<int>[1, 1]],
      ]);
      expect(repartoUnPago(<int>[1], <int>[]).single, isEmpty);
    });
  });

  group('FilaReparto', () {
    test('se arma con el JSON del servidor', () {
      final FilaReparto f = FilaReparto.deFila(
          _fila('m-1', 'Berta L.', 2000, 'm-2', 'Ana P.', 1000, estado: 'por_confirmar', via: 'organizadora'))!;
      expect((f.fechaId, f.n, f.fecha, f.cobraId, f.cobraNombre), ('f-1', 1, DateTime(2030, 1, 15), 'm-1', 'Berta L.'));
      expect((f.cobraNumeros, f.cobraNeto, f.deMiembroId, f.deNombre, f.monto), (2, 2000, 'm-2', 'Ana P.', 1000));
      expect(f.porOrganizadora, isTrue);
      expect(f.estado, EstadoDeAporte.porConfirmar);
      expect(FilaReparto.deFila(<String, Object?>{'estado': 'otra'}), isNull);
    });

    test('los números de quien cobra llegan con medios', () {
      for (final (Object, String) c in <(Object, String)>[
        (0.5, 'medio número'),
        (1.5, '1½ números'),
        ('1.5', '1½ números'),
        (1.0, '1 número'),
        (2, '2 números'),
      ]) {
        final Map<String, Object?> fila = _fila('m-1', 'Berta L.', 500, 'm-2', 'Ana P.', 500)..['cobra_numeros'] = c.$1;
        expect(numerosDeQuienCobra(FilaReparto.deFila(fila)!.cobraNumeros), c.$2, reason: '${c.$1}');
      }
    });

    test('pide la fecha y devuelve nulo si el servidor no tiene la función', () async {
      final ServidorFalso falso = _sanDondeOrganizo();
      prepararReal(falso);
      expect((await repartoDelSanReal('s-1', fechaId: 'f-1'))!.length, 3);
      expect(falso.datosRpc.last.$2, <String, Object?>{'p_san': 's-1', 'p_fecha': 'f-1'});
      falso.alLlamar = (String f, Map<String, Object?> d) =>
          throw ErrorDeServidor('no existe', funcionNoExiste: true);
      expect(await repartoDelSanReal('s-1'), isNull);
    });
  });

  test('el texto de compartir: por cobrador, sin estados', () {
    final List<BloqueReparto> bloques = bloquesDeReparto(<FilaReparto>[
      for (final Map<String, Object?> f in <Map<String, Object?>>[
        ..._filasDelServidor(),
        _fila('m-5', 'Elsa M.', 700, 'm-6', 'Gil S.', 700),
      ])
        FilaReparto.deFila(<String, Object?>{...f, 'neto_de_la_fecha': 2700})!,
    ]);
    expect(repartoCuadra(bloques), isTrue);
    final Moneda m = Moneda.dop;
    expect(
      textoRepartoParaCompartir(san: 'San de ejemplo', fecha: DateTime(2030, 1, 15), bloques: bloques, moneda: m),
      'San de ejemplo · Martes 15 de enero\n'
      '¿Quién le paga a quién?\n'
      '\n'
      'Cobra Berta L.: ${m.escribe(2000)}\n'
      '• Ana P.: ${m.escribe(1000)}\n'
      '• Carlos R.: ${m.escribe(500)}\n'
      '• Dora S.: ${m.escribe(500)}\n'
      '\n'
      'Cobra Elsa M.: ${m.escribe(700)}\n'
      '• Gil S.: ${m.escribe(700)}',
    );
    expect(textoQuienesLePagan(11, 4), 'Le pagan 11 personas · 4 ya pagaron');
    expect(textoQuienesLePagan(1, 0), 'Le paga 1 persona · ninguna ha pagado');
    expect(textoQuienesLePagan(3, 3), 'Le pagan 3 personas · todas pagaron');
  });

  group('«Cuadra»', () {
    List<BloqueReparto> bloques(List<Map<String, Object?>> filas, int netoDeLaFecha) =>
        bloquesDeReparto(<FilaReparto>[
          for (final Map<String, Object?> f in filas)
            FilaReparto.deFila(<String, Object?>{...f, 'neto_de_la_fecha': netoDeLaFecha})!,
        ]);

    test('por cobrador y por la fecha entera', () {
      expect(repartoCuadra(bloques(_filasDelServidor(), 2000)), isTrue);
      // A un bloque le falta dinero.
      expect(repartoCuadra(bloques(_filasDelServidor().sublist(1), 2000)), isFalse);
    });

    test('un cobrador sin ninguna fila no pasa por cuadrado', () {
      expect(repartoCuadra(bloques(_filasDelServidor(), 2700)), isFalse);
    });

    test('en la maqueta el total sale de los cobros y las cuotas', () {
      final San san = contabilidad;
      for (int i = 0; i < san.cobros.length; i++) {
        expect(netoDeLaFechaDeMaqueta(san, i),
            repartoDeFecha(san, i).fold(0, (int a, Transferencia t) => a + t.monto), reason: 'fecha $i');
      }
    });

    testWidgets('la pantalla dice que no cuadra', (WidgetTester tester) async {
      final ServidorFalso f = _sanDondeOrganizo();
      f.respuestasRpc['reparto_del_san'] = <Object?>[
        for (final Map<String, Object?> x in _filasDelServidor()) <String, Object?>{...x, 'neto_de_la_fecha': 2700},
      ];
      prepararReal(f);
      _pantalla(tester, const Size(390, 2400));
      await _abrirReparto(tester);
      expect(find.text('No cuadra: revisa los números del san'), findsOneWidget);
      expect(find.textContaining('Cuadra · '), findsNothing);
      await _cerrar(tester);
    });
  });

  group('errores y carga', () {
    test('lista vacía es vacía; lo que no es lista o viene incompleto es un error', () async {
      final ServidorFalso falso = _sanDondeOrganizo();
      prepararReal(falso);
      falso.respuestasRpc['reparto_del_san'] = <Object?>[];
      expect(await repartoDelSanReal('s-1'), isEmpty);
      for (final Object? mala in <Object?>[
        null,
        'hola',
        <String, Object?>{},
        <Object?>['fila'],
        for (final String campo in <String>[
          'fecha_id', 'cobra_id', 'de_miembro_id', 'monto', 'cobra_neto', 'neto_de_la_fecha'
        ])
          <Object?>[_filasDelServidor().first..remove(campo)],
      ]) {
        falso.respuestasRpc['reparto_del_san'] = mala;
        await expectLater(repartoDelSanReal('s-1'), throwsA(isA<ErrorDeServidor>()), reason: '$mala');
      }
    });

    testWidgets('si la lectura falla: se llama una vez, sale el error y «Reintentar»', (WidgetTester tester) async {
      final ServidorFalso f = _sanDondeOrganizo();
      f.alLlamar = (String funcion, Map<String, Object?> d) {
        if (funcion == 'reparto_del_san') throw StateError('roto');
      };
      prepararReal(f);
      _pantalla(tester, const Size(390, 2400));
      await _abrirReparto(tester);
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      int veces() => f.llamadas.where((String l) => l == 'rpc:reparto_del_san').length;
      expect(veces(), 1);
      expect(find.text('Algo salió mal. Inténtalo otra vez.'), findsOneWidget);
      expect(find.text('En esta fecha nadie le paga a nadie'), findsNothing);
      f.alLlamar = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(veces(), 2);
      expect(find.text('Berta L. · 2 números'), findsOneWidget);
      await _cerrar(tester);
    });

    testWidgets('«Compartir» abre la hoja de WhatsApp con el mensaje', (WidgetTester tester) async {
      prepararReal(_sanDondeOrganizo());
      _pantalla(tester, const Size(390, 2400));
      await _abrirReparto(tester);
      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();
      expect(find.text('Abrir WhatsApp'), findsOneWidget);
      expect(find.text('Copiar mensaje'), findsOneWidget);
      expect(find.textContaining('Cobra Berta L.'), findsOneWidget);
      await _cerrar(tester);
    });
  });

  group('maqueta', () {
    testWidgets('cada pagador sale una sola vez, cuadra, «Ver las otras» y pasar de fecha', (WidgetTester tester) async {
      _pantalla(tester, const Size(390, 20000));
      await _abrir(tester, '/reparto');
      expect(find.text('¿Quién le paga a quién?'), findsOneWidget);
      expect(find.textContaining('Cuadra · '), findsOneWidget);
      expect(find.textContaining('Ver las otras '), findsWidgets);
      while (find.textContaining('Ver las otras ').evaluate().isNotEmpty) {
        await tester.tap(find.textContaining('Ver las otras ').first);
        await tester.pump();
      }
      final San san = contabilidad;
      final List<Transferencia> plan = repartoDeFecha(san, san.proximaFecha);
      final List<Fila> filas = <Fila>[
        for (final Widget w in tester.widgetList(find.byWidgetPredicate(
            (Widget w) => w is Fila && w.key.toString().contains('reparto-'))))
          w as Fila,
      ];
      expect(filas.length, plan.length);
      expect(<String>{for (final Fila f in filas) f.key.toString().split('-').last}.length, filas.length);
      expect(find.text(fechaLarga(san.fechasCobro[san.proximaFecha])), findsOneWidget);
      await tester.tap(find.byTooltip('Fecha siguiente'));
      await tester.pump();
      expect(find.text(fechaLarga(san.fechasCobro[san.proximaFecha + 1])), findsOneWidget);
      expect(find.textContaining('Fecha ${san.proximaFecha + 2} de ${san.nFechas}'), findsOneWidget);
      await tester.tap(find.text('Compartir'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await _cerrar(tester);
    });

    test('en todas las fechas, cada cobrador recibe justo lo que le falta', () {
      for (int i = 0; i < contabilidad.cobros.length; i++) {
        expect(repartoCuadra(bloquesDeReparto(repartoDeMaqueta(contabilidad, i))), isTrue, reason: 'fecha $i');
      }
    });

    test('el Excel trae la segunda hoja y la primera se vuelve a importar igual', () {
      final Uint8List con = exportarXlsx(contabilidad);
      expect(_crudo(con), contains('<sheet name="Quién le paga a quién" sheetId="2"'));
      expect(tablaDeXlsx(con), tablaDeXlsx(escribirXlsx(filasDeSan(contabilidad), hoja: 'San')));
      expect(leerTabla(tablaDeXlsx(con)).filas.length, contabilidad.participaciones.length);
      final List<List<String>> r = filasDeReparto(contabilidad);
      expect(r.first, <String>['Fecha', 'Cobra', 'Le paga', 'Monto']);
      expect(r.length - 1, <int>[
        for (int i = 0; i < contabilidad.cobros.length; i++) repartoDeFecha(contabilidad, i).length,
      ].fold<int>(0, (int a, int b) => a + b));
    });
  });

  group('conectado', () {
    testWidgets('quien organiza entra desde «Ahora» y ve el reparto del servidor', (WidgetTester tester) async {
      final ServidorFalso f = _sanDondeOrganizo();
      prepararReal(f);
      _pantalla(tester, const Size(390, 2400));
      await _abrir(tester, '/san/s-1');
      await tester.tap(find.text('Ahora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('¿Quién le paga a quién?'));
      await tester.pumpAndSettle();
      expect(find.text('Martes 15 de enero'), findsOneWidget);
      expect(find.text('Fecha 1 de 2 · cobra 1 persona'), findsOneWidget);
      expect(find.text('Berta L. · 2 números'), findsOneWidget);
      expect(find.text('Le pagan 3 personas · 1 ya pagó'), findsOneWidget);
      expect(find.text('Pagó'), findsOneWidget);
      expect(find.text('Por confirmar'), findsOneWidget);
      expect(find.text('Falta'), findsOneWidget);
      expect(find.textContaining('en 3 pagos'), findsOneWidget);
      f.respuestasRpc['reparto_del_san'] = <Object?>[];
      await tester.tap(find.byTooltip('Fecha siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('En esta fecha nadie le paga a nadie'), findsOneWidget);
      expect(f.datosRpc.last.$2['p_fecha'], 'f-2');
      await _cerrar(tester);
    });

    testWidgets('quien solo participa no ve la fila', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      prepararReal(f);
      _pantalla(tester, const Size(390, 2400));
      await _abrir(tester, '/san/s-1');
      await tester.tap(find.text('Ahora'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quién le paga a quién?'), findsNothing);
      await _cerrar(tester);
    });

    testWidgets('el Excel de quien organiza trae la hoja; sin la función, sale sin ella', (WidgetTester tester) async {
      final ServidorFalso f = _sanDondeOrganizo();
      prepararReal(f);
      archivosDescargados.clear();
      olvidarExportacionesReal();
      await _abrir(tester, '/san/s-1');
      await tester.pumpAndSettle();
      final BuildContext contexto = tester.element(find.byType(Scaffold).first);
      final San san = sanPorId('s-1')!;
      await exportarSanReal(contexto, san);
      await tester.pump();
      final Uint8List con = archivosDescargados.single.bytes;
      expect(_crudo(con), contains('<sheet name="Quién le paga a quién" sheetId="2"'));
      expect(_crudo(con), contains('Carlos R.'));
      expect(tablaDeXlsx(con), tablaDeXlsx(exportarSanRealXlsx(san)));

      f.alLlamar = (String funcion, Map<String, Object?> d) {
        if (funcion == 'reparto_del_san') throw ErrorDeServidor('no existe', funcionNoExiste: true);
      };
      olvidarExportacionesReal();
      await exportarSanReal(contexto, san);
      await tester.pump();
      expect(_crudo(archivosDescargados.last.bytes), isNot(contains('sheetId="2"')));
      expect(find.text('El Excel salió sin la hoja de quién le paga a quién. Vuelve a intentarlo.'), findsOneWidget);
      await _cerrar(tester);
    });
  });

  group('sin desbordes en pantalla estrecha y con letra grande', () {
    tearDown(() => fijarIdiomaParaPruebas(Idioma.es));
    for (final Idioma idioma in <Idioma>[Idioma.es, Idioma.en, Idioma.fr]) {
      for (final double letra in <double>[1.0, 2.0]) {
        testWidgets('${idioma.codigo}, letra $letra', (WidgetTester tester) async {
          fijarIdiomaParaPruebas(idioma,
              catalogo: idioma == Idioma.es
                  ? null
                  : (jsonDecode(File('assets/idiomas/${idioma.codigo}.json').readAsStringSync()) as Map<String, Object?>)
                      .cast<String, String>());
          _pantalla(tester, const Size(320, 568));
          tester.platformDispatcher.textScaleFactorTestValue = letra;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _abrir(tester, '/reparto');
          for (int i = 0; i < 12; i++) {
            await tester.drag(find.byType(ListView).first, const Offset(0, -400));
            await tester.pump();
          }
          expect(tester.takeException(), isNull);
          await _cerrar(tester);
        });
      }
    }
  });
}
