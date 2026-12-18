import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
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
    testWidgets('en «¿Qué quieres hacer?» la segunda opción es «Migrar un san» con «NUEVO» y su línea',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(find.text('Migrar un san'), findsOneWidget);
      expect(find.text('NUEVO'), findsOneWidget);
      expect(find.text('Uno que ya empezó en libreta, Excel o WhatsApp'), findsOneWidget);
      final double crear = tester.getTopLeft(find.text('Crear un san')).dy;
      final double migrar = tester.getTopLeft(find.text('Migrar un san')).dy;
      final double calcular = tester.getTopLeft(find.text('Calcular un san primero')).dy;
      expect(crear < migrar && migrar < calcular, isTrue, reason: 'Migrar un san va segunda');
      await cerrar(tester);
    });

    testWidgets('sin conexión al servidor (maqueta) no se ofrece «Migrar un san»', (WidgetTester tester) async {
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(find.text('Migrar un san'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('al tocarla sale «¿Dónde lo llevas hoy?» con sus dos caminos; atrás vuelve a «¿Qué quieres hacer?»',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Migrar un san');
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
      await tocarTexto(tester, 'Migrar un san');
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
      expect(find.text('Migrar un san'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tocarTexto(tester, 'Migrar un san');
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
      await tocarTexto(tester, 'Migrar un san');
      await tocarTexto(tester, 'En libreta o WhatsApp');
      await escribirCampo(tester, 'Nombre del san', 'San de la libreta');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      await escribirCampo(tester, 'Cuota en RD\$', '1000');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Quincenal');
      await seguirPregunta(tester);
      expect(find.text('¿Cuándo es el primer pago?'), findsOneWidget);
      await seguirPregunta(tester); // primer pago: la fecha de antes más cercana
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
}
