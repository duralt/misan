import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/celular_propio.dart';
import 'package:misan/pantallas/armar.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/modo.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/sin_terminar.dart' show armadoAJson;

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

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  group('crear con medios y orden', () {
    SanNuevo nuevo({int porFecha = 4, int tope = 1, OrdenSan orden = OrdenSan.sorteo}) => SanNuevo(
          nombre: 'San de prueba',
          cuota: 1000,
          participantes: 3,
          calendario: const Calendario(Frecuencia.mensual, <int>[15]),
          primerPago: DateTime(2030, 1, 15),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          numerosPorFecha: porFecha,
          topeNumeros: tope,
          medios: true,
          orden: orden,
        );

    test('el tope de ½ se manda como 0.5 (no se omite) y los demás sin truncar', () {
      final Map<String, Object?> d = datosDeCrear(nuevo());
      expect(d['tope_por_persona'], 0.5);
      expect(d['mis_numeros'], 0.5);
      expect(d['numeros_por_fecha'], 2);
      expect(d['cupo'], 6);
    });

    test('números por fecha de 1½: error en pantalla antes de llamar', () {
      expect(() => datosDeCrear(nuevo(porFecha: 3)), throwsA(isA<ErrorDeServidor>()));
    });

    test('«Ya tienen el orden» (acuerdo o papelitos) va como a_mano y se relee como acuerdo', () {
      expect(ordenDelServidor(OrdenSan.acuerdo), 'a_mano');
      expect(ordenDelServidor(OrdenSan.papelitos), 'a_mano');
      expect(ordenDe('a_mano'), OrdenSan.acuerdo);
    });
  });

  test('hidratación: quien salió no paga ni cobra; quien organiza con un cobro tomado sale en sus dos fechas', () {
    modoRealForzado = true;
    addTearDown(() => modoRealForzado = null);
    final Miembro ana = miembroReal(id: 'p-1', nombre: 'Ana Pérez');
    final List<San> sanes = armarSanes(
      sanes: <Map<String, Object?>>[
        filaSan(organizadoraId: 'p-1', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null, medios: false),
      ],
      miembros: <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 2, rol: 'organizadora'),
        filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1),
        filaMiembro('m-3', 's-1', 'p-3', 'Félix Paz', 1, estado: 'salio'),
      ],
      fechas: <Map<String, Object?>>[
        filaFecha('f-1', 's-1', 1, '2030-01-15'),
        filaFecha('f-2', 's-1', 2, '2030-02-15'),
        filaFecha('f-3', 's-1', 3, '2030-03-15'),
      ],
      cobros: <Map<String, Object?>>[
        filaCobro('c-1', 'f-1', 'm-1', 1),
        filaCobro('c-2', 'f-2', 'm-2', 1),
        // Félix salió: su cobro de marzo lo tomó Ana (y la fila vieja, si quedara, no cuenta).
        <String, Object?>{...filaCobro('c-3', 'f-3', 'm-1', 1), 'tomado_de': 'm-3'},
        filaCobro('c-4', 'f-3', 'm-3', 1),
      ],
      personaId: 'p-1',
      yoMismo: ana,
    );
    final San s = sanes.single;
    expect(s.participaciones.map((Participacion p) => p.miembro.nombre).toList(), <String>['Ana Pérez', 'Berta Luna']);
    expect(s.cobros.map((List<Cobro> f) => f.map((Cobro c) => c.miembro.corto).join(',')).toList(),
        <String>['Ana P.', 'Berta L.', 'Ana P.']);
  });

  test('«Cómo se comprueba»: clave, cuántos entraron y lo que sale al repetir vienen del servidor', () async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    f.respuestasRpc['ver_sorteo'] = <String, Object?>{
      'clave': 'a1b2c3',
      'entrada': <String, Object?>{
        'entran': <Object?>[<String, Object?>{}, <String, Object?>{}, <String, Object?>{}],
      },
      'fuera': <Object?>[<String, Object?>{}],
    };
    f.respuestasRpc['repetir_sorteo'] = <String, Object?>{'estado': 'igual', 'igual': true};
    final ({String clave, int entraron, int fuera, RepeticionSorteo repeticion}) c = await comprobarSorteoReal('s-1');
    expect(c.clave, 'a1b2c3');
    expect(c.entraron, 3);
    expect(c.fuera, 1);
    expect(c.repeticion.saleIgual, isTrue);
    expect(datosDe(f, 'ver_sorteo'), <String, Object?>{'p_san': 's-1'});
    expect(datosDe(f, 'repetir_sorteo'), <String, Object?>{'p_san': 's-1'});
    f.respuestasRpc['repetir_sorteo'] = <String, Object?>{
      'estado': 'movido',
      'igual': false,
      'diferencias': <Object?>[<String, Object?>{'nombre': 'Elsa Mora'}],
    };
    final ({String clave, int entraron, int fuera, RepeticionSorteo repeticion}) m = await comprobarSorteoReal('s-1');
    expect(m.repeticion.saleIgual, isFalse);
    expect(m.repeticion.movidos, <String>['Elsa Mora']);
    expect(m.repeticion.igual, 2);
  });

  testWidgets('responder_invitacion: el error del servidor se ve', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['miembros']![1] = filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, estado: 'invitado');
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/invitacion');
    // Aceptar primero revisa el celular propio: se lee antes para que el fallo caiga en responder_invitacion.
    await celularPropio.cargar();
    f.fallarCon(ErrorDeServidor('El san ya empezó'));
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('El san ya empezó'), findsOneWidget);
    expect(veces(f, 'responder_invitacion'), 1);
    await cerrar(tester);
  });

  testWidgets('doble toque en «Unirme»: una sola llamada', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'igual',
        'frecuencia': 'mensual',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta L.',
        'lugares_libres': 3,
        'medios': false,
        'ganancia_pct': 0,
      },
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    f.demora = const Duration(milliseconds: 30);
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pump();
    await tester.tap(find.text('Sí, entrar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'unirse_con_clave'), 1);
    await cerrar(tester);
  });

  group('sanes sin terminar en el servidor', () {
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

    ServidorFalso conBorrador() {
      final ServidorFalso f = servidorConSesion();
      f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1', medios: false));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
      f.respuestasRpc['mis_borradores'] = <Object?>[
        <String, Object?>{'id': 'b-1', 'nombre': 'San de ejemplo', 'tocado': '2030-01-01T10:00:00Z', 'se_borra': '2030-01-31'},
      ];
      f.respuestasRpc['leer_borrador'] = borrador();
      return f;
    }

    testWidgets('Inicio lo enseña; «Seguir» lo lee y abre Armar con lo guardado; al salir sin cambios no llama',
        (WidgetTester tester) async {
      final ServidorFalso f = conBorrador();
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester);
      expect(find.text('Sin terminar · Se borra el 31 ene'), findsOneWidget);
      await tester.tap(find.text('Sin terminar · Se borra el 31 ene'));
      await tester.pumpAndSettle();
      expect(datosDe(f, 'leer_borrador'), <String, Object?>{'p_id': 'b-1'});
      expect(find.byType(PantallaArmar), findsOneWidget);
      expect(find.textContaining('Elsa'), findsWidgets);
      // Sin cambios no se vuelve a guardar al salir.
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(veces(f, 'guardar_borrador'), 0);
      await cerrar(tester);
    });

    testWidgets('«Borrar» en Sanes llama una vez a borrar_borrador', (WidgetTester tester) async {
      final ServidorFalso f = conBorrador();
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/sanes');
      await tester.ensureVisible(find.text('Borrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'borrar_borrador'), 1);
      expect(datosDe(f, 'borrar_borrador'), <String, Object?>{'p_id': 'b-1'});
      expect(find.text('Borrar'), findsNothing);
      await cerrar(tester);
    });

    test('guardar_borrador manda el san y lo armado, y recuerda el borrador', () async {
      final ServidorFalso f = servidorConSesion();
      prepararReal(f);
      f.respuestasRpc['guardar_borrador'] = 'b-9';
      final San san = armarSanes(
        sanes: <Map<String, Object?>>[filaSan(organizadoraId: 'p-1')],
        miembros: const <Map<String, Object?>>[],
        fechas: const <Map<String, Object?>>[],
        cobros: const <Map<String, Object?>>[],
        personaId: 'p-1',
        yoMismo: miembroReal(id: 'p-1', nombre: 'Ana Pérez'),
      ).single;
      final Armado a = Armado(
        fechas: <DateTime>[DateTime(2030, 1, 15)],
        personas: <PersonaArmada>[PersonaArmada('p1', elsa)],
        puestos: const <Puesto>[Puesto('p1', 2)],
        cupo: 2,
        porFecha: 2,
        tope: 2,
        cuota: 1000,
      );
      expect(await guardarBorradorArmar(san, a), 'b-9');
      final Map<String, Object?> d = datosDe(f, 'guardar_borrador');
      expect(d['p_id'], isNull);
      expect(d['p_nombre'], 'San de ejemplo');
      expect((d['p_datos']! as Map<String, Object?>)['san_id'], 's-1');
      expect(sanesReales.borradorDeSan['s-1'], 'b-9');
      // El segundo guardado va al mismo borrador.
      await guardarBorradorArmar(san, a);
      expect(datosDe(f, 'guardar_borrador')['p_id'], 'b-9');
    });
  });

  testWidgets('Apariencia en el modo real no enseña datos de muestra', (WidgetTester tester) async {
    prepararReal(servidorConSesion());
    telefonoReal(tester);
    await abrir(tester, '/apariencia');
    expect(find.textContaining('Ejemplo'), findsWidgets);
    expect(find.textContaining('15 dic'), findsNothing);
    expect(find.text('RD\$20,000'), findsNothing);
    await cerrar(tester);
  });
}
