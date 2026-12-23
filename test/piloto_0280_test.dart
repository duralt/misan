import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/pagos_reales.dart' show CuotaReal, separarParaAhora;
import 'package:misan/tema.dart';
import 'package:misan/version/version.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;
import 'package:misan/widgets/tarjeta_san.dart' show TarjetaSan;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.28.0: pulido de diseño 1 (hallazgos P0 y P1 de la crítica).
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  void telefono(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  int veces(ServidorFalso f, String fn) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == fn).length;

  testWidgets('la versión es la 0.28.1', (tester) async {
    expect(versionCompilada, '0.44.0+157');
  });

  // ---------- F41: el día de la frase sale de las fechas reales ----------

  group('F41 · frecuencia con el día de las fechas reales', () {
    // 2030-01-17 y 2030-01-24 son jueves.
    final List<DateTime> jueves = <DateTime>[DateTime(2030, 1, 17), DateTime(2030, 1, 24), DateTime(2030, 1, 31)];

    test('semanal: todas en jueves dice «los jueves» aunque lo guardado sea lunes', () {
      const Calendario lunes = Calendario(Frecuencia.semanal, <int>[1]);
      expect(frecuenciaTextoDeFechas(lunes, jueves), 'semanal (los jueves)');
    });

    test('semanal: fechas en días distintos dice solo «semanal»', () {
      const Calendario c = Calendario(Frecuencia.semanal, <int>[4]);
      expect(frecuenciaTextoDeFechas(c, <DateTime>[DateTime(2030, 1, 17), DateTime(2030, 1, 25)]), 'semanal');
    });

    test('quincenal y mensual: si las fechas cuadran con los días guardados, se dice; si no, solo la frecuencia', () {
      const Calendario q = Calendario(Frecuencia.quincenal, <int>[15, 30]);
      expect(frecuenciaTextoDeFechas(q, <DateTime>[DateTime(2030, 1, 15), DateTime(2030, 1, 30)]), 'quincenal (15 y 30)');
      expect(frecuenciaTextoDeFechas(q, <DateTime>[DateTime(2030, 1, 10), DateTime(2030, 1, 30)]), 'quincenal');
      const Calendario m = Calendario(Frecuencia.mensual, <int>[15]);
      expect(frecuenciaTextoDeFechas(m, <DateTime>[DateTime(2030, 1, 15), DateTime(2030, 2, 15)]), 'mensual (el día 15)');
      expect(frecuenciaTextoDeFechas(m, <DateTime>[DateTime(2030, 1, 16)]), 'mensual');
    });

    test('sin fechas todavía: como siempre', () {
      const Calendario c = Calendario(Frecuencia.semanal, <int>[1]);
      expect(frecuenciaTextoDeFechas(c, const <DateTime>[]), 'semanal (los lunes)');
    });

    testWidgets('la cabecera del san usa las fechas reales (enero 2030: martes 15)', (tester) async {
      telefono(tester);
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      // Lo guardado dice «semanal, los lunes»; las fechas del servidor caen en martes.
      f.tablas['sanes']![0]['frecuencia'] = 'semanal';
      f.tablas['sanes']![0]['dias'] = <int>[1];
      f.tablas['fechas'] = <Map<String, Object?>>[
        filaFecha('f-1', 's-1', 1, '2030-01-15'),
        filaFecha('f-2', 's-1', 2, '2030-01-22'),
      ];
      prepararReal(f);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      claveNavegador.currentState!.pushNamed('/san/s-1');
      await tester.pumpAndSettle();
      // En el teléfono la línea del precio va en píldoras; el lector la dice entera.
      expect(find.bySemanticsLabel(RegExp(r'semanal \(los martes\)')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'los lunes')), findsNothing);
      await cerrar(tester);
    });
  });

  // ---------- F14: un solo criterio de fecha ----------

  test('F14 · «para ahora» es lo vencido y lo de hoy; lo demás, más adelante por fecha', () {
    CuotaReal c(String san, String fecha) => CuotaReal.deFila(<String, Object?>{
          'san_id': san, 'fecha_id': 'f-$san-$fecha', 'n': 1, 'fecha': fecha, 'miembro_id': 'm-2', 'nombre': 'Ana',
          'debe': 1000, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0, 'cuota_propia': 0,
          'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
        });
    final r = separarParaAhora(<CuotaReal>[
      c('b', '2026-12-24'),
      c('a', '2026-12-17'),
      c('a', '2026-12-09'),
      c('b', '2026-12-03'),
    ], DateTime(2026, 12, 9));
    expect(r.ahora.map((CuotaReal x) => x.fechaId).toList(), <String>['f-a-2026-12-09', 'f-b-2026-12-03']);
    expect(r.masAdelante.map((CuotaReal x) => x.fechaId).toList(), <String>['f-a-2026-12-17', 'f-b-2026-12-24']);
  });

  // ---------- F1, F2, F3 y F13: Inicio, Sanes y Pagos ----------

  Map<String, Object?> sanArmandose(String id, String nombre) =>
      filaSan(id: id, nombre: nombre, estado: 'formando', organizadoraId: 'p-1', medios: false);

  testWidgets('F1 y F3: lo que me toca no lleva sanes por armar; «Para organizar (4)» muestra 3 y «Ver 1 más»; el estado va en la píldora de la tarjeta',
      (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.addAll(<Map<String, Object?>>[
      for (int i = 1; i <= 4; i++) sanArmandose('s-$i', 'San $i'),
    ]);
    f.tablas['miembros'] = <Map<String, Object?>>[
      for (int i = 1; i <= 4; i++) filaMiembro('m-$i', 's-$i', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Para organizar (4)'), findsOneWidget);
    expect(find.text('PARA ORGANIZAR (4)'), findsOneWidget);
    // Lo que me toca (aquí, «Nada por ahora») sale antes y no lleva las tareas de organizar.
    expect(tester.getTopLeft(find.text('Nada por ahora')).dy,
        lessThan(tester.getTopLeft(find.text('PARA ORGANIZAR (4)')).dy));
    expect(find.text('Se está armando: falta empezarlo'), findsNWidgets(3));
    expect(find.text('Ver 1 más'), findsOneWidget);
    await tester.tap(find.text('Ver 1 más'));
    await tester.pumpAndSettle();
    expect(find.text('Se está armando: falta empezarlo'), findsNWidgets(4));
    expect(find.text('Ver 1 más'), findsNothing);
    // F3 (0.37.0): el estado va dentro de la tarjeta de cada san, en su píldora; nunca suelto entre tarjetas.
    expect(find.descendant(of: find.byType(TarjetaSan), matching: find.text('Armándose')), findsNWidgets(4));
    expect(find.text('Armándose'), findsNWidgets(4));
    await cerrar(tester);
  });

  testWidgets('F2 y F13: «N cuotas por pagar · RD\$X» con las atrasadas y sus sanes; en Pagos, «Atrasada» en rojo con icono',
      (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    Map<String, Object?> cuota(String fecha, String fechaId, int n) => <String, Object?>{
          'san_id': 's-1', 'fecha_id': fechaId, 'n': n, 'fecha': fecha, 'miembro_id': 'm-2', 'nombre': 'Ana Pérez',
          'debe': 1000, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0, 'cuota_propia': 0,
          'ganancia': 0, 'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
        };
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2020-01-15', 'f-1', 1),
      cuota('2020-02-15', 'f-2', 2),
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    // La ficha «Te toca»: el total grande, cuántas cuotas y de qué san, y «Ver mis cuotas» (son varias).
    expect(find.text('RD\$2,000'), findsOneWidget);
    expect(find.text('2 cuotas por pagar · San de ejemplo'), findsOneWidget);
    expect(find.text('Ver mis cuotas'), findsOneWidget);
    expect(find.text('2 atrasadas'), findsOneWidget); // F50: un solo san, no se repite
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pagos')));
    await tester.pumpAndSettle();
    expect(find.text('Atrasada'), findsNWidgets(2));
    expect(find.byIcon(Icons.schedule_rounded), findsNWidgets(2));
    final Color error = paletaMarca.claro!.error;
    expect(tester.widget<Text>(find.text('Atrasada').first).style!.color, error);
    await cerrar(tester);
  });

  // ---------- F57, F58, F59: la hoja «Tu cobro» ----------

  Map<String, Object?> fila(String id, String nombre, int monto, String estado,
          [Map<String, Object?> mas = const <String, Object?>{}]) =>
      <String, Object?>{
        'de_miembro_id': id, 'de_nombre': nombre, 'monto': monto, 'estado': estado, 'cuando': null, 'sin_app': false,
        ...mas,
      };

  Future<ServidorFalso> abrirHoja(WidgetTester tester, List<Object?> filas, {required bool anaOrganiza}) async {
    enlacesAbiertos.clear();
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    if (anaOrganiza) {
      f.tablas['sanes']![0]['organizadora_id'] = 'p-1';
      f.tablas['miembros']![0]['rol'] = 'miembro';
      f.tablas['miembros']![1]['rol'] = 'organizadora';
    }
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 0, 'neto': 2000, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 0, 'por_confirmar': 0,
      },
    ];
    f.respuestasRpc['detalle_de_cobro'] = filas;
    prepararReal(f);
    telefono(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/san/s-1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    return f;
  }

  testWidgets('F57: quien organiza ve el estado primero, «Sin la app: lo anotas tú» y «Anotar que … pagó» (una sola vez)',
      (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Doña Tita', 1000, 'falta', <String, Object?>{'sin_app': true, 'telefono': '+18095550101'}),
    ], anaOrganiza: true);
    expect(find.text('Sin la app: lo anotas tú'), findsOneWidget);
    expect(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')), findsNothing);
    expect(find.text('Escribirle por WhatsApp'), findsOneWidget);
    expect(find.text('Sin la app · la llevas tú'), findsNothing);
    // El estado del pago va antes que «Sin la app».
    expect(find.text('Falta'), findsWidgets);
    expect(tester.getTopLeft(find.text('Falta').first).dy,
        lessThan(tester.getTopLeft(find.text('Sin la app: lo anotas tú')).dy));
    await tester.tap(find.text('Anotar que Doña Tita pagó'));
    await tester.pumpAndSettle();
    expect(find.text('¿Doña Tita ya pagó RD\$1,000?'), findsOneWidget);
    final VoidCallback alTocar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sí, ya pagó')).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(veces(f, 'anotar_pago_por'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'anotar_pago_por').$2,
        <String, Object?>{'p_fecha': 'f-2', 'p_miembro': 'm-4'});
    await cerrar(tester);
  });

  testWidgets('F58: quien no organiza lee «Sin la app: lo anota Berta L.», sin «Anotar» ni «Recordarle»', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-4', 'Doña Tita', 1000, 'falta', <String, Object?>{'sin_app': true, 'puede_recordar': true}),
    ], anaOrganiza: false);
    expect(find.text('Sin la app: lo anota Berta L.'), findsOneWidget);
    expect(find.text('Sin la app: lo anotas tú'), findsNothing);
    expect(find.textContaining('Anotar que'), findsNothing);
    expect(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')), findsNothing);
    await cerrar(tester);
  });

  testWidgets('F59: «Falta» con icono de error, «Por confirmar» con reloj y «Confirmado» con candado', (tester) async {
    await abrirHoja(tester, <Object?>[
      fila('m-4', 'Beto R.', 1000, 'falta', <String, Object?>{'puede_recordar': true}),
      fila('m-3', 'Luz M.', 500, 'por_confirmar'),
      fila('m-5', 'Pía N.', 500, 'confirmado'),
    ], anaOrganiza: false);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    final Color error = paletaMarca.claro!.error;
    expect(tester.widget<Icon>(find.byIcon(Icons.error_outline_rounded)).color, error);
    expect(tester.widget<Icon>(find.byIcon(Icons.schedule_rounded)).color, paletaMarca.claro!.pendiente);
    expect(tester.widget<Icon>(find.byIcon(Icons.lock_outline_rounded)).color, paletaMarca.claro!.tintaSuave);
    await cerrar(tester);
  });

  testWidgets('F59: ya recordado hoy, «Recordarle» no se repite bajo el aviso', (tester) async {
    final ServidorFalso f = await abrirHoja(tester, <Object?>[
      fila('m-4', 'Yaritza M.', 1000, 'falta', <String, Object?>{'puede_recordar': true}),
    ], anaOrganiza: false);
    f.respuestasRpc['recordar_pago'] = 'aviso';
    await tester.tap(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar recordatorio'));
    await tester.pumpAndSettle();
    expect(veces(f, 'recordar_pago'), 1);
    expect(find.text('Le recordaste hoy'), findsOneWidget);
    expect(find.descendant(of: find.byType(TextButton), matching: find.textContaining('Recordarle a ')), findsNothing);
    await cerrar(tester);
  });

  // ---------- Frases con nombre corto: un solo punto ----------

  test('conPunto no duplica el punto del nombre corto', () {
    expect(conPunto('Ya le recordaste hoy a Yaritza M.'), 'Ya le recordaste hoy a Yaritza M.');
    expect(conPunto('Ya le recordaste hoy a Beto'), 'Ya le recordaste hoy a Beto.');
  });

  // ---------- F84 y F89: la invitación ----------

  Map<String, Object?> invitacion({
    int cupo = 9,
    num libres = 8,
    int cuota = 2000,
    int pct = 0,
    Object? orden = 'sorteo_app',
    Object? personas,
    Object? tope,
  }) =>
      <String, Object?>{
        'nombre': 'San de la oficina',
        'modalidad': 'igual',
        'frecuencia': 'semanal',
        'cuota': cuota,
        'cupo': cupo,
        'organizadora': 'Carmen Luisa P.',
        'lugares_libres': libres,
        'medios': false,
        'ganancia_pct': pct,
        'ganancia_por_numero': 0,
        'entran_solos': true,
        'orden': orden,
        if (personas != null) 'personas': personas,
        if (tope != null) 'tope_personas': tope,
      };

  testWidgets('F84: la invitación dice cuánto se cobra, el orden y la comisión (ninguna)', (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion()];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    expect(find.text('Cobras RD\$18,000 una vez'), findsOneWidget);
    expect(find.text('9 × RD\$2,000'), findsOneWidget);
    expect(find.text('Orden: sorteo en la app · Comisión: ninguna'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('F84: con comisión dice cuánto por cobro y para quién', (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion(pct: 5)];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    expect(find.text('Orden: sorteo en la app · Comisión: 5 % por cobro para Carmen Luisa P.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('F89: san con todas sus personas: sin números ni botones de entrar, con «Volver a Inicio»', (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion(cupo: 6, libres: 2, personas: 3, tope: 3)];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    expect(find.text('Este san ya tiene sus 3 personas. Pídele a Carmen Luisa P. que te avise si se abre un lugar.'),
        findsOneWidget);
    expect(find.text('Aceptar invitación'), findsNothing);
    expect(find.text('Sí, entrar'), findsNothing);
    expect(find.textContaining('Quedan'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Volver a Inicio'), findsOneWidget);
    await cerrar(tester);
  });
}
