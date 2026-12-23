import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart' show datosDeCrear;
import 'package:misan/real/mensajes.dart';
import 'package:misan/servidor/modo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.44.0: cada san es en pesos o en dólares y cada importe se escribe con su moneda. Datos inventados.
void main() {
  group('moneda', () {
    test('dinero y Moneda.deCodigo', () {
      expect(dinero(3500, Moneda.dop), 'RD\$3,500');
      expect(dinero(100, Moneda.usd), 'US\$100');
      expect(pesos(1000000), 'RD\$1,000,000');
      expect(Moneda.deCodigo('USD'), Moneda.usd);
      expect(Moneda.deCodigo('DOP'), Moneda.dop);
      expect(Moneda.deCodigo(null), Moneda.dop);
      expect(Moneda.deCodigo('EUR'), Moneda.dop);
      expect(Moneda.usd.codigo, 'USD');
      expect(Moneda.usd.palabra, 'dólares');
      expect(Moneda.dop.palabra, 'pesos');
    });

    test('sumaDeMonedas: solo pesos, solo dólares, las dos y ninguna', () {
      expect(sumaDeMonedas(<Moneda, int>{Moneda.dop: 3500}), 'RD\$3,500');
      expect(sumaDeMonedas(<Moneda, int>{Moneda.usd: 100, Moneda.dop: 0}), 'US\$100');
      expect(sumaDeMonedas(<Moneda, int>{Moneda.usd: 100, Moneda.dop: 3500}), 'RD\$3,500 y US\$100');
      expect(sumaDeMonedas(<Moneda, int>{}), 'RD\$0');
    });

    test('al crear viaja la moneda del borrador', () {
      modoRealForzado = true;
      addTearDown(() => modoRealForzado = null);
      SanNuevo borrador(Moneda m) => SanNuevo(
            nombre: 'San de prueba',
            cuota: 100,
            participantes: 4,
            calendario: const Calendario(Frecuencia.mensual, <int>[15]),
            primerPago: DateTime(2030, 1, 15),
            organiza: yo,
            moneda: m,
          );
      expect(datosDeCrear(borrador(Moneda.usd))['moneda'], 'USD');
      expect(datosDeCrear(borrador(Moneda.dop))['moneda'], 'DOP');
    });

    test('el mensaje de invitación de un san en dólares dice «US\$»', () {
      final String t = mensajeInvitacionPersonal(
          nombre: 'Elsa', organiza: 'Berta', san: 'San de viaje', unidades: 1, cuota: 100, frecuencia: 'mensual',
          enlace: 'https://ejemplo.com/i', moneda: Moneda.usd);
      expect(t, contains('US\$100'));
      expect(t, isNot(contains('RD\$')));
    });
  });

  // ---------- en pantalla ----------

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Todo lo que está pintado, incluidos los montos en dos tamaños de letra.
  List<String> pintado(WidgetTester tester) => <String>[
        for (final RichText r in tester.widgetList<RichText>(find.byType(RichText))) r.text.toPlainText(),
      ];

  Map<String, Object?> cuota(String sanId, String fechaId, String miembroId, int debe) => <String, Object?>{
        'san_id': sanId, 'fecha_id': fechaId, 'n': 1, 'fecha': '2020-01-15', 'miembro_id': miembroId,
        'nombre': 'Ana Pérez', 'debe': debe, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0,
        'cuota_propia': 0, 'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
      };

  for (final String ruta in <String>['/san/s-1', '/pagos']) {
    testWidgets('un san en dólares pinta «US\$» y nunca «RD\$» en $ruta', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      f.tablas['sanes']!.single['moneda'] = 'USD';
      f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuota('s-1', 'f-1', 'm-2', 1000)];
      prepararReal(f);
      tester.view.physicalSize = const Size(390, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MisanApp(rutaInicial: ruta));
      await tester.pumpAndSettle();
      expect(pintado(tester).where((String t) => t.contains('US\$')), isNotEmpty);
      expect(pintado(tester).where((String t) => t.contains('RD\$')), isEmpty);
      await cerrar(tester);
    });
  }

  testWidgets('la invitación de un san en dólares pinta «US\$»', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'por_numeros',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 40,
        'numeros_por_fecha': 5,
        'tope_por_persona': 5,
        'organizadora': 'Berta Luna',
        'lugares_libres': 30,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
        'moneda': 'USD',
      }
    ];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    expect(find.text('Cobras US\$8,000 una vez'), findsOneWidget);
    expect(pintado(tester).where((String t) => t.contains('RD\$')), isEmpty);
    await cerrar(tester);
  });

  testWidgets('cuotas por pagar en un san en pesos y otro en dólares: las dos cifras, sin sumarlas',
      (WidgetTester tester) async {
    telefonoReal(tester);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']!.add(<String, Object?>{...filaSan(id: 's-2', nombre: 'San de viaje'), 'moneda': 'USD'});
    f.tablas['miembros']!.addAll(<Map<String, Object?>>[
      filaMiembro('m-8', 's-2', 'p-2', 'Berta Luna', 2, rol: 'organizadora'),
      filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1),
    ]);
    f.tablas['fechas']!.add(filaFecha('f-9', 's-2', 1, '2030-01-15'));
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('s-1', 'f-1', 'm-2', 1000),
      cuota('s-2', 'f-9', 'm-9', 100),
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(find.text('RD\$1,000 y US\$100'), findsOneWidget);
    expect(find.textContaining('2 cuotas por pagar'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- vigía ----------

  test('nadie escribe un importe sin decir su moneda', () {
    // Lo único con «RD$» escrito a mano: ejemplos inventados de la ayuda, el precio de MiSan Plus (siempre
    // en pesos), la lista de muestra para importar y la vista previa de un mensaje.
    const Map<String, List<String>> excepciones = <String, List<String>>{
      'lib/ayudas.dart': <String>['Por ejemplo:', r'RD\$199 al mes'],
      'lib/pantallas/reglas.dart': <String>['Con 4 números de', 'tu turno es de', 'entre tres personas'],
      'lib/pantallas/plus.dart': <String>[r'RD\$199'],
      'lib/pantallas/perfil.dart': <String>[r'RD\$199'],
      'lib/widgets/plus.dart': <String>[r'RD\$199'],
      'lib/pantallas/importar.dart': <String>[r'\tRD\$'],
      'lib/pantallas/real/whatsapp_bloque.dart': <String>['MiSan: mañana, viernes 25 dic'],
    };
    final RegExp llamada = RegExp(r'(?<![\w.])(rd|rdReal)\(');
    final RegExp simbolo = RegExp(r'RD\\?\$');
    final List<String> malos = <String>[];
    for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final String ruta = e.path.replaceAll('\\', '/');
      if (ruta == 'lib/moneda.dart') continue;
      final List<String> lineas = e.readAsLinesSync();
      for (int i = 0; i < lineas.length; i++) {
        final String l = lineas[i];
        if (l.trimLeft().startsWith('//')) continue;
        final bool permitida = (excepciones[ruta] ?? const <String>[]).any(l.contains);
        if (llamada.hasMatch(l) || (simbolo.hasMatch(l) && !permitida)) {
          malos.add('$ruta:${i + 1}: ${l.trim()}');
        }
      }
    }
    expect(malos, isEmpty);
  });
}
