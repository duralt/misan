import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/nuevo.dart' show textoSubtituloAMano, textoSubtituloMaximo, textoSubtituloSinTope, textoSubtituloSorteo;
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/mensajes.dart';
import 'package:misan/servidor/servidor.dart' show ErrorDeServidor;
import 'package:misan/sin_terminar.dart' show armadoAJson, armadoDeJson;
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;
import 'package:misan/xlsx/leer_xlsx.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.33.0 (PASO 1): quien lleva varios números cobra en varias fechas. El san del piloto: por números, RD$1,000
/// mensual, 7 números de 1 por fecha, 5 personas con 2, 1, 1, 2 y 1 (quien organiza lleva 2).
void main() {
  Miembro m(String n) => miembroImportado(n, null);

  /// 7 fechas de 1 número; personas 2,1,1,2,1. [p1] pide la fecha 1 para un turno y [p4] la fecha 2.
  Armado elDeAlexis({bool conPedidos = true}) => Armado(
        fechas: <DateTime>[for (int i = 0; i < 7; i++) DateTime(2026, 12 + i, 17)],
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba')),
          PersonaArmada('p2', m('Luis Prueba')),
          PersonaArmada('p3', m('Marta Prueba')),
          PersonaArmada('p4', m('Pedro Prueba')),
          PersonaArmada('p5', m('Carla Prueba')),
        ],
        puestos: <Puesto>[
          if (conPedidos) ...const <Puesto>[Puesto('p1', 1, 0, true), Puesto('p1', 1)] else const Puesto('p1', 2),
          const Puesto('p2', 1),
          const Puesto('p3', 1),
          if (conPedidos) ...const <Puesto>[Puesto('p4', 1, 1, true), Puesto('p4', 1)] else const Puesto('p4', 2),
          const Puesto('p5', 1),
        ],
        cupo: 7,
        porFecha: 1,
        tope: 7,
        cuota: 1000,
        organizaId: 'p1',
      );

  group('modelo: varios turnos por persona', () {
    test('acomodar parte en turnos: cada fecha 1, quien lleva 2 cobra en 2 fechas distintas (muchas semillas)', () {
      for (final bool pedidos in <bool>[true, false]) {
        for (int k = 0; k < 40; k++) {
          final String semilla = 'S${k.toString().padLeft(3, '0')}-ABCD';
          final ResultadoAcomodo r = elDeAlexis(conPedidos: pedidos).acomodar(semilla: semilla);
          final Armado a = r.armado;
          expect(r.sinLugar, isEmpty, reason: semilla);
          expect(a.cuadra, isTrue, reason: '$semilla ${a.razones}');
          for (int f = 0; f < 7; f++) {
            expect(a.ocupadosEn(f), 1, reason: '$semilla fecha $f');
          }
          expect(a.fechasDe('p1').length, 2, reason: semilla);
          expect(a.fechasDe('p4').length, 2, reason: semilla);
          expect(a.numerosDe('p1'), 2);
          if (pedidos) {
            expect(a.fechasDe('p1').first, 0, reason: semilla);
            expect(a.fechasDe('p4'), contains(1), reason: semilla);
            expect(a.puestos.firstWhere((Puesto p) => p.personaId == 'p1' && p.fecha == 0).pedido, isTrue);
          }
          expect(a.sinFecha, isEmpty);
        }
      }
    });

    test('con 2 por fecha, quien lleva 3 va en turnos de 2 y 1 en fechas distintas', () {
      final Armado a = Armado(
        fechas: <DateTime>[for (int i = 0; i < 4; i++) DateTime(2027, 1 + i, 17)],
        personas: <PersonaArmada>[
          PersonaArmada('p1', m('Ana Prueba')),
          PersonaArmada('p2', m('Beto Prueba')),
          PersonaArmada('p3', m('Ciro Prueba')),
          PersonaArmada('p4', m('Dora Prueba')),
        ],
        puestos: const <Puesto>[Puesto('p1', 3), Puesto('p2', 2), Puesto('p3', 2), Puesto('p4', 1)],
        cupo: 8,
        porFecha: 2,
        tope: 8,
        cuota: 1000,
      );
      expect(a.trozosDe(3), <int>[2, 1]);
      for (final String s in <String>['AAAA-AAAA', 'K7M2-QX9P', 'ZZZZ-0001']) {
        final Armado b = a.acomodar(semilla: s).armado;
        expect(b.cuadra, isTrue, reason: '$s ${b.razones}');
        final List<Puesto> suyos = b.puestos.where((Puesto p) => p.personaId == 'p1').toList();
        expect(suyos.map((Puesto p) => p.numeros).toList()..sort(), <int>[1, 2], reason: s);
        expect(suyos.map((Puesto p) => p.fecha).toSet().length, 2, reason: s);
      }
    });

    test('«Números» cambia el total: lo de más queda sin fecha; lo de menos sale primero de lo sin fecha', () {
      const Armado base = Armado(
        fechas: <DateTime>[],
        personas: <PersonaArmada>[],
        puestos: <Puesto>[Puesto('p1', 1, 0, true)],
        cupo: 7,
        porFecha: 1,
        tope: 7,
        cuota: 1000,
      );
      final Armado mas = base.cambiarTotal('p1', 3);
      expect(mas.numerosDe('p1'), 3);
      expect(mas.pendientesDe('p1'), 2);
      expect(mas.fechasDe('p1'), <int>[0]);
      final Armado menos = mas.cambiarTotal('p1', 1);
      expect(menos.pendientesDe('p1'), 0);
      expect(menos.fechasDe('p1'), <int>[0]);
      expect(base.cambiarTotal('p1', 3).colocar('p1', 2, numeros: 1, pedido: true).fechasDe('p1'), <int>[0, 2]);
      final Armado vuelta = base.cambiarTotal('p1', 2).colocar('p1', 3, numeros: 1).moverTurno(0, null);
      expect(vuelta.fechasDe('p1'), <int>[3]);
      expect(vuelta.pendientesDe('p1'), 1);
    });

    test('el tope del san manda (no lo que cobra una fecha); «No cabe completo» cuenta sus turnos', () {
      final Armado a = elDeAlexis(conPedidos: false);
      expect(a.personasPasadasDelTope, isEmpty);
      final Armado conTope = Armado(
          fechas: a.fechas, personas: a.personas, puestos: a.puestos, cupo: 7, porFecha: 1, tope: 1, cuota: 1000);
      expect(conTope.personasPasadasDelTope.map((PersonaArmada p) => p.id), <String>['p1', 'p4']);
      expect(conTope.razones.first, contains('lleva 2 números y el máximo por persona es 1 número'));
      expect(a.noCabeCompleto('p1'), isFalse);
    });

    test('lo que va a armar_san: 5 personas y 7 cobros (quien lleva 2, con 2 cobros de 1)', () {
      final Armado a = elDeAlexis().acomodar(semilla: 'K7M2-QX9P').armado;
      final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) d =
          datosDeArmar(a, soloPedidos: false);
      expect(d.gente.length, 5);
      int cobros = 0;
      for (final Map<String, Object?> g in d.gente) {
        final List<Object?> c = g['cobros']! as List<Object?>;
        cobros += c.length;
        for (final Object? x in c) {
          expect((x! as Map<String, Object?>)['numeros'], 1);
        }
        expect(c.length, g['numeros']);
      }
      expect(cobros, 7);
    });

    test('borrador y san guardado con varios turnos se reabren sin juntarlos', () {
      final Armado a = elDeAlexis().acomodar(semilla: 'K7M2-QX9P').armado;
      final Armado b = armadoDeJson(armadoAJson(a));
      expect(b.fechasDe('p1'), a.fechasDe('p1'));
      expect(b.cuadra, isTrue);
      final Armado viejo = armadoDeJson(<String, Object?>{
        ...armadoAJson(a),
        'marcas': <String, Object?>{'p1': Armado.marcaPartida},
      });
      expect(viejo.marcas, isEmpty);
      final Armado abierto = armadoInicial(sanArmado(contabilidad, a));
      final String p1 = abierto.personas.firstWhere((PersonaArmada p) => p.nombre == 'Ana Prueba').id;
      expect(abierto.fechasDe(p1), a.fechasDe('p1'));
      expect(abierto.pendientesDe(p1), 0);
    });

    test('textos: todas las fechas y lo que llega en cada una', () {
      expect(frasePuestos(<DateTime>[DateTime(2026, 12, 17)]), 'el 17 dic');
      expect(frasePuestos(<DateTime>[DateTime(2026, 12, 17), DateTime(2027, 3, 17)]), 'el 17 dic y el 17 mar');
      expect(frasePuestos(<DateTime>[DateTime(2026, 12, 17), DateTime(2027, 1, 17), DateTime(2027, 3, 17)]),
          'el 17 dic, el 17 ene y el 17 mar');
      final String msj = mensajeInvitacionPersonal(
        nombre: 'Pedro Prueba',
        organiza: 'Ana P.',
        san: 'San del 17',
        unidades: 2,
        cuota: 1000,
        frecuencia: 'mensual',
        fechaCobro: DateTime(2027, 1, 17),
        fechasCobro: <DateTime>[DateTime(2027, 1, 17), DateTime(2027, 4, 17)],
        enlace: 'https://ejemplo.invalid/u/x', moneda: Moneda.dop
      );
      expect(msj, contains('2 números, RD\$2,000 mensual.'));
      expect(msj, contains('Cobras el 17 ene y el 17 abr.'));
      final Armado a = elDeAlexis().acomodar(semilla: 'K7M2-QX9P').armado;
      // 7,000 de cobro menos su cuota de 2,000 en cada una de sus dos fechas.
      expect(a.lineaLleganDe('p4', moneda: Moneda.dop), contains('RD\$5,000'));
      expect(a.lineaLleganDe('p2', moneda: Moneda.dop), 'Le llegan RD\$6,000 (menos su cuota de esa fecha).');
    });
  });

  group('servidor simulado estricto con las reglas de DB43', () {
    ServidorFalso falso(String orden) {
      final ServidorFalso f = servidorConSesion();
      f.estricto = true;
      f.tablas['sanes']!.add(filaSan(id: 's-1', cupo: 7, numerosPorFecha: 1, tope: null, orden: orden, medios: false));
      return f;
    }

    Future<Object?> armar(ServidorFalso f, Armado a) {
      final ({List<Map<String, Object?>> fechas, List<Map<String, Object?>> gente}) d =
          datosDeArmar(a, soloPedidos: false);
      return f.rpc('armar_san', <String, Object?>{'p_san': 's-1', 'p_fechas': d.fechas, 'p_gente': d.gente});
    }

    test('acepta dos cobros de la misma persona en fechas distintas', () async {
      await armar(falso('a_mano'), elDeAlexis().acomodar(semilla: 'K7M2-QX9P').armado);
    });

    test('rechaza un cobro de más de lo que cobra una fecha y dos cobros en la misma fecha', () async {
      final ServidorFalso f = falso('a_mano');
      final Map<String, Object?> base = <String, Object?>{
        'p_san': 's-1',
        'p_fechas': <Object?>[for (int i = 1; i <= 7; i++) <String, Object?>{'n': i, 'fecha': '2027-0$i-17'}],
      };
      await expectLater(
          f.rpc('armar_san', <String, Object?>{
            ...base,
            'p_gente': <Object?>[
              <String, Object?>{'yo': true, 'numeros': 7, 'cobros': <Object?>[<String, Object?>{'n': 1, 'numeros': 2}]},
            ],
          }),
          throwsA(isA<ErrorDeServidor>().having((ErrorDeServidor e) => e.mensaje, 'mensaje',
              'Una persona no puede llevar más números de los que se cobran en una fecha.')));
      await expectLater(
          f.rpc('armar_san', <String, Object?>{
            ...base,
            'p_gente': <Object?>[
              <String, Object?>{
                'yo': true,
                'numeros': 2,
                'cobros': <Object?>[<String, Object?>{'n': 1, 'numeros': 1}, <String, Object?>{'n': 1, 'numeros': 1}],
              },
            ],
          }),
          throwsA(isA<ErrorDeServidor>()));
    });
  });

  // ---------- R3 de punta a punta con test/lista_estructura_real.xlsx ----------

  Uint8List bytes() => File('test/lista_estructura_real.xlsx').readAsBytesSync();

  const List<String> meses = <String>['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  /// El primer 17 después de hoy (en el modo real «hoy» es el día de verdad): hasta el 16 dic 2026 es el
  /// 17 dic 2026 del archivo; después la prueba sigue sirviendo con las mismas filas un mes más adelante.
  DateTime primerDiecisiete() {
    final DateTime n = DateTime.now();
    DateTime d = DateTime(n.year, n.month, 17);
    if (!d.isAfter(DateTime(n.year, n.month, n.day))) d = DateTime(n.year, n.month + 1, 17);
    return d;
  }

  String texto(DateTime d) => '${d.day} ${meses[d.month - 1]} ${d.year}';

  /// Las filas del archivo. Si hoy ya pasó el 16 dic 2026, las dos fechas se corren al próximo 17 (misma estructura).
  List<FilaImportada> filasDelArchivo() {
    final List<FilaImportada> f = leerTabla(tablaDeXlsx(bytes())).filas;
    expect(f[0].fecha, DateTime(2026, 12, 17));
    expect(f[3].fecha, DateTime(2027, 1, 17));
    final DateTime d1 = primerDiecisiete();
    final DateTime d2 = DateTime(d1.year, d1.month + 1, 17);
    if (d1 == DateTime(2026, 12, 17)) return f;
    return <FilaImportada>[
      for (int i = 0; i < f.length; i++)
        i == 0 ? f[i].copiar(fechaTexto: texto(d1)) : (i == 3 ? f[i].copiar(fechaTexto: texto(d2)) : f[i]),
    ];
  }

  /// El servidor estricto (DB43) que crea el san con lo que le mandó `crear_san` y, con `armar_san`, guarda
  /// las fechas, la gente y los cobros (así las invitaciones y las cuentas salen de lo guardado).
  ServidorFalso servidorR3() {
    final ServidorFalso f = servidorConSesion();
    f.estricto = true;
    f.respuestasRpc['crear_san'] = 's-9';
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion == 'crear_san') {
        final Map<String, Object?> p = d['p']! as Map<String, Object?>;
        f.tablas['sanes']!.add(filaSan(
            id: 's-9', nombre: 'San de Excel', modalidad: 'por_numeros', cupo: p['cupo']! as int,
            numerosPorFecha: p['numeros_por_fecha']! as int, tope: p['tope_por_persona'] as int?,
            orden: '${p['orden']}', medios: false, estado: 'formando', organizadoraId: 'p-1',
            primerPago: '${p['primer_pago']}', dias: <int>[for (final Object? x in p['dias']! as List<Object?>) x! as int]));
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

  testWidgets('R3: el Excel del piloto con «Sí, soy esta fila» crea un san a mano, arma 7 cobros y cae en «Invitaciones»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorR3();
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    final List<FilaImportada> filas = filasDelArchivo();
    final DateTime d1 = filas[0].fecha!;
    final DateTime d2 = filas[3].fecha!;
    claveNavegador.currentState!.pushNamed('/nuevo',
        arguments: DatosExcel(filas: filas, valor: 1000, conEnlace: true, yoFila: 0));
    await tester.pumpAndSettle();
    await escribirCampo(tester, 'Nombre del san', 'San de Excel');
    await seguirPregunta(tester);
    // Las fechas del Excel ya dicen cada cuánto y el primer pago: queda cuántos cobran por fecha.
    await durarFechas(tester);
    expect(find.text('¿Cómo se decide quién cobra primero?'), findsNothing);
    await tocarTexto(tester, 'Directo a quien cobra');
    await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.textContaining('Respetamos la fecha del Excel y MiSan pone la otra; puedes moverla en Armar.'), findsOneWidget);
    expect(find.text('Sin tope'), findsOneWidget);
    expect(find.textContaining('lleva 2 números y en cada fecha'), findsNothing);
    await tocarTexto(tester, 'Crear san');
    await tester.pumpAndSettle();

    final Map<String, Object?> crear =
        f.datosRpc.lastWhere(((String, Map<String, Object?>) x) => x.$1 == 'crear_san').$2['p']! as Map<String, Object?>;
    expect(crear['orden'], 'a_mano');
    expect(crear['tope_por_persona'], isNull);
    expect(crear['cupo'], 7);
    expect(crear['numeros_por_fecha'], 1);
    expect(crear['primer_pago'], fechaIso(d1));

    final Map<String, Object?> armar =
        f.datosRpc.lastWhere(((String, Map<String, Object?>) x) => x.$1 == 'armar_san').$2;
    final List<Object?> fechas = armar['p_fechas']! as List<Object?>;
    expect(fechas.length, 7);
    final List<Map<Object?, Object?>> gente = <Map<Object?, Object?>>[
      for (final Object? g in armar['p_gente']! as List<Object?>) g! as Map<Object?, Object?>,
    ];
    expect(gente.length, 5);
    List<Map<Object?, Object?>> cobrosDe(Map<Object?, Object?> g) =>
        <Map<Object?, Object?>>[for (final Object? c in g['cobros']! as List<Object?>) c! as Map<Object?, Object?>];
    expect(gente.fold<int>(0, (int a, Map<Object?, Object?> g) => a + cobrosDe(g).length), 7);
    final Map<Object?, Object?> yo = gente.singleWhere((Map<Object?, Object?> g) => g['yo'] == true);
    expect(yo['numeros'], 2);
    expect(cobrosDe(yo).length, 2);
    expect(cobrosDe(yo).where((Map<Object?, Object?> c) => c['n'] == 1 && c['pedido'] == true).length, 1);
    final Map<Object?, Object?> pedro = gente.singleWhere((Map<Object?, Object?> g) => g['nombre'] == 'Pedro Rosario');
    expect(cobrosDe(pedro).length, 2);
    expect(cobrosDe(pedro).where((Map<Object?, Object?> c) => c['n'] == 2 && c['pedido'] == true).length, 1);
    for (final Map<Object?, Object?> g in gente) {
      expect(cobrosDe(g).map((Map<Object?, Object?> c) => c['n']).toSet().length, cobrosDe(g).length);
    }

    // FINAL: «Invitaciones» con las 4 personas.
    expect(find.widgetWithText(AppBar, 'Invitaciones'), findsOneWidget);
    for (final String n in <String>['Luis Gomez', 'Marta Diaz', 'Pedro Rosario', 'Carla Nunez']) {
      expect(find.text(n), findsOneWidget);
    }
    expect(find.text('Enviar invitación'), findsNWidgets(4));

    // Cada mensaje con sus números, lo que paga y TODAS sus fechas.
    final San san = sanPorId('s-9')!;
    final List<PorInvitar> porInvitar = await porInvitarDelSan('s-9');
    expect(porInvitar.length, 4);
    for (final PorInvitar p in porInvitar) {
      final Miembro mi = san.participaciones.firstWhere((Participacion x) => x.miembro.nombre == p.nombre).miembro;
      final List<DateTime> suyas = fechasDeCobroDe(san, mi);
      final bool dos = p.nombre == 'Pedro Rosario';
      expect(suyas.length, dos ? 2 : 1, reason: p.nombre);
      expect(p.mensaje, contains(dos ? 'llevas 2 números y pagas RD\$2,000 cada mes' : 'llevas 1 número y pagas RD\$1,000 cada mes'),
          reason: p.mensaje);
      if (dos) {
        expect(
            p.mensaje,
            contains('Cobras 2 veces, RD\$7,000 cada vez: ${suyas.map((DateTime d) => 'el ${fechaLarga(d).toLowerCase()}').join(' y ')}.'),
            reason: p.mensaje);
        expect(suyas, contains(d2));
      } else {
        expect(p.mensaje, contains('Cobras RD\$7,000 el ${fechaLarga(suyas.single).toLowerCase()}.'), reason: p.mensaje);
      }
    }

    // Cobros: quien lleva 2 paga RD$2,000 en cada fecha y en cada una de sus dos fechas se le netea.
    final Miembro pe = san.participaciones.firstWhere((Participacion x) => x.miembro.nombre == 'Pedro Rosario').miembro;
    final Miembro lu = san.participaciones.firstWhere((Participacion x) => x.miembro.nombre == 'Luis Gomez').miembro;
    int vistas = 0;
    for (int i = 0; i < san.fechasCobro.length; i++) {
      final DesgloseCobro? dp = desgloseDeCobro(san, pe, i);
      if (dp != null) {
        vistas++;
        expect(dp.cuotaPropia, 2000);
        expect(dp.turno, 7000);
        expect(dp.neto, 5000);
      }
      final DesgloseCobro? dl = desgloseDeCobro(san, lu, i);
      if (dl != null) expect(dl.neto, 6000);
    }
    expect(vistas, 2);
    expect(san.fechasCobro, contains(d1));
    // PASO 1: quien cobra en dos fechas todavía no ve «Dividir»; quien cobra en una, sí.
    expect(contextoDeSan(san, de: pe), isNull);
    expect(contextoDeSan(san, de: lu), isNotNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('paso a paso por números (conectado): pregunta quién cobra primero; con sorteo el máximo es lo que cobra una fecha',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/nuevo');
    await tester.pumpAndSettle();
    if (find.text('¿Qué quieres hacer?').evaluate().isNotEmpty) await tocarTexto(tester, 'Crear un san');
    await escribirCampo(tester, 'Nombre del san', 'San de prueba');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'No, cada quien lleva los números que quiera');
    await escribirCampo(tester, 'Cada número paga (RD\$)', '1000');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Mensual');
    await seguirPregunta(tester);
    await seguirPregunta(tester);
    await escribirCampo(tester, 'Números', '7');
    await seguirPregunta(tester);
    await durarFechas(tester);
    expect(find.text('¿Cómo se decide quién cobra primero?'), findsOneWidget);
    expect(find.text(textoSubtituloAMano), findsOneWidget);
    expect(find.text(textoSubtituloSorteo(1)), findsOneWidget);
    expect(textoSubtituloSorteo(4), 'MiSan sortea las fechas. Cada persona lleva hasta 4 números y los cobra todos el mismo día.');
    await tocarTexto(tester, 'Que lo sortee la app');
    await seguirPregunta(tester); // por números, el sorteo espera «Seguir»
    expect(find.text('¿Cuántos números puede llevar una persona?'), findsOneWidget);
    expect(find.textContaining('Con sorteo, cada persona lleva hasta 1 número.'), findsOneWidget);
    expect(find.text('Sin tope'), findsNothing);
    await tocarTexto(tester, 'Pongo otro máximo');
    expect(find.textContaining('el san tiene que ser con fechas a mano'), findsOneWidget);
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Yo los asigno');
    if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) await tocarTexto(tester, 'Directo a quien cobra');
    if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('Lo sortea la app'), findsOneWidget);
    // Cambiar a fechas a mano desde el resumen: el máximo pasa a «Sin tope».
    await tocarTexto(tester, 'Lo sortea la app');
    await tocarTexto(tester, 'Yo pongo las fechas');
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text('Tú pones las fechas'), findsOneWidget);
    expect(find.text('Sin tope'), findsOneWidget);
    expect(textoSubtituloSinTope, 'Cada quien lleva los números que quiera. Cada número cobra en su propia fecha.');
    expect(textoSubtituloMaximo, 'Tú decides hasta cuántos números puede llevar una persona.');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
