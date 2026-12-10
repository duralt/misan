import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'nuevo_ayuda.dart';
import 'package:http/http.dart' show ClientException;
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/armar.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/caja_negra.dart';
import 'package:misan/real/sanes_reales.dart' show miembroReal;
import 'package:misan/servidor/servidor.dart';
import 'package:misan/servidor/servidor_supabase.dart';
import 'package:misan/sin_terminar.dart' show armadoAJson;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

class _ClienteSinRed implements ClientException {
  @override
  String get message => 'Failed to fetch';

  @override
  Uri? get uri => null;
}

class _AlmacenQueFalla implements AlmacenLocal {
  @override
  String? leer(String clave) => throw StateError('sin almacén');

  @override
  void guardar(String clave, String valor) => throw StateError('sin almacén');
}

/// 0.22.12: no perder lo que la persona llevaba (recarga y sin red). Siempre con Inicio debajo.
void main() {
  const String textoBanner = 'Sin conexión: tus cambios se guardarán cuando vuelva la señal.';
  const String textoSalida = 'Sin conexión: los últimos cambios no se guardaron.';

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> abrir(WidgetTester tester, {Arranque? arranque, String ruta = '/inicio'}) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: arranque == null ? ruta : null, arranque: arranque));
    await tester.pumpAndSettle();
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  // ---------- 1. recargar en Armar vuelve a Armar ----------

  group('recargar en Armar', () {
    final Miembro elsa = miembroReal(id: 'miembro:x', nombre: 'Elsa Mora', telefono: '+18095550101');
    Map<String, Object?> borrador() => <String, Object?>{
          'tipo': 'armar',
          'san_id': 's-1',
          'armado': armadoAJson(Armado(
            fechas: <DateTime>[DateTime(2030, 1, 15), DateTime(2030, 2, 15)],
            personas: <PersonaArmada>[
              PersonaArmada('p1', miembroReal(id: 'p-1', nombre: 'Ana Pérez')),
              PersonaArmada('p2', elsa),
            ],
            puestos: const <Puesto>[Puesto('p1', 2), Puesto('p2', 2)],
            cupo: 4,
            porFecha: 2,
            tope: 2,
            cuota: 1000,
            organizaId: 'p1',
          )),
        };

    ServidorFalso conBorrador({String estado = 'formando'}) {
      final ServidorFalso f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(estado: estado, organizadoraId: 'p-1', medios: false));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
      f.respuestasRpc['mis_borradores'] = <Object?>[
        <String, Object?>{'id': 'b-1', 'nombre': 'San de ejemplo', 'tocado': '2030-01-01T10:00:00Z', 'se_borra': '2030-01-31'},
      ];
      f.respuestasRpc['leer_borrador'] = borrador();
      return f;
    }

    testWidgets('la caja dice Armar del san s-1: se abre Armar con lo guardado y Inicio debajo', (tester) async {
      prepararReal(conBorrador());
      await abrir(tester, arranque: const Arranque.alVolver('/armar', san: 's-1'));
      expect(find.byType(PantallaArmar), findsOneWidget);
      expect(find.textContaining('Elsa'), findsWidgets);
      expect(rutaVisible.value, '/armar');
      final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.pop();
      await tester.pumpAndSettle();
      expect(rutaVisible.value, '/inicio');
      await cerrar(tester);
    });

    testWidgets('si el san ya no está en formación, se abre Mis sanes', (tester) async {
      prepararReal(conBorrador(estado: 'activo'));
      await abrir(tester, arranque: const Arranque.deGolpe('/armar', san: 's-1'));
      expect(find.byType(PantallaArmar), findsNothing);
      expect(rutaVisible.value, '/sanes');
      await cerrar(tester);
    });

    testWidgets('si el san no existe, se abre Mis sanes', (tester) async {
      prepararReal(conBorrador());
      await abrir(tester, arranque: const Arranque.deGolpe('/armar', san: 's-404'));
      expect(rutaVisible.value, '/sanes');
      await cerrar(tester);
    });

    test('la caja apunta el san que se está armando y lo suelta al salir de Armar', () {
      final AlmacenEnMemoria a = AlmacenEnMemoria();
      final CajaNegra c = CajaNegra(almacen: a, ahora: () => DateTime(2030, 1, 1), version: 'v');
      c.armando('s-1');
      c.rutaCambio('/armar');
      expect(jsonDecode(a.leer(CajaNegra.clave)!), containsPair('san', 's-1'));
      c.rutaCambio('/sanes');
      expect((jsonDecode(a.leer(CajaNegra.clave)!) as Map<String, Object?>).containsKey('san'), isFalse);
    });
  });

  // ---------- 2. recargar en «Nuevo san» ----------

  group('recargar en «Nuevo san»', () {
    final DateTime base = DateTime(2030, 3, 1, 10);

    void preparar() {
      prepararReal(servidorConSesion());
      cajaNegra.ahora = () => base;
      addTearDown(() {
        cajaNegra.ahora = DateTime.now;
        cajaNegra.almacen = const AlmacenNulo();
      });
    }

    Future<void> escribirYSeguir(WidgetTester tester) async {
      await tocarTexto(tester, 'Crear un san');
      await escribirCampo(tester, 'Nombre del san', 'Robots del barrio');
      await seguirPregunta(tester);
    }

    testWidgets('escribir, recargar con el mismo almacén: mismo paso y mismos valores', (tester) async {
      preparar();
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      cajaNegra.almacen = alm;
      await abrir(tester, arranque: const Arranque.alVolver('/nuevo'));
      await escribirYSeguir(tester);
      final String guardado = alm.leer(claveBorradorNuevo)!;
      expect((jsonDecode(guardado) as Map<String, Object?>)['campos'], containsPair('pregunta', 'modalidad'));
      // «Recargar»: la página se va sin cerrar nada a propósito.
      await cerrar(tester);
      alm.guardar(claveBorradorNuevo, guardado);
      await abrir(tester, arranque: const Arranque.alVolver('/nuevo'));
      // Sigue en la misma pregunta; al volver a la anterior, está lo escrito.
      expect(find.text('¿Todos llevan lo mismo?'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Nombre del san'), findsNothing);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Nombre del san')).controller!.text,
          'Robots del barrio');
      await cerrar(tester);
    });

    testWidgets('al salir a propósito (atrás desde el paso 1) se borra', (tester) async {
      preparar();
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      cajaNegra.almacen = alm;
      await abrir(tester, arranque: const Arranque.alVolver('/nuevo'));
      await escribirYSeguir(tester);
      expect(alm.leer(claveBorradorNuevo), isNotEmpty);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(alm.leer(claveBorradorNuevo), '');
      await cerrar(tester);
    });

    testWidgets('al crear el san se borra', (tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['crear_san'] = 's-9';
      f.alLlamar = (String funcion, Map<String, Object?> datos) {
        if (funcion != 'crear_san') return;
        f.tablas['sanes']!.add(filaSan(
            id: 's-9', nombre: 'Robots del barrio', modalidad: 'igual', cupo: 10, numerosPorFecha: 1, tope: null,
            medios: false, estado: 'formando', organizadoraId: 'p-1'));
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        ];
      };
      prepararReal(f);
      cajaNegra.ahora = () => base;
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      cajaNegra.almacen = alm;
      addTearDown(() {
        cajaNegra.ahora = DateTime.now;
        cajaNegra.almacen = const AlmacenNulo();
      });
      await abrir(tester, arranque: const Arranque.alVolver('/nuevo'));
      await llegarAlResumen(tester, nombre: 'Robots del barrio', cuota: '1500');
      expect(alm.leer(claveBorradorNuevo), isNotEmpty);
      await tester.tap(find.text('Crear san'));
      await tester.pumpAndSettle();
      expect(veces(f, 'crear_san'), 1);
      expect(alm.leer(claveBorradorNuevo), '');
      await cerrar(tester);
    });

    testWidgets('con más de 24 horas se ignora', (tester) async {
      preparar();
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      cajaNegra.almacen = alm;
      alm.guardar(
        claveBorradorNuevo,
        jsonEncode(<String, Object?>{
          'hora': base.subtract(const Duration(hours: 25)).millisecondsSinceEpoch,
          'campos': <String, Object?>{'pregunta': 'modalidad', 'nombre': 'Viejo', 'cuota': '900'},
        }),
      );
      await abrir(tester, arranque: const Arranque.alVolver('/nuevo'));
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(find.text('Viejo'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('con un almacén que falla, el asistente funciona igual, vacío', (tester) async {
      preparar();
      cajaNegra.almacen = _AlmacenQueFalla();
      await abrir(tester, arranque: const Arranque.alVolver('/nuevo'));
      await tocarTexto(tester, 'Crear un san');
      await escribirCampo(tester, 'Nombre del san', 'Robots del barrio');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Nombre del san')).controller!.text,
          'Robots del barrio');
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });

  // ---------- 3. Armar sin red ----------

  group('Armar sin red', () {
    late ServidorFalso f;
    bool cae = true;

    Future<void> abrirArmar(WidgetTester tester) async {
      cae = true;
      f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(
          id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null,
          medios: false, estado: 'formando', organizadoraId: 'p-1'));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
      f.alLlamar = (String funcion, Map<String, Object?> datos) {
        if (cae && funcion == 'guardar_borrador') throw traducirError(_ClienteSinRed());
      };
      prepararReal(f);
      // Armar se abre encima del san, así que hay una ruta debajo.
      await abrir(tester, ruta: '/san/s-9');
      final Finder ir = find.text('Agregar personas').evaluate().isNotEmpty
          ? find.text('Agregar personas')
          : find.text('Personas y fechas');
      await tester.ensureVisible(ir.first);
      await tester.tap(ir.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar persona').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('La llevo yo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mora');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    testWidgets('el guardado falla por red: Armar lo dice y no dice «Quedó guardado»', (tester) async {
      await abrirArmar(tester);
      expect(find.text(textoBanner), findsOneWidget);
      expect(find.textContaining('Quedó guardado'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('se reintenta solo cada 10 s y al volver la señal el aviso se va', (tester) async {
      await abrirArmar(tester);
      final int antes = veces(f, 'guardar_borrador');
      await tester.pump(const Duration(seconds: 10));
      expect(veces(f, 'guardar_borrador'), antes + 1);
      expect(find.text(textoBanner), findsOneWidget);
      cae = false;
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(veces(f, 'guardar_borrador'), antes + 2);
      expect(find.text(textoBanner), findsNothing);
      await cerrar(tester);
    });

    testWidgets('al salir sin que se haya guardado: avisa y deja «Quedarme» o «Salir igual»', (tester) async {
      await abrirArmar(tester);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text(textoSalida), findsOneWidget);
      expect(find.text('Quedarme'), findsOneWidget);
      expect(find.text('Salir igual'), findsOneWidget);
      await tester.tap(find.text('Quedarme'));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaArmar), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir igual'));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaArmar), findsNothing);
      expect(find.textContaining('Quedó guardado'), findsNothing);
      await cerrar(tester);
    });
  });
}
