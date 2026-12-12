import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/importar.dart' show textoFilaRevision, textoAvisoAMedida;
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/mensajes.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.34.0 «San Abril»: el Excel real del piloto (nombres inventados) con fechas a la medida, 27 personas, 100 números
/// y 10 por fecha. Archivos: test/lista_abril_estructura.xlsx y test/lista_abril_con_numero.xlsx.
void main() {
  List<FilaImportada> leer(String archivo) {
    final Uint8List b = File('test/$archivo').readAsBytesSync();
    return repararFilas(leerTabla(tablaDeXlsx(b)).filas).filas;
  }

  final List<DateTime> lasDiez = <DateTime>[
    DateTime(2026, 12, 17), DateTime(2026, 12, 24), DateTime(2027, 1, 12), DateTime(2027, 1, 28),
    DateTime(2027, 2, 12), DateTime(2027, 2, 28), DateTime(2027, 3, 12), DateTime(2027, 3, 28),
    DateTime(2027, 4, 12), DateTime(2027, 4, 28),
  ];

  group('leer el Excel «San Abril»', () {
    test('27 personas, 100 números, sin «Totales»; 10 fechas exactas; 10 por fecha; el número vale RD\$1,000', () {
      final Uint8List b = File('test/lista_abril_estructura.xlsx').readAsBytesSync();
      final TablaLeida t = leerTabla(tablaDeXlsx(b));
      final List<FilaImportada> f = repararFilas(t.filas).filas;
      expect(f.length, 27);
      expect(f.any((FilaImportada x) => x.nombre == 'Totales'), isFalse);
      expect(f.fold<int>(0, (int a, FilaImportada x) => a + x.numeros!), 100);
      expect(t.totalEsCobro, isTrue);
      expect(<DateTime>{for (final FilaImportada x in f) x.fecha!}.toList()..sort(), lasDiez);
      expect(porFechaDeFilas(f), 20); // en mitades: 10 números
      expect(valorDeFilas(f, totalEsCobro: true, fechas: 10), 1000);
      expect(fechasAMedida(f), lasDiez);
      expect(problemasDeFechas(f), isEmpty);
      final FilaImportada elena = f[8];
      expect(elena.nombre, 'Elena Marin');
      expect(elena.fecha, DateTime(2027, 1, 12));
    });

    test('cada fila dice UNA fecha (nadie pasa de lo que cobra una fecha)', () {
      final List<FilaImportada> f = leer('lista_abril_estructura.xlsx');
      final int? s = porFechaDeFilas(f);
      for (final FilaImportada x in f) {
        final String texto = textoFilaRevision(
            unidades: x.unidades, paga: x.unidades! * 1000 ~/ 2, fecha: fechaConAnio(x.fecha!), cobranPorFecha: s);
        expect(texto, contains('cobra el ${fechaConAnio(x.fecha!)}'), reason: x.nombre);
        expect(texto, isNot(contains('otra fecha')), reason: x.nombre);
      }
      expect(textoAvisoAMedida(lasDiez),
          'Tu lista trae 10 fechas que no siguen un calendario parejo. El san se crea con esas mismas fechas: '
          '17 dic 2026, 24 dic 2026, 12 ene 2027… (ver todas).');
    });

    test('la columna «Numero» con celulares es la del teléfono; «Numeros» la cantidad (26 con teléfono, 1 sin)', () {
      final List<FilaImportada> f = leer('lista_abril_con_numero.xlsx');
      expect(f.length, 27);
      expect(f.fold<int>(0, (int a, FilaImportada x) => a + x.numeros!), 100);
      expect(f.where((FilaImportada x) => x.telefonoOk != null).length, 26);
      expect(f.firstWhere((FilaImportada x) => x.telefono.isEmpty).nombre, 'Nora Molina');
      expect(fechasAMedida(f), lasDiez);
    });

    test('un Excel mensual normal NO se vuelve a la medida', () {
      final List<FilaImportada> r3 = leer('lista_estructura_real.xlsx');
      expect(fechasAMedida(r3), isNull);
      const List<FilaImportada> mensual = <FilaImportada>[
        FilaImportada(nombre: 'A', numeros: 2, fechaTexto: '17/12/2026'),
        FilaImportada(nombre: 'B', numeros: 2, fechaTexto: '17/1/2027'),
        FilaImportada(nombre: 'C', numeros: 2, fechaTexto: '17/2/2027'),
      ];
      expect(porFechaDeFilas(mensual), 4);
      expect(fechasAMedida(mensual), isNull);
      const List<FilaImportada> quincenal = <FilaImportada>[
        FilaImportada(nombre: 'A', numeros: 1, fechaTexto: '15/1/2027'),
        FilaImportada(nombre: 'B', numeros: 1, fechaTexto: '30/1/2027'),
        FilaImportada(nombre: 'C', numeros: 1, fechaTexto: '15/2/2027'),
      ];
      expect(fechasAMedida(quincenal), isNull);
    });

    test('si las fechas no suman lo mismo se dice con ejemplos', () {
      const List<FilaImportada> f = <FilaImportada>[
        FilaImportada(nombre: 'A', numeros: 9, fechaTexto: '17/12/2026'),
        FilaImportada(nombre: 'B', numeros: 11, fechaTexto: '24/12/2026'),
        FilaImportada(nombre: 'C', numeros: 10, fechaTexto: '12/1/2027'),
        FilaImportada(nombre: 'D', numeros: 10, fechaTexto: '28/1/2027'),
      ];
      expect(problemasDeFechas(f),
          <String>['Cada fecha tiene que sumar los mismos números: el 17 dic 2026 suma 9 y el 24 dic 2026 suma 11.']);
      expect(porFechaDeFilas(f), isNull);
      expect(fechasAMedida(f), isNull);
    });
  });

  group('textos de un san a la medida', () {
    San abril() => sanDeImportacion(leer('lista_abril_estructura.xlsx'), 1000, nombre: 'San Abril');

    test('el san trae las 10 fechas y frecuencia a la medida; WhatsApp no dice «mensual»', () {
      final San s = abril();
      expect(s.aMedida, isTrue);
      expect(s.fechasCobro, lasDiez);
      expect(s.numerosPorFecha, 10);
      final Miembro diego = s.participaciones.firstWhere((Participacion p) => p.miembro.nombre == 'Ignacio Bravo').miembro;
      final String m = mensajeInvitacionDeLaPersona(s, diego, nombre: 'Ignacio Bravo', enlace: 'https://ejemplo.invalid/u/x');
      expect(m, contains('llevas 5 números y pagas RD\$5,000 en cada una de las 10 fechas (la primera, el 17 de diciembre).'));
      expect(m, contains('Cobras RD\$50,000 el jueves 24 de diciembre.'));
      expect(m, isNot(contains('mensual')));
      expect(m, isNot(contains('a_medida')));
      expect(m, isNot(contains('null')));
    });

    test('datosDeCrear manda a_medida, las 10 fechas y el orden a mano', () {
      final SanNuevo n = SanNuevo(
        nombre: 'San Abril',
        cuota: 1000,
        participantes: 10,
        calendario: const Calendario(Frecuencia.mensual, <int>[17]),
        primerPago: lasDiez.first,
        organiza: Gente.ana,
        modalidad: ModalidadSan.porNumeros,
        numerosPorFecha: 10,
        topeNumeros: 100,
        sinTope: true,
        orden: OrdenSan.acuerdo,
        asignaNumeros: AsignaNumeros.organizadora,
        fechasAMedida: lasDiez,
      );
      final Map<String, Object?> d = datosDeCrear(n);
      expect(d['frecuencia'], 'a_medida');
      expect(d['orden'], 'a_mano');
      expect(d['fechas'], <String>[for (final DateTime x in lasDiez) fechaIso(x)]);
      expect(d['cupo'], 100);
      expect(d['numeros_por_fecha'], 10);
      expect(n.cuotaTexto, isNot(contains('mensual')));
      expect(n.frecuenciaLinea, 'En 10 fechas a la medida');
    });
  });

  // ---------- R17 / R17b de punta a punta ----------

  /// Si hoy ya pasó el 17 dic 2026, se corren todas las fechas un año (la misma forma irregular).
  List<FilaImportada> aFuturo(List<FilaImportada> f) {
    final DateTime n = DateTime.now();
    final DateTime h = DateTime(n.year, n.month, n.day);
    int k = 0;
    while (DateTime(2026 + k, 12, 17).isBefore(h)) {
      k++;
    }
    if (k == 0) return f;
    return <FilaImportada>[
      for (final FilaImportada x in f)
        x.copiar(fechaTexto: fechaDMA(DateTime(x.fecha!.year + k, x.fecha!.month, x.fecha!.day))),
    ];
  }

  ServidorFalso servidorAbril() {
    final ServidorFalso f = servidorConSesion();
    f.estricto = true;
    f.respuestasRpc['crear_san'] = 's-9';
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion == 'crear_san') {
        final Map<String, Object?> p = Map<String, Object?>.from(d['p']! as Map<Object?, Object?>);
        f.tablas['sanes']!.add(<String, Object?>{
          ...filaSan(
              id: 's-9', nombre: 'San Abril', modalidad: 'por_numeros', cupo: p['cupo']! as int,
              numerosPorFecha: p['numeros_por_fecha']! as int, tope: p['tope_por_persona'] as int?,
              orden: '${p['orden']}', medios: false, estado: 'formando', organizadoraId: 'p-1',
              primerPago: '${p['primer_pago']}', dias: <int>[1], frecuencia: '${p['frecuencia']}'),
          'fechas': p['fechas'],
        });
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', (p['mis_numeros']! as num).toDouble(), rol: 'organizadora'),
        ];
      } else if (funcion == 'armar_san') {
        int k = 10;
        int c = 100;
        final List<Map<String, Object?>> fechas = <Map<String, Object?>>[];
        for (final Object? x in d['p_fechas']! as List<Object?>) {
          final Map<Object?, Object?> fe = x! as Map<Object?, Object?>;
          fechas.add(filaFecha('f-${fe['n']}', 's-9', fe['n']! as int, '${fe['fecha']}'));
        }
        final List<Map<String, Object?>> miembros = <Map<String, Object?>>[];
        final List<Map<String, Object?>> cobros = <Map<String, Object?>>[];
        for (final Object? x in d['p_gente']! as List<Object?>) {
          final Map<Object?, Object?> g = x! as Map<Object?, Object?>;
          final String id = g['yo'] == true ? 'm-9' : 'm-${k++}';
          miembros.add(g['yo'] == true
              ? filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', g['numeros']! as num, rol: 'organizadora')
              : filaMiembro(id, 's-9', null, '${g['nombre']}', g['numeros']! as num, estado: 'invitado'));
          for (final Object? y in (g['cobros'] as List<Object?>?) ?? const <Object?>[]) {
            final Map<Object?, Object?> co = y! as Map<Object?, Object?>;
            cobros.add(filaCobro('c-${c++}', 'f-${co['n']}', id, co['numeros']! as num, pedido: co['pedido'] == true));
          }
        }
        f.tablas['fechas'] = fechas;
        f.tablas['miembros'] = miembros;
        f.tablas['cobros'] = cobros;
        f.respuestasRpc['invitaciones_del_san'] = <Object?>[
          for (final Map<String, Object?> mi in miembros)
            if (mi['rol'] != 'organizadora')
              <String, Object?>{
                'miembro_id': mi['id'], 'nombre': mi['nombre'], 'numeros': mi['numeros'],
                'codigo': 'cod-${mi['id']}-aB3dE5gH7jK',
              },
        ];
      }
    };
    return f;
  }

  Future<ServidorFalso> crearAbril(WidgetTester tester, String archivo, {bool conoce = true}) async {
    final ServidorFalso f = servidorAbril()..conoceAMedida = conoce;
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    final List<FilaImportada> filas = aFuturo(leer(archivo));
    claveNavegador.currentState!.pushNamed('/nuevo',
        arguments: DatosExcel(filas: filas, valor: 1000, conEnlace: true, yoFila: 8));
    await tester.pumpAndSettle();
    await escribirCampo(tester, 'Nombre del san', 'San Abril');
    await seguirPregunta(tester);
    // Cuántos cobran por fecha ya lo dice la lista (10): no se pregunta.
    expect(find.text('En cada fecha, ¿cuántos números cobran?'), findsNothing);
    if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) await tocarTexto(tester, 'Directo a quien cobra');
    if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('En 10 fechas a la medida'), findsOneWidget);
    expect(find.text('Las fechas las trae tu lista.'), findsOneWidget);
    expect(find.textContaining('no es una fecha de este san'), findsNothing);
    expect(find.textContaining('ensual'), findsNothing);
    await tocarTexto(tester, 'Crear san');
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> comprobarArmado(WidgetTester tester, ServidorFalso f, {required int conTelefono}) async {
    final Map<String, Object?> crear = Map<String, Object?>.from(
        f.datosRpc.lastWhere(((String, Map<String, Object?>) x) => x.$1 == 'crear_san').$2['p']! as Map<Object?, Object?>);
    expect(crear['frecuencia'], 'a_medida');
    expect(crear['orden'], 'a_mano');
    expect(crear['cupo'], 100);
    expect(crear['numeros_por_fecha'], 10);
    final List<Object?> fechas = crear['fechas']! as List<Object?>;
    expect(fechas.length, 10);
    final Map<String, Object?> armar = f.datosRpc.lastWhere(((String, Map<String, Object?>) x) => x.$1 == 'armar_san').$2;
    expect(<Object?>[for (final Object? x in armar['p_fechas']! as List<Object?>) (x! as Map<Object?, Object?>)['fecha']], fechas);
    final List<Map<Object?, Object?>> gente = <Map<Object?, Object?>>[
      for (final Object? g in armar['p_gente']! as List<Object?>) g! as Map<Object?, Object?>,
    ];
    expect(gente.length, 27);
    final Map<int, num> sumas = <int, num>{};
    int cobros = 0;
    for (final Map<Object?, Object?> g in gente) {
      final List<Object?> c = g['cobros']! as List<Object?>;
      expect(c.length, 1, reason: '${g['nombre']}');
      cobros += c.length;
      final Map<Object?, Object?> k = c.single! as Map<Object?, Object?>;
      sumas[k['n']! as int] = (sumas[k['n']! as int] ?? 0) + (k['numeros']! as num);
    }
    expect(cobros, 27);
    expect(sumas.length, 10);
    expect(sumas.values.every((num s) => s == 10), isTrue);
    final Map<Object?, Object?> yo = gente.singleWhere((Map<Object?, Object?> g) => g['yo'] == true);
    expect(yo['numeros'], 4);
    expect(((yo['cobros']! as List<Object?>).single! as Map<Object?, Object?>)['n'], 3);
    expect(gente.where((Map<Object?, Object?> g) => g['telefono'] != null).length, conTelefono);
    // FINAL: «Invitaciones» con 26 filas.
    expect(find.widgetWithText(AppBar, 'Invitaciones'), findsOneWidget);
    expect(find.text('Enviar a todos, uno por uno (26)'), findsOneWidget);
    expect(find.text('Copiar su mensaje'), findsNWidgets(26));
    expect(find.textContaining('5 números · RD\$5,000 por fecha (10 fechas)'), findsWidgets);
    expect(find.textContaining('ensual'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  testWidgets('R17: «San Abril» con «Sí, soy esta fila» (Elena Marin) se crea a la medida y cae en «Invitaciones»',
      (WidgetTester tester) async {
    final ServidorFalso f = await crearAbril(tester, 'lista_abril_estructura.xlsx');
    await comprobarArmado(tester, f, conTelefono: 0);
  });

  testWidgets('R17b: el mismo Excel con la columna «Numero» de celulares lleva sus teléfonos', (WidgetTester tester) async {
    final ServidorFalso f = await crearAbril(tester, 'lista_abril_con_numero.xlsx');
    await comprobarArmado(tester, f, conTelefono: 25);
  });

  testWidgets('si el servidor todavía no conoce a_medida, se dice y no se crea nada', (WidgetTester tester) async {
    final ServidorFalso f = await crearAbril(tester, 'lista_abril_estructura.xlsx', conoce: false);
    expect(find.text('Todavía no se pueden crear sanes con fechas a la medida. Actualiza en unos minutos.'), findsOneWidget);
    expect(f.datosRpc.where(((String, Map<String, Object?>) x) => x.$1 == 'armar_san'), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('la invitación personal de un san a la medida dice lo que paga en cada fecha y deja ver las 10',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San Abril', 'modalidad': 'por_numeros', 'frecuencia': 'a_medida', 'cuota': 1000, 'cupo': 100,
        'organizadora': 'Elena Marin', 'lugares_libres': 0, 'medios': false, 'ganancia_pct': 0,
        'numeros_por_fecha': 10, 'orden': 'a_mano', 'dias': <int>[1], 'primera_fecha': '2026-12-17',
        'personal': true, 'numeros': 5, 'mi_fecha': '2026-12-24', 'mis_fechas': <String>['2026-12-24'],
        'fechas': <String>[for (final DateTime d in lasDiez) fechaIso(d)], 'estado': 'formando',
      },
    ];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/aB3dE5gH7jKmN0pQ'));
    await tester.pumpAndSettle();
    // 0.34.1 (J2): cuántas veces paga, el total, su cobro y su primera cuota REAL (cobra el 24, paga desde el 17).
    expect(find.text('Pagas RD\$5,000 en 9 de las 10 fechas (5 números × RD\$1,000): RD\$45,000 en total.'), findsOneWidget);
    expect(find.text('Cobras RD\$50,000 el jueves 24 dic 2026.'), findsOneWidget);
    expect(find.text('Ese día no pagas: te llegan RD\$45,000.'), findsOneWidget);
    expect(find.text('Tu primera cuota: jueves 17 dic 2026.'), findsOneWidget);
    expect(find.text('Ver las 10 fechas'), findsOneWidget);
    expect(find.textContaining('ensual'), findsNothing);
    await tester.tap(find.text('Ver las 10 fechas'));
    await tester.pumpAndSettle();
    expect(find.text('10. miércoles 28 abr 2027'), findsOneWidget);
    // J3: su fecha de cobro va marcada; J4: quien recibe la invitación no ve el lápiz de Armar.
    expect(find.text('2. jueves 24 dic 2026 · tú cobras RD\$50,000'), findsOneWidget);
    expect(tester.widget<Text>(find.text('2. jueves 24 dic 2026 · tú cobras RD\$50,000')).style!.fontWeight, FontWeight.w700);
    expect(find.text('1. jueves 17 dic 2026'), findsOneWidget);
    expect(find.text('Las fechas las puso Elena Marin.'), findsOneWidget);
    expect(find.text('Para mover una fecha, usa el lápiz en Armar.'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
