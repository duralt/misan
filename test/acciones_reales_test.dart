import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/armar.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/modo.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Nuevo es una lista larga: se ve entera en una pantalla alta.
  void alto(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  int veces(ServidorFalso f, String funcion) => f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  group('lo que se manda al servidor', () {
    test('crear_san: cupo, números por fecha y tope en números del servidor (con medios)', () {
      modoRealForzado = true;
      addTearDown(() => modoRealForzado = null);
      final SanNuevo n = SanNuevo(
        nombre: ' San de prueba ',
        cuota: 1000,
        participantes: 4,
        calendario: const Calendario(Frecuencia.mensual, <int>[15]),
        primerPago: DateTime(2030, 1, 15),
        organiza: yo,
        modalidad: ModalidadSan.porNumeros,
        numerosPorFecha: 4,
        topeNumeros: 4,
        medios: true,
        gananciaPct: 5,
        gracia: 2,
        asignaNumeros: AsignaNumeros.organizadora,
      );
      expect(datosDeCrear(n), <String, Object?>{
        'nombre': 'San de prueba',
        'modalidad': 'por_numeros',
        'frecuencia': 'mensual',
        'dias': <int>[15],
        'cuota': 1000,
        'cupo': 8,
        'numeros_por_fecha': 2,
        'tope_por_persona': 2,
        'pago_via': 'directo',
        'gracia_dias': 2,
        'orden': 'sorteo_app',
        'primer_pago': '2030-01-15',
        'mis_numeros': 1,
        'medios': true,
        'ganancia_pct': 5,
        'entran_solos': true,
      });
    });

    test('crear_san: un san igual para todos que se arma a mano', () {
      final SanNuevo n = SanNuevo(
        nombre: 'San igual',
        cuota: 2000,
        participantes: 6,
        calendario: const Calendario(Frecuencia.quincenal, <int>[15, 30]),
        primerPago: DateTime(2030, 3, 15),
        organiza: Gente.yokasta,
        orden: OrdenSan.acuerdo,
        pagoVia: PagoVia.organizadora,
      );
      final Map<String, Object?> d = datosDeCrear(n);
      expect(d['modalidad'], 'igual');
      expect(d['cupo'], 6);
      expect(d['numeros_por_fecha'], 1);
      expect(d.containsKey('tope_por_persona'), isFalse);
      expect(d['orden'], 'a_mano');
      expect(d['pago_via'], 'organizadora');
      expect(d['dias'], <int>[15, 30]);
      expect(d['mis_numeros'], 1);
    });

    test('armar_san: fechas numeradas, quien organiza con «yo», teléfonos y solo los turnos pedidos', () {
      final Miembro ana = miembroReal(id: 'p-1', nombre: 'Ana Pérez');
      final Miembro elsa = miembroReal(id: 'miembro:m-2', nombre: 'Elsa Mora', telefono: '+18095550101');
      final Miembro gil = miembroReal(id: 'miembro:m-3', nombre: 'Gil Soto', telefono: '+18095550102');
      final Armado a = Armado(
        fechas: <DateTime>[DateTime(2030, 1, 15), DateTime(2030, 2, 15)],
        personas: <PersonaArmada>[PersonaArmada('p1', ana), PersonaArmada('p2', elsa), PersonaArmada('p3', gil)],
        puestos: const <Puesto>[Puesto('p1', 2), Puesto('p2', 1, 1, true), Puesto('p3', 1, 0)],
        cupo: 4,
        porFecha: 2,
        tope: 2,
        cuota: 1000,
        organizaId: 'p1',
      );
      final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) d =
          datosDeArmar(a, soloPedidos: true);
      expect(d.fechas, <Map<String, Object?>>[
        <String, Object?>{'n': 1, 'fecha': '2030-01-15'},
        <String, Object?>{'n': 2, 'fecha': '2030-02-15'},
      ]);
      expect(d.gente, <Map<String, Object?>>[
        <String, Object?>{'nombre': 'Ana Pérez', 'numeros': 2, 'yo': true, 'cobros': <Map<String, Object?>>[]},
        <String, Object?>{
          'nombre': 'Elsa Mora',
          'numeros': 1,
          'telefono': '+18095550101',
          'cobros': <Map<String, Object?>>[
            <String, Object?>{'n': 2, 'numeros': 1, 'pedido': true},
          ],
        },
        // Gil está en enero por el sorteo, no a mano: no se manda.
        <String, Object?>{'nombre': 'Gil Soto', 'numeros': 1, 'telefono': '+18095550102', 'cobros': <Map<String, Object?>>[]},
      ]);
      // A mano van todos los turnos.
      final List<Map<String, Object?>> todos = datosDeArmar(a, soloPedidos: false).gente;
      expect(todos[2]['cobros'], <Map<String, Object?>>[
        <String, Object?>{'n': 1, 'numeros': 1, 'pedido': false},
      ]);
    });

    test('medios: ½ va como 0.5', () {
      expect(numerosDelServidor(1, 2), 0.5);
      expect(numerosDelServidor(4, 2), 2);
      expect(numerosDelServidor(3, 1), 3);
    });
  });

  group('acciones en pantalla', () {
    /// El servidor falso «crea» el san s-9 (igual para todos, por sorteo) cuando llega crear_san.
    void creaElSan(ServidorFalso f) {
      f.respuestasRpc['crear_san'] = 's-9';
      f.alLlamar = (String funcion, Map<String, Object?> datos) {
        if (funcion != 'crear_san') return;
        f.tablas['sanes']!.add(filaSan(
          id: 's-9',
          nombre: 'San de prueba',
          modalidad: 'igual',
          cupo: 10,
          numerosPorFecha: 1,
          tope: null,
          medios: false,
          estado: 'formando',
          organizadoraId: 'p-1',
        ));
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        ];
      };
    }

    Future<void> llenarNuevo(WidgetTester tester) async {
      await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'San de prueba');
      await tester.enterText(find.widgetWithText(TextField, 'Cuota en RD\$'), '1000');
      await tester.pump();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
    }

    testWidgets('«Crear san» llama una sola vez a crear_san y abre el san real', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      creaElSan(f);
      prepararReal(f);
      alto(tester);
      await abrir(tester, '/nuevo');
      await llenarNuevo(tester);
      f.demora = const Duration(milliseconds: 20);
      await tester.tap(find.text('Crear san'));
      await tester.pump();
      await tester.tap(find.text('Crear san'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(veces(f, 'crear_san'), 1);
      final Map<String, Object?> p = datosDe(f, 'crear_san')['p']! as Map<String, Object?>;
      expect(p['nombre'], 'San de prueba');
      expect(p['cuota'], 1000);
      expect(p['modalidad'], 'igual');
      // Primero se elige cómo llenarlo (0.22.14); «Las agrego yo» va a poner la gente y las fechas.
      expect(find.text('¿Cómo vas a llenar tu san?'), findsOneWidget);
      await tester.tap(find.text('Las agrego yo'));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaArmar), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('si crear_san se niega, se ve su mensaje y se sigue en Nuevo', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      alto(tester);
      await abrir(tester, '/nuevo');
      await llenarNuevo(tester);
      f.fallarCon(ErrorDeServidor('Ponle un nombre al san (hasta 60 letras)'));
      await tester.tap(find.text('Crear san'));
      await tester.pumpAndSettle();
      expect(find.text('Ponle un nombre al san (hasta 60 letras)'), findsOneWidget);
      expect(find.text('Crear san'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('sin red al crear: «Sin conexión…»', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      alto(tester);
      await abrir(tester, '/nuevo');
      await llenarNuevo(tester);
      f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
      await tester.tap(find.text('Crear san'));
      await tester.pumpAndSettle();
      expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('sesión vencida al crear: vuelve a Entrar', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      alto(tester);
      await abrir(tester, '/nuevo');
      await llenarNuevo(tester);
      f.fallarCon(ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true));
      await tester.tap(find.text('Crear san'));
      await tester.pumpAndSettle();
      expect(find.text('Tu correo'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«Sortear» y «Empezar el san» llaman cada una a su función; el error del servidor se ve',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(
          id: 's-9', modalidad: 'igual', cupo: 2, numerosPorFecha: 1, tope: null, medios: false,
          estado: 'formando', organizadoraId: 'p-1'));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        filaMiembro('m-8', 's-9', 'p-5', 'Elsa Mora', 1),
      ];
      // Ya están las dos fechas con quién cobra: se puede sortear y empezar.
      f.tablas['fechas'] = <Map<String, Object?>>[
        filaFecha('f-1', 's-9', 1, '2030-01-15'),
        filaFecha('f-2', 's-9', 2, '2030-02-15'),
      ];
      f.tablas['cobros'] = <Map<String, Object?>>[
        filaCobro('c-1', 'f-1', 'm-9', 1),
        filaCobro('c-2', 'f-2', 'm-8', 1),
      ];
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/san/s-9');
      f.fallarCon(ErrorDeServidor('Falta gente por responder la invitación'));
      await tester.tap(find.text('Sortear'));
      await tester.pumpAndSettle();
      expect(find.text('Falta gente por responder la invitación'), findsOneWidget);
      expect(veces(f, 'sortear_reparto'), 1);
      expect(datosDe(f, 'sortear_reparto'), <String, Object?>{'p_san': 's-9'});
      // Un sorteo sin reparto dice lo que dice el servidor.
      f.respuestasRpc['sortear_reparto'] = <String, Object?>{
        'ok': false,
        'tope_de_pasos': true,
        'mensaje': 'No se encontró un reparto a tiempo. Vuelve a intentarlo.',
      };
      await tester.tap(find.text('Sortear'));
      await tester.pumpAndSettle();
      expect(find.text('No se encontró un reparto a tiempo. Vuelve a intentarlo.'), findsOneWidget);
      // Empezar pide confirmación y llama una vez a activar_san.
      await tester.tap(find.text('Empezar el san'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'activar_san'), 1);
      expect(datosDe(f, 'activar_san'), <String, Object?>{'p_san': 's-9'});
      await cerrar(tester);
    });

    testWidgets('«Armar» de un san por números sin fechas abre Armar con las fechas del calendario',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1', medios: false));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/san/s-1');
      await tester.tap(find.text('Agregar personas'));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaArmar), findsOneWidget);
      // Cupo 4, 2 por fecha: 2 fechas desde el 15 de enero de 2030.
      expect(find.textContaining('2 fechas de'), findsOneWidget);
      expect(find.text('Mis contactos'), findsNothing);
      expect(sanesReales.sanParaArmar('s-1')!.fechasFijas, isNull);
      await cerrar(tester);
    });
  });
}
