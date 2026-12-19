import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/nuevo.dart' show etiquetaNuevoVisible;
import 'package:misan/pantallas/real/pagos_real.dart' show fechaDePago;
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/exportar_real.dart' show celdaDeCuadre, estadoDeCuotaTexto;
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/real/recibo.dart' show reciboDe;
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart' show ErrorDeServidor;
import 'package:misan/servidor/modo.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.40.0 «Migrar un san» (Task 2): la entrada en «Nuevo san», «¿Dónde lo llevas hoy?» y el modo migrar al crear.
/// Todo con servidor de mentira y datos inventados.
void main() {
  String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime hoyReal() {
    final DateTime n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  void pantallaAlta(WidgetTester tester, [Size tam = const Size(390, 3000)]) {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// El servidor de mentira «crea» el san s-9 cuando llega crear_san (estricto: rechaza como el real).
  ServidorFalso servidorQueCrea() {
    final ServidorFalso f = servidorConSesion();
    f.estricto = true;
    f.respuestasRpc['crear_san'] = 's-9';
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion != 'crear_san') return;
      final Map<String, Object?> p = Map<String, Object?>.from(d['p']! as Map<Object?, Object?>);
      f.tablas['sanes']!.add(filaSan(
        id: 's-9',
        nombre: '${p['nombre']}',
        modalidad: '${p['modalidad']}' == 'por_numeros' ? 'por_numeros' : 'igual',
        cupo: (p['cupo']! as num).toInt(),
        numerosPorFecha: (p['numeros_por_fecha']! as num).toInt(),
        tope: (p['tope_por_persona'] as num?)?.toInt(),
        orden: '${p['orden']}',
        medios: false,
        estado: 'formando',
        organizadoraId: 'p-1',
        primerPago: '${p['primer_pago']}',
      ));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      ];
    };
    return f;
  }

  Map<String, Object?> datosDeCrearEnviados(ServidorFalso f) => Map<String, Object?>.from(
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'crear_san').$2['p']! as Map<Object?, Object?>);

  group('datosDeCrear', () {
    test('un san que se migra manda migrar: true y el orden a mano', () {
      final SanNuevo n = SanNuevo(
        nombre: 'San de prueba',
        cuota: 1000,
        participantes: 6,
        calendario: const Calendario(Frecuencia.quincenal, <int>[15, 30]),
        primerPago: DateTime(2026, 10, 15),
        organiza: Gente.yokasta,
        orden: OrdenSan.acuerdo,
        migrar: true,
      );
      final Map<String, Object?> d = datosDeCrear(n);
      expect(d['migrar'], true);
      expect(d['orden'], 'a_mano');
      expect(d['primer_pago'], '2026-10-15');
    });

    test('un san normal no manda «migrar» y sigue como siempre', () {
      final SanNuevo n = SanNuevo(
        nombre: 'San de prueba',
        cuota: 1000,
        participantes: 6,
        calendario: const Calendario(Frecuencia.quincenal, <int>[15, 30]),
        primerPago: DateTime(2030, 1, 15),
        organiza: Gente.yokasta,
      );
      final Map<String, Object?> d = datosDeCrear(n);
      expect(d.containsKey('migrar'), isFalse);
      expect(d['orden'], 'sorteo_app');
    });
  });

  group('la entrada', () {
    testWidgets('en «¿Qué quieres hacer?» la segunda opción es «Pasar un san que ya empezó» con «NUEVO» y su línea',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
      expect(find.text('NUEVO'), etiquetaNuevoVisible(hoyReal()) ? findsOneWidget : findsNothing);
      expect(find.text('Libreta, Excel o WhatsApp'), findsOneWidget);
      final double crear = tester.getTopLeft(find.text('Crear un san')).dy;
      final double migrar = tester.getTopLeft(find.text('Pasar un san que ya empezó')).dy;
      final double calcular = tester.getTopLeft(find.text('Calcular un san primero')).dy;
      expect(crear < migrar && migrar < calcular, isTrue, reason: 'Pasar un san que ya empezó va segunda');
      await cerrar(tester);
    });

    testWidgets('sin conexión al servidor (maqueta) no se ofrece «Pasar un san que ya empezó»', (WidgetTester tester) async {
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(find.text('Pasar un san que ya empezó'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('al tocarla sale «¿Dónde lo llevas hoy?» con sus dos caminos; atrás vuelve a «¿Qué quieres hacer?»',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      expect(find.text('¿Dónde lo llevas hoy?'), findsOneWidget);
      expect(find.text('En Excel'), findsOneWidget);
      expect(find.text('Subes o pegas tu lista'), findsOneWidget);
      expect(find.text('En libreta o WhatsApp'), findsOneWidget);
      expect(find.text('Te pregunto paso a paso'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver').first);
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«En Excel» abre el importador de siempre', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      await tocarTexto(tester, 'En Excel');
      expect(find.text('Pegar desde Excel'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('sin desbordes a 360 de ancho con letra 1.3', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester, const Size(360, 800));
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      expect(find.text('¿Dónde lo llevas hoy?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });

  group('en libreta o WhatsApp (paso a paso)', () {
    testWidgets('acepta una primera fecha pasada, no pregunta el orden ni ofrece la rifa y crea con migrar y orden a mano',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorQueCrea();
      prepararReal(f);
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      await tocarTexto(tester, 'En libreta o WhatsApp');
      await escribirCampo(tester, 'Nombre del san', 'San de la libreta');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      await escribirCampo(tester, 'Cuota en RD\$', '1000');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Quincenal');
      await seguirPregunta(tester);
      expect(find.text('¿Cuándo fue la primera entrega?'), findsOneWidget);
      // F6: no hay fecha preseleccionada: «Seguir» está apagado hasta elegir una.
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownMenuItem<int>).hitTestable().first);
      await tester.pumpAndSettle();
      await seguirPregunta(tester);
      await seguirPregunta(tester); // cuántas personas (10)
      // No se pregunta cómo se decide el orden y no existe «Se rifa en cada entrega».
      expect(find.text('¿Cómo se decide quién cobra primero?'), findsNothing);
      expect(find.text('Se rifa en cada entrega'), findsNothing);
      if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) await tocarTexto(tester, 'Directo a quien cobra');
      if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) await tocarTexto(tester, 'No');
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.text('Tú pones a cada quien en su fecha.'), findsOneWidget);
      await tocarTexto(tester, 'Crear san');
      await tester.pumpAndSettle();
      final Map<String, Object?> p = datosDeCrearEnviados(f);
      expect(p['migrar'], true);
      expect(p['orden'], 'a_mano');
      expect(p['modalidad'], 'igual');
      // La primera fecha es de antes (o de hoy): el servidor de mentira la acepta solo porque es un san por migrar.
      expect('${p['primer_pago']}'.compareTo(iso(hoyReal())) <= 0, isTrue, reason: '${p['primer_pago']}');
      await cerrar(tester);
    });

    testWidgets('«Crear un san» de siempre no cambia: pregunta el orden y no manda «migrar»', (WidgetTester tester) async {
      final ServidorFalso f = servidorQueCrea();
      prepararReal(f);
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await llegarAlResumen(tester);
      await tocarTexto(tester, 'Crear san');
      await tester.pumpAndSettle();
      final Map<String, Object?> p = datosDeCrearEnviados(f);
      expect(p.containsKey('migrar'), isFalse);
      expect(p['orden'], 'sorteo_app');
      expect('${p['primer_pago']}'.compareTo(iso(hoyReal())) >= 0, isTrue, reason: 'un san normal no empieza en el pasado');
      await cerrar(tester);
    });
  });

  group('desde Excel', () {
    /// Tres personas inventadas con fechas que no siguen un calendario parejo: las dos primeras ya pasaron.
    List<FilaImportada> filasConFechasPasadas() {
      final DateTime h = hoyReal();
      String d(int dias) => fechaDMA(h.add(Duration(days: dias)));
      return <FilaImportada>[
        FilaImportada(nombre: 'Ana Pérez', telefono: '', numeros: 1, fechaTexto: d(-40)),
        FilaImportada(nombre: 'Berta Luna', telefono: '', numeros: 1, fechaTexto: d(-26)),
        FilaImportada(nombre: 'Carlos Ruiz', telefono: '', numeros: 1, fechaTexto: d(3)),
      ];
    }

    Future<ServidorFalso> aCrear(WidgetTester tester, {required bool migrar}) async {
      final ServidorFalso f = servidorQueCrea();
      prepararReal(f);
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      claveNavegador.currentState!.pushNamed('/nuevo',
          arguments: DatosExcel(filas: filasConFechasPasadas(), valor: 1000, conEnlace: true, yoFila: 0, migrar: migrar));
      await tester.pumpAndSettle();
      await escribirCampo(tester, 'Nombre del san', 'San de Excel');
      await seguirPregunta(tester);
      if (find.text('¿A quién se le paga la cuota?').evaluate().isNotEmpty) await tocarTexto(tester, 'Directo a quien cobra');
      if (find.text('¿Cobras comisión por organizar?').evaluate().isNotEmpty) await tocarTexto(tester, 'No');
      expect(find.text('Así queda tu san'), findsOneWidget);
      await tocarTexto(tester, 'Crear san');
      await tester.pumpAndSettle();
      return f;
    }

    testWidgets('en modo migrar las fechas pasadas pasan: crear_san lleva migrar, orden a mano y todas las fechas',
        (WidgetTester tester) async {
      final ServidorFalso f = await aCrear(tester, migrar: true);
      final Map<String, Object?> p = datosDeCrearEnviados(f);
      expect(p['migrar'], true);
      expect(p['orden'], 'a_mano');
      expect(p['frecuencia'], 'a_medida');
      final List<Object?> fechas = p['fechas']! as List<Object?>;
      expect(fechas.length, 3);
      expect('${fechas.first}'.compareTo(iso(hoyReal())) < 0, isTrue, reason: 'la primera fecha ya pasó y se acepta');
      await cerrar(tester);
    });

    testWidgets('sin modo migrar, una fecha pasada se rechaza como hoy', (WidgetTester tester) async {
      final ServidorFalso f = await aCrear(tester, migrar: false);
      expect(find.text('La primera fecha ya pasó.'), findsOneWidget);
      expect(datosDeCrearEnviados(f).containsKey('migrar'), isFalse);
      expect(f.tablas['sanes']!, isEmpty);
      await cerrar(tester);
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  // Task 3: «Empezar el san» de un san por migrar, los dos pasos y «Pagado antes de MiSan».
  // ---------------------------------------------------------------------------------------------------------------

  DateTime dia(int desdeHoy) => hoyReal().add(Duration(days: desdeHoy));

  String corta(DateTime d) => fechaSinDia(d);

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  /// Todo el texto que se ve (Text y RichText).
  String textoVisible(WidgetTester tester) => <String>[
        for (final RichText r in tester.widgetList<RichText>(find.byType(RichText))) r.text.toPlainText(),
      ].join(' | ');

  /// Un san por migrar de 8 personas inventadas y 8 fechas: las 5 primeras ya pasaron, las 3 últimas no. Organiza Ana
  /// (la persona de la sesión); en la fecha n cobra la persona n (la última, Ana).
  ServidorFalso sanPorMigrar({List<int>? fechas, String estado = 'formando', String? migracion = 'pendiente'}) {
    final List<int> dias = fechas ?? <int>[-75, -60, -45, -30, -15, 15, 30, 45];
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
      id: 's-1',
      nombre: 'San de la libreta',
      modalidad: 'igual',
      cupo: dias.length,
      numerosPorFecha: 1,
      tope: null,
      medios: false,
      estado: estado,
      orden: 'a_mano',
      organizadoraId: 'p-1',
      primerPago: iso(dia(dias.first)),
      migracion: migracion,
    ));
    const List<String> nombres = <String>[
      'Ana Pérez', 'Berta Luna', 'Carlos Ruiz', 'Dora Sosa', 'Elsa Mora', 'Gil Soto', 'Hugo Tapia', 'Inés Peña',
    ];
    f.tablas['miembros'] = <Map<String, Object?>>[
      for (int i = 0; i < dias.length; i++)
        filaMiembro('m-${i + 1}', 's-1', 'p-${i + 1}', nombres[i], 1, rol: i == 0 ? 'organizadora' : 'miembro'),
    ];
    f.tablas['fechas'] = <Map<String, Object?>>[
      for (int i = 0; i < dias.length; i++) filaFecha('f-${i + 1}', 's-1', i + 1, iso(dia(dias[i]))),
    ];
    // La fecha n la cobra la persona n+1 (m-2 en la primera) y la última la cobra Ana (m-1).
    f.tablas['cobros'] = <Map<String, Object?>>[
      for (int i = 0; i < dias.length; i++)
        filaCobro('c-${i + 1}', 'f-${i + 1}', i == dias.length - 1 ? 'm-1' : 'm-${i + 2}', 1),
    ];
    return f;
  }

  Future<void> abrirSan(WidgetTester tester, [Size tam = const Size(390, 3000)]) async {
    pantallaAlta(tester, tam);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
  }

  Future<void> alPaso1(WidgetTester tester) async {
    await tocarTexto(tester, 'Pasar a MiSan');
    expect(find.text('¿Hasta dónde va tu san?'), findsOneWidget);
  }

  /// «Pasar mi san» y, en la hoja que resume y avisa que no se deshace, «Sí, pasar mi san».
  Future<void> pasarMiSan(WidgetTester tester) async {
    await tocarTexto(tester, 'Pasar mi san');
    await tocarTexto(tester, 'Sí, pasar mi san');
  }

  Future<void> elegir(WidgetTester tester, int n) async {
    await tester.tap(find.byKey(ValueKey<String>('fecha-$n')));
    await tester.pumpAndSettle();
  }

  Finder masDe(String persona) => find.descendant(
      of: find.byKey(ValueKey<String>('debe-$persona')), matching: find.widgetWithIcon(IconButton, Icons.add_rounded));

  group('«Empezar el san» de un san por migrar', () {
    testWidgets('abre «¿Hasta dónde va tu san?» (no el diálogo de siempre) y no llama a activar_san', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await tocarTexto(tester, 'Pasar a MiSan');
      expect(find.text('¿Empezar el san?'), findsNothing);
      expect(find.text('¿Hasta dónde va tu san?'), findsOneWidget);
      expect(find.text('Toca la última entrega que ya se hizo.'), findsOneWidget);
      expect(veces(f, 'activar_san'), 0);
      expect(veces(f, 'migrar_san'), 0);
      await cerrar(tester);
    });

    testWidgets('un san normal sigue con su diálogo y activar_san', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar(migracion: null);
      prepararReal(f);
      await abrirSan(tester);
      await tocarTexto(tester, 'Empezar el san');
      expect(find.text('¿Empezar el san?'), findsOneWidget);
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'activar_san'), 1);
      expect(find.text('¿Hasta dónde va tu san?'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('paso 1: cada fecha con quién cobra; elegir la 5 de 8 marca «Ya cobró» 1–5 y «Le toca · aquí empieza MiSan» la 6',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      for (final String n in <String>['Berta L.', 'Carlos R.', 'Dora S.', 'Elsa M.', 'Gil S.', 'Hugo T.']) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      expect(find.text('y 2 fechas más, hasta el ${corta(dia(45))}'), findsOneWidget);
      // Sin elegir nada, «Seguir» está apagado y no hay pie.
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      expect(find.text('Ya cobró'), findsNothing);
      await elegir(tester, 5);
      expect(find.text('Ya cobró'), findsNWidgets(5));
      expect(find.text('Le toca · aquí empieza MiSan'), findsOneWidget);
      expect(
          textoVisible(tester),
          contains('Van 5 de 8. Lo de antes queda como pagado. Desde el ${corta(dia(15))}, '
              'MiSan lleva las cuentas y avisa.'));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
      // Cambiar la elección cambia las marcas.
      await elegir(tester, 3);
      expect(find.text('Ya cobró'), findsNWidgets(3));
      expect(textoVisible(tester), contains('Van 3 de 8.'));
      await cerrar(tester);
    });

    testWidgets('una fecha futura no se puede elegir', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 6);
      expect(find.text('Ya cobró'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      await cerrar(tester);
    });

    testWidgets('la última fecha no se puede elegir aunque ya haya pasado (tiene que quedar una sin entregar)',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar(fechas: <int>[-45, -30, -15]);
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 3);
      expect(find.text('Ya cobró'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      await elegir(tester, 2);
      expect(find.text('Ya cobró'), findsNWidgets(2));
      expect(find.text('Le toca · aquí empieza MiSan'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con dos personas en una fecha salen las dos', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      f.tablas['cobros']!.add(filaCobro('c-99', 'f-2', 'm-8', 1));
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      expect(find.text('Carlos R. y Inés P.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('paso 2: «No, todos están al día» viene marcado; «Sí, hay quien debe» abre la lista con − n + y su tope',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      expect(find.text('¿Alguien quedó debiendo?'), findsOneWidget);
      expect(find.text('Marca quién debe cuotas de antes. Los demás quedan al día.'), findsOneWidget);
      expect(find.text('No, todos están al día'), findsOneWidget);
      expect(find.text('Sí, hay quien debe'), findsOneWidget);
      // Con «No», no hay lista ni nota.
      expect(find.text('Al día'), findsNothing);
      expect(find.text('Esas cuotas quedan como atrasadas en la app.'), findsNothing);
      expect(find.text('Pasar mi san'), findsOneWidget);
      await tocarTexto(tester, 'Sí, hay quien debe');
      expect(find.text('Al día'), findsNWidgets(8));
      expect(find.text('Esas cuotas quedan como atrasadas en la app.'), findsOneWidget);
      // Berta cobró la fecha 1: de las 5 de antes solo pagó 4. «−» está apagado en 0.
      final Finder menosBerta = find.descendant(
          of: find.byKey(const ValueKey<String>('debe-p-2')),
          matching: find.widgetWithIcon(IconButton, Icons.remove_rounded));
      expect(tester.widget<IconButton>(menosBerta).onPressed, isNull);
      for (int i = 0; i < 4; i++) {
        await tester.tap(masDe('p-2'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Debe 4 cuotas'), findsOneWidget);
      expect(tester.widget<IconButton>(masDe('p-2')).onPressed, isNull);
      await tester.tap(menosBerta);
      await tester.pumpAndSettle();
      expect(find.text('Debe 3 cuotas'), findsOneWidget);
      // Hugo cobra la fecha 6 (todavía no empezó la cuenta): de las 5 de antes pagó las 5.
      for (int i = 0; i < 5; i++) {
        await tester.tap(masDe('p-7'));
        await tester.pumpAndSettle();
      }
      expect(tester.widget<IconButton>(masDe('p-7')).onPressed, isNull);
      await cerrar(tester);
    });

    testWidgets('«Pasar mi san» llama UNA vez a migrar_san con hasta y quién debe cuántas; antes de eso no se guarda nada',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      await tester.tap(masDe('p-2'));
      await tester.pumpAndSettle();
      await tester.tap(masDe('p-3'));
      await tester.pumpAndSettle();
      await tester.tap(masDe('p-3'));
      await tester.pumpAndSettle();
      expect(find.text('Debe 1 cuota'), findsOneWidget);
      expect(find.text('Debe 2 cuotas'), findsOneWidget);
      // Nada se guardó hasta aquí.
      expect(veces(f, 'migrar_san'), 0);
      expect(veces(f, 'activar_san'), 0);
      await pasarMiSan(tester);
      expect(veces(f, 'migrar_san'), 1);
      expect(datosDe(f, 'migrar_san'), <String, Object?>{
        'p_san': 's-1',
        'p_hasta': 5,
        'p_deben': <Map<String, Object?>>[
          <String, Object?>{'miembro_id': 'm-2', 'cuotas': 1},
          <String, Object?>{'miembro_id': 'm-3', 'cuotas': 2},
        ],
      });
      expect(veces(f, 'activar_san'), 0);
      // F12: sale «Listo», no un aviso de 4 segundos; «Ver el san» vuelve al san.
      expect(find.text('Listo: tu san ya está en MiSan'), findsOneWidget);
      expect(find.text('¿Alguien quedó debiendo?'), findsNothing);
      await tocarTexto(tester, 'Ver el san');
      expect(find.text('Listo: tu san ya está en MiSan'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('toda persona con contador > 0 va en «deben» con su id y su número', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      for (final String p in <String>['p-2', 'p-3', 'p-3']) {
        await tester.tap(masDe(p));
        await tester.pumpAndSettle();
      }
      await pasarMiSan(tester);
      final List<Object?> deben = datosDe(f, 'migrar_san')['p_deben']! as List<Object?>;
      expect(deben, <Object?>[
        <String, Object?>{'miembro_id': 'm-2', 'cuotas': 1},
        <String, Object?>{'miembro_id': 'm-3', 'cuotas': 2},
      ]);
      await cerrar(tester);
    });

    testWidgets('si falta el id de quien debe, NO llama a migrar_san y avisa con claridad', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      await tester.tap(masDe('p-3'));
      await tester.pumpAndSettle();
      sanesReales.filaDe['s-1']?.remove('p-3');
      await tocarTexto(tester, 'Pasar mi san');
      expect(veces(f, 'migrar_san'), 0);
      expect(find.textContaining('No pude identificar a'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con «No, todos están al día» manda una lista vacía; y si se cambia a «No», se olvida lo marcado',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 2);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      await tester.tap(masDe('p-3'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'No, todos están al día');
      await pasarMiSan(tester);
      expect(datosDe(f, 'migrar_san'), <String, Object?>{'p_san': 's-1', 'p_hasta': 2, 'p_deben': <Object?>[]});
      await cerrar(tester);
    });

    testWidgets('salir a mitad de los pasos no guarda nada', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 4);
      await tocarTexto(tester, 'Seguir');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('¿Hasta dónde va tu san?'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('¿Hasta dónde va tu san?'), findsNothing);
      expect(find.text('Pasar a MiSan'), findsOneWidget);
      expect(veces(f, 'migrar_san'), 0);
      expect(veces(f, 'activar_san'), 0);
      await cerrar(tester);
    });

    testWidgets('si el servidor se niega (por ejemplo una segunda llamada) se ve su texto y la pantalla sigue viva',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      await abrirSan(tester);
      await alPaso1(tester);
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      f.fallarCon(ErrorDeServidor('Este san ya se migró.'));
      await pasarMiSan(tester);
      expect(find.text('Este san ya se migró.'), findsOneWidget);
      expect(find.text('¿Alguien quedó debiendo?'), findsOneWidget);
      // El botón vuelve a servir.
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Pasar mi san')).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('sin desbordes a 360 de ancho con letra 1.3 en los dos pasos', (WidgetTester tester) async {
      final ServidorFalso f = sanPorMigrar();
      prepararReal(f);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await abrirSan(tester, const Size(360, 3000));
      await alPaso1(tester);
      await elegir(tester, 5);
      expect(tester.takeException(), isNull);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      await tester.tap(masDe('p-2'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });

  group('«Pagado antes de MiSan»', () {
    Map<String, Object?> pagoDeAntes({String id = 'g-1', bool antes = true}) => <String, Object?>{
          'id': id,
          'fecha_id': 'f-1',
          'de_miembro_id': 'm-1',
          'para_miembro_id': 'm-2',
          'tipo': 'cuota',
          'monto': 1000,
          'estado': 'confirmado',
          'captura_path': null,
          'enviado': null,
          'cubierta_id': null,
          'salida_id': null,
          'division_id': null,
          'anotado_por': 'm-1',
          'revisado': null,
          'antes_de_misan': antes,
        };

    Map<String, Object?> cuotaDeAna() => <String, Object?>{
          'san_id': 's-1',
          'fecha_id': 'f-1',
          'n': 1,
          'fecha': iso(dia(-75)),
          'miembro_id': 'm-1',
          'nombre': 'Ana Pérez',
          'debe': 1000,
          'enviado': 0,
          'confirmado': 1000,
          'al_dia': true,
        };

    ServidorFalso conPagoDeAntes({bool antes = true}) {
      final ServidorFalso f = sanPorMigrar(estado: 'activo', migracion: 'hecha');
      for (int i = 0; i < 5; i++) {
        f.tablas['fechas']![i]['entregada'] = true;
      }
      f.tablas['pagos'] = <Map<String, Object?>>[pagoDeAntes(antes: antes)];
      f.tablas['estado_cuotas'] = <Map<String, Object?>>[cuotaDeAna()];
      return f;
    }

    test('PagoReal lee la marca, el libro la reconoce y no hay recibo ni nada por confirmar', () async {
      final ServidorFalso f = conPagoDeAntes();
      prepararReal(f);
      await sanesReales.cargar();
      final LibroReal l = sanesReales.libro;
      expect(l.pagos.single.antesDeMisan, isTrue);
      expect(l.pagadoAntesDeMisan('f-1', 'm-1'), isTrue);
      expect(l.pagadoAntesDeMisan('f-2', 'm-1'), isFalse);
      expect(l.esAntesDeMisan('g-1'), isTrue);
      expect(l.porConfirmar(), isEmpty);
      expect(reciboDe('g-1'), isNull);
      expect(textoPagadoAntes, 'Pagado antes de MiSan');
    });

    test('el cuadre y el Excel del cuadre dicen «Pagado antes de MiSan»; un pago normal sigue diciendo «Pagó»/«Confirmado»',
        () async {
      final ServidorFalso f = conPagoDeAntes();
      prepararReal(f);
      await sanesReales.cargar();
      final CuotaReal c = sanesReales.libro.cuotas.single;
      expect(celdaDeCuadre(c), 'Pagado antes de MiSan');
      expect(estadoDeCuotaTexto(c), 'Pagado antes de MiSan');
      final ServidorFalso g = conPagoDeAntes(antes: false);
      prepararReal(g);
      await sanesReales.cargar();
      final CuotaReal d = sanesReales.libro.cuotas.single;
      expect(celdaDeCuadre(d), 'Pagó');
      expect(estadoDeCuotaTexto(d), 'Confirmado');
    });

    testWidgets('en «Pagos» el pago de antes se lee «Pagado antes de MiSan», no «Confirmado el…»', (WidgetTester tester) async {
      final ServidorFalso f = conPagoDeAntes();
      prepararReal(f);
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/pagos'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Ya pagados'), findsOneWidget);
      // 0.41.0 (F23): la fila de siempre: la fecha de título y debajo el san con «Pagado antes de MiSan».
      expect(find.text(fechaDePago(dia(-75))), findsOneWidget);
      expect(find.text('San de la libreta · Pagado antes de MiSan'), findsOneWidget);
      expect(find.textContaining('Confirmado el'), findsNothing);
      expect(find.text('Ver recibo'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('un pago normal sigue diciendo «Confirmado el…» y tiene recibo', (WidgetTester tester) async {
      final ServidorFalso f = conPagoDeAntes(antes: false);
      f.tablas['pagos']!.first['revisado'] = DateTime(2030, 1, 10, 15, 5).toUtc().toIso8601String();
      prepararReal(f);
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/pagos'));
      await tester.pumpAndSettle();
      expect(find.text('San de la libreta · Confirmado el ${fechaSinDia(DateTime(2030, 1, 10))}'), findsOneWidget);
      expect(find.textContaining('Pagado antes de MiSan'), findsNothing);
      expect(find.text('Ver recibo'), findsOneWidget);
      await cerrar(tester);
    });

    test('en un san migrado hasta la 5, el «próximo» coincide con la regla por fecha (la 6 es la siguiente)', () async {
      final ServidorFalso f = conPagoDeAntes();
      prepararReal(f);
      await sanesReales.cargar();
      final San san = sanPorId('s-1')!;
      expect(san.migracion, 'hecha');
      expect(san.porMigrar, isFalse);
      expect(san.proximo, 5);
      expect(san.proximaFecha, 5);
      expect(san.proximaFecha, san.entregadas!.where((bool e) => e).length);
      expect(san.fechaCuota, corta(dia(15)));
    });
  });
}
