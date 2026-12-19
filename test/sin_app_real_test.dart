import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show miembroImportado;
import 'package:misan/main.dart';
import 'package:misan/sin_terminar.dart' show armadoAJson;
import 'package:misan/pantallas/sin_app.dart' show textoAvisale;
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/grupo.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.20.0 conectado: personas «sin la app» (`miembros.sin_app`, `anotar_pago_por`, `llevar_sin_app`,
/// `invitar_a_la_app`, `pagos.anotado_por`, `armar_san` con `sin_app`, borradores con `san_id`).
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  /// El san de ejemplo; Dora (m-4) va sin la app. Si [anaOrganiza], organiza Ana (la sesión).
  ServidorFalso conSinApp({bool anaOrganiza = true, String estado = 'activo'}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0] = filaSan(organizadoraId: anaOrganiza ? 'p-1' : 'p-2', estado: estado);
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2, rol: anaOrganiza ? 'miembro' : 'organizadora'),
      filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: anaOrganiza ? 'organizadora' : 'miembro'),
      filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 0.5, estado: 'invitado'),
      <String, Object?>{...filaMiembro('m-4', 's-1', null, 'Dora Sosa', 0.5), 'sin_app': true},
    ];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-1', 'fecha_id': 'f-1', 'n': 1, 'fecha': '2030-01-15', 'miembro_id': 'm-4',
        'nombre': 'Dora Sosa', 'debe': 500, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0,
        'cuota_propia': 500, 'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0, //
      },
    ];
    return f;
  }

  Finder filaDe(String nombre) => find.ancestor(of: find.text(nombre), matching: find.byType(Fila)).first;

  Future<void> irAMiembros(WidgetTester tester) async {
    await abrir(tester, '/san/s-1');
    await tocar(tester, find.text('Miembros'));
  }

  testWidgets('quien organiza ve «Sin la app · la llevas tú» y anota el pago con anotar_pago_por',
      (WidgetTester tester) async {
    final ServidorFalso f = conSinApp();
    prepararReal(f);
    await irAMiembros(tester);
    final Finder dora = filaDe('Dora Sosa');
    expect(find.descendant(of: dora, matching: find.textContaining('Sin la app · la llevas tú')), findsOneWidget);
    expect(find.descendant(of: dora, matching: find.textContaining('Falta que acepte')), findsNothing);
    // F20: a la vista solo «Anotar que pagó»; lo demás, en el menú ⋮.
    expect(find.descendant(of: dora, matching: find.text('Avísale')), findsNothing);
    expect(find.descendant(of: dora, matching: find.text('Pasarla a la app')), findsNothing);
    expect(find.descendant(of: dora, matching: find.byTooltip('Más opciones de Dora S.')), findsOneWidget);
    await tocar(tester, find.descendant(of: dora, matching: find.text('Anotar que pagó')));
    expect(find.textContaining('ya te pagó RD\$500?'), findsOneWidget);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Sí, ya me pagó'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(veces(f, 'anotar_pago_por'), 1);
    expect(datosDe(f, 'anotar_pago_por'), <String, Object?>{'p_fecha': 'f-1', 'p_miembro': 'm-4'});
    await cerrar(tester);
  });

  testWidgets('el «no» del servidor al anotar se ve tal cual', (WidgetTester tester) async {
    final ServidorFalso f = conSinApp();
    prepararReal(f);
    await irAMiembros(tester);
    await tocar(tester, find.descendant(of: filaDe('Dora Sosa'), matching: find.text('Anotar que pagó')));
    f.fallarCon(ErrorDeServidor('Esa persona usa la app: su pago lo envía ella'));
    await tocar(tester, find.text('Sí, ya me pagó'));
    expect(find.text('Esa persona usa la app: su pago lo envía ella'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('quien no organiza ve «Sin la app» y «Anotado por…», sin botones', (WidgetTester tester) async {
    final ServidorFalso f = conSinApp(anaOrganiza: false);
    f.tablas['pagos'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'g-1', 'fecha_id': 'f-1', 'de_miembro_id': 'm-4', 'para_miembro_id': 'm-1', 'tipo': 'cuota',
        'monto': 500, 'estado': 'confirmado', 'captura_path': null, 'enviado': '2030-01-14T10:00:00Z',
        'cubierta_id': null, 'salida_id': null, 'anotado_por': 'p-2', //
      },
    ];
    prepararReal(f);
    await irAMiembros(tester);
    final Finder dora = filaDe('Dora Sosa');
    expect(find.descendant(of: dora, matching: find.textContaining('Sin la app · Anotado por Berta Luna')), findsOneWidget);
    expect(find.textContaining('la llevas tú'), findsNothing);
    expect(find.text('Anotar que pagó'), findsNothing);
    expect(find.text('Pasarla a la app'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con el san sin empezar: «La llevo yo» y «Ahora tiene la app» llaman llevar_sin_app',
      (WidgetTester tester) async {
    final ServidorFalso f = conSinApp(estado: 'formando');
    prepararReal(f);
    await irAMiembros(tester);
    await tocar(tester, find.descendant(of: filaDe('Carlos Ruiz'), matching: find.text('La llevo yo')));
    expect(datosDe(f, 'llevar_sin_app'), <String, Object?>{'p_miembro': 'm-3', 'p_si': true});
    f.fallarCon(ErrorDeServidor('Esa persona ya tiene cuenta en MiSan: tiene que aceptar ella.'));
    // F20: lo de Dora (sin la app) va en su menú ⋮.
    await tocar(tester, find.byTooltip('Más opciones de Dora S.'));
    await tocar(tester, find.text('Ahora tiene la app'));
    expect(datosDe(f, 'llevar_sin_app'), <String, Object?>{'p_miembro': 'm-4', 'p_si': false});
    expect(find.text('Esa persona ya tiene cuenta en MiSan: tiene que aceptar ella.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Pasarla a la app» pide su código y copia su enlace si no hay celular', (WidgetTester tester) async {
    final ServidorFalso f = conSinApp();
    f.respuestasRpc['invitar_a_la_app'] = 'K7M2Q9XA';
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    prepararReal(f);
    await irAMiembros(tester);
    // F20: «Pasarla a la app» va en el menú ⋮ de Dora.
    await tocar(tester, find.byTooltip('Más opciones de Dora S.'));
    await tocar(tester, find.text('Pasarla a la app'));
    expect(veces(f, 'invitar_a_la_app'), 1);
    expect(datosDe(f, 'invitar_a_la_app'), <String, Object?>{'p_miembro': 'm-4'});
    // Tras esperar al servidor no se copia solo (Safari lo bloquea): el aviso trae «Copiar» para un toque nuevo.
    expect(copiado, isNull);
    expect(find.textContaining('está preparado'), findsOneWidget);
    await tester.tap(find.text('Copiar'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(copiado, contains('https://duralt.github.io/misan/beta/#/u/K7M2Q9XA'));
    expect(find.text('Copiamos su enlace: pégalo donde le escribas.'), findsOneWidget);
    await cerrar(tester);
  });

  test('«Avísale» lleva su fecha, su cuota del servidor y cada cuánto', () async {
    prepararReal(conSinApp());
    await sanesReales.cargar();
    final San san = sanPorId('s-1')!;
    final Miembro dora =
        san.participaciones.map((Participacion p) => p.miembro).firstWhere((Miembro m) => m.nombre == 'Dora Sosa');
    expect(textoAvisale(san, dora),
        '${dora.corto}, te anoté en San de ejemplo: te toca cobrar el 15 feb. Tu cuota es RD\$500 cada mes.');
  });

  test('armar_san manda «sin_app» y no exige teléfono a quien va sin la app', () {
    final Armado a = Armado(
      fechas: <DateTime>[DateTime(2030, 1, 15)],
      personas: <PersonaArmada>[
        PersonaArmada('p1', miembroImportado('Eva Mota', null), sinApp: true),
      ],
      puestos: const <Puesto>[Puesto('p1', 1, 0, true)],
      cupo: 1,
      porFecha: 1,
      tope: 1,
      cuota: 1000,
      escala: 1,
    );
    final Map<String, Object?> g = datosDeArmar(a, soloPedidos: false).gente.single;
    expect(g['sin_app'], isTrue);
    expect(g.containsKey('telefono'), isFalse);
    expect(a.sinTelefono, 0);
  });

  test('un borrador se encuentra por su san (san_id), aunque cambie el nombre', () async {
    final ServidorFalso f = conSinApp(estado: 'formando');
    f.respuestasRpc['mis_borradores'] = <Object?>[
      <String, Object?>{'id': 'b-1', 'nombre': 'Otro nombre', 'tocado': '2030-01-01T00:00:00Z', 'san_id': 's-1'},
    ];
    prepararReal(f);
    await sanesReales.cargar();
    f.respuestasRpc['leer_borrador'] = <String, Object?>{
      'tipo': 'armar',
      'san_id': 's-1',
      'armado': armadoAJson(armadoInicial(sanPorId('s-1')!)),
    };
    expect(sanesReales.borradores.single.sanId, 's-1');
    final bool hallado = await buscarBorradorArmar(sanPorId('s-1')!);
    expect(hallado, isTrue);
    expect(datosDe(f, 'leer_borrador'), <String, Object?>{'p_id': 'b-1'});
  });

  test('un borrador nuevo se une a su san con vincular_borrador', () async {
    final ServidorFalso f = conSinApp(estado: 'formando');
    f.respuestasRpc['guardar_borrador'] = 'b-9';
    prepararReal(f);
    await sanesReales.cargar();
    final San san = sanPorId('s-1')!;
    await guardarBorradorArmar(san, armadoInicial(san));
    expect(datosDe(f, 'vincular_borrador'), <String, Object?>{'p_borrador': 'b-9', 'p_san': 's-1'});
    await guardarBorradorArmar(san, armadoInicial(san));
    expect(veces(f, 'vincular_borrador'), 1);
  });

  testWidgets('«La llevo yo» a quien ya aceptó: se ve el mensaje del servidor', (WidgetTester tester) async {
    final ServidorFalso f = conSinApp(estado: 'formando');
    prepararReal(f);
    await irAMiembros(tester);
    f.fallarCon(ErrorDeServidor('Solo se puede llevar a quien todavía no aceptó'));
    await tocar(tester, find.descendant(of: filaDe('Carlos Ruiz'), matching: find.text('La llevo yo')));
    expect(veces(f, 'llevar_sin_app'), 1);
    expect(find.text('Solo se puede llevar a quien todavía no aceptó'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Tu ganancia» sale del servidor: quien va sin la app no suma ganancia', (WidgetTester tester) async {
    final ServidorFalso f = conSinApp();
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', gananciaPct: 5);
    Map<String, Object?> fila(String fecha, String fechaId, int n, String m, String nombre, int ganancia) =>
        <String, Object?>{
          'san_id': 's-1', 'fecha_id': fechaId, 'n': n, 'fecha': fecha, 'miembro_id': m, 'nombre': nombre,
          'debe': 0, 'enviado': 0, 'confirmado': 0, 'al_dia': true, 'bruto': 0, 'cuota_propia': 0,
          'ganancia': ganancia, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0, //
        };
    // Berta cobra directo en enero: RD$100 de ganancia. Dora (sin la app) cobra por quien organiza: 0.
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      fila('2030-01-15', 'f-1', 1, 'm-1', 'Berta Luna', 100),
      fila('2030-02-15', 'f-2', 2, 'm-4', 'Dora Sosa', 0),
    ];
    prepararReal(f);
    await irAMiembros(tester);
    // F7: Carlos cobra por quien organiza: esa comisión se descuenta al entregar.
    expect(
        find.text('Tu comisión: RD\$100 en el san (RD\$100 por cobro). Todavía no te han mandado nada. '
            'Todavía no vence ningún cobro. Faltan RD\$100 por venir. En las entregas que pasan por ti, la descuentas al '
            'entregar.'),
        findsOneWidget);
    await cerrar(tester);
  });
}
