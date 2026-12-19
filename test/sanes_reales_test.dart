import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/widgets/tarjeta_san.dart' show TarjetaSan;
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/conectado.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/modo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Future<void> pestana(WidgetTester tester, String nombre) async {
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(nombre)));
    await tester.pumpAndSettle();
  }

  /// Textos de los sanes de muestra que nunca deben salir en el modo real.
  const List<String> deMuestra = <String>[
    'San de la oficina',
    'San familiar',
    'San de Contabilidad',
    'San del barrio',
    'San de la cooperativa',
    'Yokasta',
    'Carolina M.',
    'Demostración',
  ];

  void sinMuestra() {
    for (final String t in deMuestra) {
      expect(find.textContaining(t), findsNothing, reason: t);
    }
  }

  group('hidratación', () {
    test('las filas del servidor dan el San del modelo: fechas, quién cobra, medios y cuentas', () {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      modoRealForzado = true;
      addTearDown(() => modoRealForzado = null);
      final Miembro ana = miembroReal(id: 'p-1', nombre: 'Ana Pérez');
      final List<San> sanes = armarSanes(
        sanes: f.tablas['sanes']!,
        miembros: f.tablas['miembros']!,
        fechas: f.tablas['fechas']!,
        cobros: f.tablas['cobros']!,
        personaId: 'p-1',
        yoMismo: ana,
      );
      expect(sanes, hasLength(1));
      final San s = sanes.single;
      expect(s.id, 's-1');
      expect(s.nombre, 'San de ejemplo');
      expect(s.rol, Rol.participas);
      expect(s.escala, 2);
      expect(s.porNumeros, isTrue);
      expect(s.valorNumero, 1000);
      expect(s.numerosPorFecha, 4); // 2 números = 4 medios
      expect(s.totalNumeros, 8);
      expect(s.nFechas, 2);
      expect(s.cobroPorNumero, 2000);
      // Las fechas en su orden (llegaron al revés).
      expect(s.fechasCobro, <DateTime>[DateTime(2030, 1, 15), DateTime(2030, 2, 15)]);
      // Quien organiza es Berta, la de la fila «organizadora».
      expect(s.organizadora.nombre, 'Berta Luna');
      expect(s.organizadora.corto, 'Berta L.');
      // Yo soy la misma persona en el san.
      expect(identical(s.participaciones[1].miembro, ana), isTrue);
      expect(s.numerosDe(ana), 2); // 1 número = 2 medios
      expect(s.cuotaDe(ana), 1000);
      expect(s.cobroDe(ana), 2000);
      expect(s.cobroDe(s.organizadora), 4000);
      // Enero cobra Berta (2 números); febrero, Ana (1), Carlos (½) y Dora (½).
      expect(s.cobros[0].map((Cobro c) => '${c.miembro.corto}:${c.numeros}').toList(), <String>['Berta L.:4']);
      expect(s.cobros[1].map((Cobro c) => '${c.miembro.corto}:${c.numeros}').toList(),
          <String>['Ana P.:2', 'Carlos R.:1', 'Dora S.:1']);
      final Miembro carlos = s.cobros[1][1].miembro;
      expect(s.cobroDe(carlos), 1000);
      expect(s.recibeViaDe(carlos), PagoVia.organizadora);
      expect(s.entregadas, <bool>[false, false]);
    });

    test('quien organiza es yo cuando la fila «organizadora» es mía; quien rechazó no cuenta', () {
      final Miembro ana = miembroReal(id: 'p-1', nombre: 'Ana Pérez');
      final List<San> sanes = armarSanes(
        sanes: <Map<String, Object?>>[
          filaSan(organizadoraId: 'p-1', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null, medios: false, gananciaPct: 5),
        ],
        miembros: <Map<String, Object?>>[
          filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
          filaMiembro('m-2', 's-1', null, 'Elsa Mora', 1, estado: 'invitado'),
          filaMiembro('m-3', 's-1', null, 'Félix Paz', 1, estado: 'rechazo'),
        ],
        fechas: const <Map<String, Object?>>[],
        cobros: const <Map<String, Object?>>[],
        personaId: 'p-1',
        yoMismo: ana,
      );
      final San s = sanes.single;
      expect(s.rol, Rol.administras);
      expect(identical(s.organizadora, ana), isTrue);
      expect(s.modalidad, ModalidadSan.igual);
      expect(s.participaciones.map((Participacion p) => p.miembro.nombre).toList(), <String>['Ana Pérez', 'Elsa Mora']);
      expect(s.numeros, 3);
      expect(s.topeNumeros, 3);
      expect(s.gananciaPct, 5);
      expect(s.fechasCobro, isEmpty);
      expect(s.cobros, isEmpty);
    });

    test('números del servidor como texto o decimal', () {
      expect(unidadesDe(0.5, 2), 1);
      expect(unidadesDe('1.0', 2), 2);
      expect(unidadesDe(3, 1), 3);
      expect(cortoDe('Ana'), 'Ana');
      expect(cortoDe('  ana  maría pérez '), 'ana M.');
    });
  });

  group('pantallas con datos reales', () {
    testWidgets('Sanes enseña la tarjeta de la maqueta y abre la pantalla del san con gente y fechas',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester);
      await pestana(tester, 'Sanes');
      expect(find.text('San de ejemplo'), findsOneWidget);
      // 0.37.0: la tarjeta del teléfono: el estado en su píldora, el rol y la gente, y en qué fecha cobro yo.
      // 0.41.0: «Participas» (sin «Por números») y «En marcha» ya no va en píldora (F52/F53).
      expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('Participas')), findsOneWidget);
      expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('En marcha')), findsNothing);
      expect(find.text('Tú cobras en la 2'), findsOneWidget);
      sinMuestra();
      await tester.tap(find.text('San de ejemplo'));
      await tester.pumpAndSettle();
      // La pantalla de la maqueta, con lo del servidor.
      expect(find.text('Cobros'), findsWidgets);
      expect(find.textContaining('Berta L.'), findsWidgets);
      expect(find.textContaining('Ana P.'), findsWidgets);
      // «Próxima» en la tarjeta de la fecha y en la leyenda de la ronda (F3).
      expect(find.text('Próxima'), findsNWidgets(2));
      expect(find.text('Cobrada y confirmada'), findsNothing);
      sinMuestra();
      // «Este mes»: las cuotas de la fecha salen del servidor (aquí no hay filas).
      await tester.tap(find.text('Ahora'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cuotas del'), findsOneWidget);
      expect(find.text('Nadie debe en esta fecha'), findsOneWidget);
      await tester.tap(find.text('Miembros'));
      await tester.pumpAndSettle();
      expect(find.text('Berta Luna'), findsOneWidget);
      expect(find.text('Carlos Ruiz'), findsOneWidget);
      // «Tú» en la fila de Ana y en la ronda de arriba (bajo su puesto, la 2.ª fecha, y en la leyenda).
      expect(find.textContaining('Tú', findRichText: true), findsNWidgets(3));
      expect(find.textContaining('Ya pagó'), findsNothing);
      expect(find.textContaining('Falta su pago'), findsNothing);
      sinMuestra();
      await cerrar(tester);
    });

    testWidgets('un san que se está armando: sin fechas en la tarjeta ni en la pantalla', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1'));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/sanes');
      // Sin fechas: la tarjeta no lleva las rayas ni «Fecha i de n»; el estado va en la píldora.
      expect(find.textContaining('Fecha '), findsNothing);
      expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('Armándose')), findsOneWidget);
      await tester.tap(find.text('San de ejemplo'));
      await tester.pumpAndSettle();
      expect(find.text('Todavía no hay fechas'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el enlace directo a un san lo lee del servidor; uno que no es mío no se encuentra',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/san/s-1');
      expect(find.text('San de ejemplo'), findsWidgets);
      expect(f.llamadas.where((String l) => l == 'leer:sanes'), hasLength(1));
      await cerrar(tester);
      sanesReales.limpiar();
      await abrir(tester, '/san/oficina');
      expect(find.text('No encontramos este san.'), findsOneWidget);
      sinMuestra();
      await cerrar(tester);
    });

    testWidgets('las rutas de la maqueta que no están conectadas abren «Esto llega en la próxima entrega»',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      telefonoReal(tester);
      await abrir(tester, '/plus');
      expect(find.text(textoProximaEntrega), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
      for (final String ruta in <String>['/division', '/recordatorios']) {
        final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        nav.pushNamed(ruta);
        await tester.pumpAndSettle();
        expect(find.text(textoProximaEntrega), findsOneWidget, reason: ruta);
        sinMuestra();
        await tester.tap(find.text('Entendido'));
        await tester.pumpAndSettle();
      }
      await cerrar(tester);
    });

    testWidgets('al cerrar la sesión se olvidan los sanes y la persona', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester);
      expect(sanesTodos, hasLength(1));
      expect(yo.nombre, 'Ana Pérez');
      f.vencerSesion();
      await tester.pumpAndSettle();
      expect(sanesTodos, isEmpty);
      expect(yo.nombre, isEmpty);
      await cerrar(tester);
    });
  });

  test('en la maqueta nada cambia: yo es Yokasta, hoy es el de la maqueta y los sanes son los de muestra', () {
    expect(modoReal, isFalse);
    expect(identical(yo, Gente.yokasta), isTrue);
    expect(hoy, hoyMaqueta);
    expect(sanesTodos.map((San s) => s.id).toList(), <String>['oficina', 'familiar', 'contabilidad', 'barrio']);
    expect(sanPorId('oficina'), isNotNull);
    expect(rutaDeSan(sanPorId('contabilidad')!), '/san/contabilidad');
  });
}
