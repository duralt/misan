import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show textoExcelVarios;
import 'package:misan/pantallas/importar.dart' show textoFilaRevision;
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;
import 'package:misan/xlsx/leer_xlsx.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.32.7: el archivo de la estructura real (Excel de escritorio, hoja «San», 5 personas, 7 números, teléfonos
/// numéricos y fechas escritas a mano) recorre todo el camino. Lo que mide cada prueba queda escrito en `MEDIDA`.
void main() {
  Uint8List bytes() => File('test/lista_estructura_real.xlsx').readAsBytesSync();

  List<FilaImportada> leer() => leerTabla(tablaDeXlsx(bytes())).filas;

  test('lee 5 personas y 7 números; los teléfonos numéricos salen enteros y pasan la validación', () {
    final List<List<String>> crudo = leerXlsx(bytes());
    // ignore: avoid_print
    print('MEDIDA telefonos crudos: ${crudo.skip(1).map((List<String> f) => f.length > 2 ? f[2] : '?').toList()}');
    final List<FilaImportada> f = leer();
    expect(f.length, 5);
    expect(f.fold<int>(0, (int a, FilaImportada x) => a + (x.numeros ?? 0)), 7);
    for (final FilaImportada x in f) {
      // ignore: avoid_print
      print('MEDIDA ${x.nombre} | tel="${x.telefono}" ok=${x.telefonoOk} | fecha="${x.fechaTexto}" -> ${x.fecha} | problema=${problemaDeFila(x, 1000, hayFechas: true)}');
      expect(x.telefono.contains('E') || x.telefono.contains('.'), isFalse, reason: x.telefono);
      expect(x.telefonoOk, isNotNull, reason: '${x.nombre}: ${x.telefono}');
    }
  });

  test('las fechas: «17 dic 2026» y «17ene2027» (pegada) se entienden; las tres filas sin fecha quedan sin fecha', () {
    final List<FilaImportada> f = leer();
    expect(f[0].fecha, DateTime(2026, 12, 17));
    expect(f[3].fecha, DateTime(2027, 1, 17));
    expect(f.where((FilaImportada x) => x.fechaTexto.isEmpty).length, 3);
    for (int i = 0; i < f.length; i++) {
      expect(problemaDeFila(f[i], 1000, hayFechas: true), isNull, reason: 'Fila ${i + 1}');
    }
    for (final String t in <String>['17ene2027', '17 ene 2027', '17-ene-2027', '17 ene. 2027', '17ene.2027', '17 Ene 27']) {
      expect(leerFecha(t), DateTime(2027, 1, 17), reason: t);
    }
    expect(leerFecha('pronto'), isNull);
  });

  test('un texto que no es fecha se dice antes de crear, en su fila', () {
    const FilaImportada f = FilaImportada(nombre: 'Pedro Rosario', numeros: 2, fechaTexto: 'cuando pueda');
    expect(problemaDeFila(f, 1000, hayFechas: true), 'No entendimos la fecha “cuando pueda”. Corrígela o déjala vacía.');
    expect(problemaDeFila(f.copiar(fechaTexto: 'último'), 1000, hayFechas: true), isNull);
    expect(problemaDeFila(f.copiar(fechaTexto: ''), 1000, hayFechas: true), isNull);
  });

  test('el san que sale: 7 números con quien organiza en la lista; 2 fechas de 2', () {
    final f = leer();
    final san = sanDeImportacion(f, 1000);
    // ignore: avoid_print
    print('MEDIDA san: numeros=${san.numeros} porFecha=${san.numerosPorFecha} fechas=${san.fechasFijas} calendario=${san.calendario?.dias}');
    expect(san.numeros, 7);
    expect(san.fechasFijas, <DateTime>[DateTime(2026, 12, 17), DateTime(2027, 1, 17)]);
  });

  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
  }

  testWidgets('«Revisa lo que leímos»: si tu cuenta no se llama como la fila 1, pregunta (no adivina) y sigue con el 7',
      (WidgetTester tester) async {
    final ServidorFalso s = servidorConSesion();
    prepararReal(s);
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/importar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pegar desde Excel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, tablaDeXlsx(bytes()));
    await tester.pumpAndSettle();
    expect(find.text('Revisa lo que leímos'), findsOneWidget);
    expect(find.textContaining('5 personas · 7 números'), findsOneWidget);
    expect(find.textContaining('No entendimos la fecha'), findsNothing);
    // La cuenta es «Ana Pérez»; la fila 1, «Ana Perez Rosario»: no coinciden, se pregunta.
    expect(find.text('Dinos si estás en la lista para seguir.'), findsOneWidget);
    final Finder seguir = find.widgetWithText(FilledButton, 'Seguir');
    expect(tester.widget<FilledButton>(seguir).onPressed, isNull);
    await tocarTexto(tester, 'Sí, soy esta fila');
    expect(tester.widget<FilledButton>(seguir).onPressed, isNotNull);
    expect(find.textContaining('El san queda con'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  /// Un servidor que rechaza lo mismo que el real y crea el san con lo que le mandó `crear_san`.
  ServidorFalso servidorEstricto() {
    final ServidorFalso f = servidorConSesion();
    f.estricto = true;
    f.respuestasRpc['crear_san'] = 's-9';
    int k = 10;
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion == 'crear_san') {
        final Map<String, Object?> p = d['p']! as Map<String, Object?>;
        // ignore: avoid_print
        print('MEDIDA crear_san: $p');
        f.tablas['sanes']!.add(filaSan(
            id: 's-9', nombre: 'San de Excel', modalidad: 'por_numeros', cupo: p['cupo']! as int,
            numerosPorFecha: p['numeros_por_fecha']! as int, tope: p['tope_por_persona'] as int?,
            medios: false, estado: 'formando', organizadoraId: 'p-1', primerPago: '${p['primer_pago']}'));
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', (p['mis_numeros']! as num).toDouble(), rol: 'organizadora'),
        ];
      } else if (funcion == 'armar_san') {
        // ignore: avoid_print
        print('MEDIDA armar_san: $d');
        final List<Map<String, Object?>> nuevos = <Map<String, Object?>>[];
        for (final Object? x in d['p_gente']! as List<Object?>) {
          final Map<Object?, Object?> g = x! as Map<Object?, Object?>;
          if (g['yo'] == true) continue;
          nuevos.add(filaMiembro('m-${k++}', 's-9', null, '${g['nombre']}', 1, estado: 'invitado'));
        }
        f.tablas['miembros'] = <Map<String, Object?>>[f.tablas['miembros']!.first, ...nuevos];
        f.respuestasRpc['invitaciones_del_san'] = <Object?>[
          for (final Map<String, Object?> m in nuevos)
            <String, Object?>{'miembro_id': m['id'], 'nombre': m['nombre'], 'numeros': 1, 'codigo': 'cod-${m['id']}-aB3dE5gH7jK'},
        ];
      }
    };
    return f;
  }

  Future<void> alResumen(WidgetTester tester, DatosExcel datos) async {
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: datos);
    await tester.pumpAndSettle();
    await escribirCampo(tester, 'Nombre del san', 'San de Excel');
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Mensual');
    await seguirPregunta(tester);
    await seguirPregunta(tester);
    await tocarTexto(tester, 'Uno solo');
    await tocarTexto(tester, 'Directo a quien cobra');
    await tocarTexto(tester, 'No');
    expect(find.text('Así queda tu san'), findsOneWidget);
  }

  // 0.33.0: cambia la regla (decisión de Alexis): ya no se bloquea; el san va con fechas a mano y se dice antes de crear.
  testWidgets('quien organiza está en la lista y lleva más números de los que caben por fecha: se dice ANTES de crear que va a mano',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorEstricto();
    prepararReal(f);
    await abrir(tester);
    await alResumen(tester, DatosExcel(
      filas: <FilaImportada>[for (final FilaImportada x in leer()) x.copiar(fechaTexto: '')],
      valor: 1000, conEnlace: true, yoFila: 0));
    expect(find.textContaining('Fila 1 · Ana Perez Rosario: lleva 2 números'), findsNothing);
    expect(find.textContaining('Respetamos la fecha del Excel y MiSan pone la otra; puedes moverla en Armar.'), findsOneWidget);
    expect(f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'crear_san'), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('de punta a punta con quien organiza en la lista («Sí, soy esta fila»): crea, arma y cae en «Invitaciones»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorEstricto();
    prepararReal(f);
    await abrir(tester);
    await alResumen(tester, DatosExcel(
      filas: <FilaImportada>[for (final FilaImportada x in leer()) x.copiar(fechaTexto: '', numeros: 1)],
      valor: 1000, conEnlace: true, yoFila: 0));
    await tocarTexto(tester, 'Crear san');
    await tester.pumpAndSettle();
    final Map<String, Object?> armar =
        f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'armar_san').$2;
    final List<Object?> gente = armar['p_gente']! as List<Object?>;
    expect(gente.length, 5);
    expect(gente.where((Object? g) => (g! as Map<Object?, Object?>)['yo'] == true).length, 1);
    expect(find.widgetWithText(AppBar, 'Invitaciones'), findsOneWidget);
    for (final String n in <String>['Luis Gomez', 'Marta Diaz', 'Pedro Rosario', 'Carla Nunez']) {
      expect(find.text(n), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('una fecha que no se entiende bloquea «Seguir» y dice la fila; «Corregir» la deja vacía', (WidgetTester tester) async {
    final ServidorFalso s = servidorConSesion();
    prepararReal(s);
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/importar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pegar desde Excel'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first,
        'Nombre\tNúmeros\tTeléfono\tFecha de cobro\n'
        'Ana Pérez\t1\t809-555-0101\t17 dic 2026\n'
        'Pedro Rosario\t1\t809-555-0104\tcuando pueda\n');
    await tester.pumpAndSettle();
    expect(find.text('No entendimos la fecha “cuando pueda”. Corrígela o déjala vacía.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
    await tester.tap(find.text('Pedro Rosario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Fecha de cobro (opcional)'), '');
    await tester.pump();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No entendimos la fecha'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  test('H7: el aviso de Excel nombra a quienes llevan varios números', () {
    const String cola = 'Respetamos la fecha del Excel y MiSan pone la otra; puedes moverla en Armar.';
    expect(textoExcelVarios(<String>['Ana Pérez', 'Pedro Rosario'], <int>[2, 2], <int>[2, 2]),
        'Ana Pérez y Pedro Rosario llevan 2 números: cada uno cobra en 2 fechas. $cola');
    expect(textoExcelVarios(<String>['Ana Pérez'], <int>[2], <int>[2]),
        'Ana Pérez lleva 2 números: cobra en 2 fechas. $cola');
    expect(textoExcelVarios(<String>['A A', 'B B', 'C C', 'D D'], <int>[2, 2, 2, 2], <int>[2, 2, 2, 2]),
        'A A, B B y 2 más llevan 2 números: cada uno cobra en 2 fechas. $cola');
  });

  test('H6: la fila de «Revisa lo que leímos» dice cuánto paga cada fecha y que MiSan pone la otra', () {
    expect(textoFilaRevision(unidades: 4, paga: 2000, fecha: '17 ene 2027', telefono: '+1 (849) 555-0104'),
        '2 números · paga RD\$2,000 cada fecha · cobra el 17 ene 2027 y otra fecha que pone MiSan\n+1 (849) 555-0104');
    expect(textoFilaRevision(unidades: 2, paga: 1000, fecha: null), '1 número · paga RD\$1,000 cada fecha · Se asigna sola');
  });
}
