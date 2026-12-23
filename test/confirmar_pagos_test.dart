import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/validar.dart';
import 'package:misan/tema.dart';

/// 0.15.0: «Confirmar pagos» en una sola pantalla para los tres tipos de san.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Future<void> cargar(String familia, List<String> archivos) async {
      final FontLoader l = FontLoader(familia);
      for (final String a in archivos) {
        l.addFont(Future<ByteData>.value(
            ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
      }
      await l.load();
    }

    await cargar('IBMPlexSans', <String>[
      'IBMPlexSans-Regular.ttf',
      'IBMPlexSans-Medium.ttf',
      'IBMPlexSans-SemiBold.ttf',
      'IBMPlexSans-Bold.ttf',
    ]);
    await cargar('Fraunces', <String>['Fraunces-Medium.ttf', 'Fraunces-SemiBold.ttf']);
  });

  tearDown(estado.limpiarRevisiones);

  void pantalla(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrirApp(WidgetTester tester) async {
    pantalla(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/validar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> abrirSan(WidgetTester tester, San san) async {
    pantalla(tester);
    await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light), home: PantallaValidar(san: san)));
    await tester.pump();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
  }

  group('las cuentas', () {
    PagoRevisable pago(String n, int monto, EstadoRevision e) =>
        PagoRevisable(de: miembroImportado(n, '809-555-0100'), monto: monto, estado: e);

    test('el resumen cuenta cada grupo sin la propia cuota', () {
      final List<PagoRevisable> pagos = <PagoRevisable>[
        pago('Ana', 5000, EstadoRevision.propia),
        pago('Beto', 5000, EstadoRevision.confirmado),
        pago('Carla', 5000, EstadoRevision.porRevisar),
        pago('Dario', 5000, EstadoRevision.porRevisar),
        pago('Elena', 5000, EstadoRevision.porRevisar),
        pago('Fabio', 5000, EstadoRevision.noLlego),
      ];
      // 0.16.4: las marcas van por identificador de persona, no por nombre.
      final ResumenRevision r = resumenDeRevision(pagos, <String, MarcaPago>{
        pagos[2].de.clave: MarcaPago.llego,
        pagos[3].de.clave: MarcaPago.noLlego,
      });
      expect(r.pagos, 5);
      expect(r.monto, 25000);
      expect(r.confirmados, 1);
      expect(r.llegaron, 1);
      expect(r.llegaronMonto, 5000);
      expect(r.noLlegaron, 1);
      expect(r.nombresNoLlegaron, <String>['Dario']);
      expect(r.sinRevisar, 1, reason: 'Fabio ya estaba marcado como no llegado');
      expect(r.marcados, 2);
    });

    test('con medio número los montos salen exactos', () {
      final List<PagoRevisable> pagos = <PagoRevisable>[
        pago('Ana', 500, EstadoRevision.porRevisar),
        pago('Beto', 1500, EstadoRevision.porRevisar),
      ];
      final ResumenRevision r =
          resumenDeRevision(pagos, <String, MarcaPago>{pagos[0].de.clave: MarcaPago.llego});
      expect(r.monto, 2000);
      expect(r.llegaronMonto, 500);
    });

    test('los tres tipos de san traen al menos un pago sin comprobante', () {
      estado.rifarAhora(barrio, sufijo: 'Q7KM');
      for (final San san in <San>[oficina, barrio, contabilidad]) {
        final List<PagoRevisable> pagos = estado.pagosParaRevisar(san);
        expect(pagos.where((PagoRevisable p) => !p.propia && !p.tieneComprobante), isNotEmpty,
            reason: san.id);
        expect(pagos.every((PagoRevisable p) => p.propia || p.referencia.startsWith('Ref. ')),
            isTrue);
      }
      expect(estado.pagosParaRevisar(oficina).where((PagoRevisable p) => p.repetido), hasLength(1));
    });

    test('confirmar guarda en el estado y se puede repetir sin perderse', () {
      final List<PagoRevisable> antes = estado.pagosParaRevisar(contabilidad);
      expect(antes, isNotEmpty);
      estado.confirmarRevision(contabilidad,
          llegaron: <Miembro>[antes.first.de], noLlegaron: <Miembro>[]);
      final List<PagoRevisable> despues = estado.pagosParaRevisar(contabilidad);
      expect(despues.first.estado, EstadoRevision.confirmado);
      expect(despues.skip(1).every((PagoRevisable p) => p.estado == EstadoRevision.porRevisar), isTrue);
    });
  });

  testWidgets('el resumen de arriba, en el san igual, por números y que se rifa',
      (WidgetTester tester) async {
    await abrirSan(tester, oficina);
    expect(find.text('Te deben llegar RD\$18,000 en 9 pagos.'), findsOneWidget);
    await cerrar(tester);

    estado.rifarAhora(barrio, sufijo: 'Q7KM');
    await abrirSan(tester, barrio);
    final int n = estado.pagosParaRevisar(barrio).where((PagoRevisable p) => !p.propia).length;
    final int suma = estado
        .pagosParaRevisar(barrio)
        .where((PagoRevisable p) => !p.propia)
        .fold(0, (int a, PagoRevisable p) => a + p.monto);
    expect(find.text('Te deben llegar ${pesos(suma)} en $n pagos.'), findsOneWidget);
    expect(find.text('${pesos(barrio.cuotaDe(barrio.organizadora))} · tu propia cuota'), findsOneWidget);
    await cerrar(tester);

    await abrirSan(tester, contabilidad);
    final List<PagoRevisable> nums =
        estado.pagosParaRevisar(contabilidad).where((PagoRevisable p) => !p.propia).toList();
    final int total = nums.fold(0, (int a, PagoRevisable p) => a + p.monto);
    expect(find.text('Te deben llegar ${pesos(total)} en ${nums.length == 1 ? '1 pago' : '${nums.length} pagos'}.'),
        findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el visor avanza al siguiente por revisar, muestra sin comprobante y repetido, y «Saltar»',
      (WidgetTester tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Revisar uno por uno'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 2'), findsOneWidget);
    expect(
        find.text(
            '${Gente.wanda.nombre} no subió comprobante. Busca en tu banco una transferencia de ${pesos(oficina.cuota)}.'),
        findsOneWidget);
    expect(find.textContaining('ya se usó en otro pago'), findsNothing);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text('2 de 2'), findsOneWidget);
    expect(find.textContaining('Este comprobante ya se usó en otro pago'), findsOneWidget);
    expect(find.text('Transferencia realizada'), findsOneWidget);
    // «Saltar» sin nadie más por revisar vuelve a la lista con la marca de Wanda.
    await tester.tap(find.text('Saltar'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar pagos'), findsOneWidget);
    expect(find.text('Llegó'), findsOneWidget);
    expect(find.text('Por revisar'), findsOneWidget);
    expect(find.text('Ya confirmaste 0 · marcaste 1 · faltan 1 por revisar'), findsOneWidget);
    expect(find.text('Falta 1 por revisar.'), findsOneWidget);
    expect(find.text('Confirmar (1)'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('una marca se puede cambiar desde la lista', (WidgetTester tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Marcar todos como llegados'));
    await tester.pump();
    expect(find.text('Llegó'), findsNWidgets(2));
    expect(find.text('Confirmar (2)'), findsOneWidget);
    await tester.tap(find.text(Gente.wanda.nombre));
    await tester.pumpAndSettle();
    expect(find.text('Marcado: llegó'), findsOneWidget);
    await tester.tap(find.text('No me llegó'));
    await tester.pumpAndSettle();
    // No queda nada sin marcar: vuelve a la lista y abre la hoja.
    expect(find.text('¿Confirmar estos pagos?'), findsOneWidget);
    await tester.tap(find.text('Seguir revisando'));
    await tester.pumpAndSettle();
    expect(find.text('No llegó'), findsOneWidget);
    expect(find.text('Llegó'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Pedir otro comprobante» deja el pago por revisar', (WidgetTester tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Marcar todos como llegados'));
    await tester.pump();
    await tester.tap(find.text(Gente.wanda.nombre));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir otro comprobante'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Volver a la lista'));
    await tester.pumpAndSettle();
    expect(find.text('Por revisar'), findsOneWidget);
    expect(find.textContaining('pediste otro comprobante'), findsOneWidget);
    expect(find.text('Confirmar (1)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await cerrar(tester);
  });

  testWidgets('la hoja: sus líneas exactas; «Seguir revisando» no guarda y «Sí, confirmar» sí',
      (WidgetTester tester) async {
    estado.rifarAhora(barrio, sufijo: 'Q7KM');
    await abrirSan(tester, barrio);
    final List<PagoRevisable> pagos =
        estado.pagosParaRevisar(barrio).where((PagoRevisable p) => !p.propia).toList();
    await tester.tap(find.text('Revisar uno por uno'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No me llegó'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Volver a la lista'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar (2)'));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar estos pagos?'), findsOneWidget);
    expect(find.text('1 pago que te llegó · ${pesos(pagos[0].monto)}'), findsOneWidget);
    expect(find.text('1 que no te llegó: ${pagos[1].de.corto}'), findsOneWidget);
    expect(find.text('${pagos.length - 2} sin revisar: se quedan pendientes.'), findsOneWidget);
    expect(find.text('Le avisamos a cada persona. Después no se puede cambiar.'), findsOneWidget);
    await tester.tap(find.text('Seguir revisando'));
    await tester.pumpAndSettle();
    expect(estado.pagosParaRevisar(barrio).where((PagoRevisable p) => p.estado == EstadoRevision.confirmado),
        isEmpty);
    expect(find.text('Confirmar (2)'), findsOneWidget);
    await tester.tap(find.text('Confirmar (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmaste 1 pago.'), findsOneWidget);
    final List<PagoRevisable> despues =
        estado.pagosParaRevisar(barrio).where((PagoRevisable p) => !p.propia).toList();
    expect(despues[0].estado, EstadoRevision.confirmado);
    expect(despues[1].estado, EstadoRevision.noLlego);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
  });

  testWidgets('lo confirmado sigue ahí al volver a entrar', (WidgetTester tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Marcar todos como llegados'));
    await tester.pump();
    await tester.tap(find.text('Confirmar (2)'));
    await tester.pumpAndSettle();
    expect(find.text('2 pagos que te llegaron · ${pesos(2 * oficina.cuota)}'), findsOneWidget);
    await tester.tap(find.text('Sí, confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmaste 2 pagos.'), findsOneWidget);
    expect(find.text('Confirmado'), findsNWidgets(2));
    expect(find.text('Listo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await cerrar(tester);
    // Se sale y se vuelve a entrar: sigue confirmado.
    await abrirApp(tester);
    expect(find.text('Confirmado'), findsNWidgets(2));
    expect(find.text('Por revisar'), findsNothing);
    expect(estado.porConfirmarOficina, 0);
    await cerrar(tester);
  });

  testWidgets('salir con marcas: «Seguir aquí», «Salir sin confirmar» y «Confirmar ahora»',
      (WidgetTester tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Marcar todos como llegados'));
    await tester.pump();
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Tienes 2 pagos marcados sin confirmar.'), findsOneWidget);
    await tester.tap(find.text('Seguir aquí'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar (2)'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar ahora'));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar estos pagos?'), findsOneWidget);
    await tester.tap(find.text('Seguir revisando'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salir sin confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Revisar uno por uno'), findsNothing);
    expect(estado.porConfirmarOficina, 2, reason: 'las marcas se descartaron');
    await cerrar(tester);
  });

  testWidgets('la lista y el visor pintan cada pago con su monto (san por números)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 8000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaValidar(san: contabilidad)));
    await tester.pump();
    final List<PagoRevisable> pagos =
        estado.pagosParaRevisar(contabilidad).where((PagoRevisable p) => !p.propia).toList();
    expect(pagos, isNotEmpty);
    for (final PagoRevisable p in pagos) {
      expect(find.text(p.de.nombre), findsWidgets, reason: p.de.nombre);
      expect(find.text(pesos(p.monto)), findsWidgets, reason: pesos(p.monto));
    }
    await tester.tap(find.text('Revisar uno por uno'));
    await tester.pumpAndSettle();
    expect(find.text('1 de ${pagos.length}'), findsOneWidget);
    expect(find.text('Me llegó'), findsOneWidget);
    expect(find.text('No me llegó'), findsOneWidget);
    await cerrar(tester);
  });

  test('un pago de RD\$500 (medio número) suma exacto en el resumen', () {
    final PagoRevisable medio = PagoRevisable(
        de: Gente.wanda,
        monto: 500,
        estado: EstadoRevision.porRevisar,
        cuando: '4 dic, 9:41 a. m.',
        referencia: 'Ref. 4417');
    expect(pesos(medio.monto), 'RD\$500');
    expect(resumenDeRevision(<PagoRevisable>[medio], <String, MarcaPago>{}).monto, 500);
  });

  /// Las líneas de [fuente] donde «captura» sale en un texto (comillas simples o dobles), sin
  /// contar nombres de código, archivos ni comentarios.
  List<String> lineasConCaptura(String fuente) {
    final List<String> malos = <String>[];
    for (final String linea in fuente.split('\n')) {
      if (linea.trimLeft().startsWith('//')) continue;
      if (!linea.contains("'") && !linea.contains('"')) continue;
      // Nombres de código: con letras antes o una mayúscula o «_» después, «.captura», ids con guion y archivos.
      final String sinIdent = linea
          .replaceAll(RegExp(r'captura\.dart'), '')
          .replaceAll(RegExp(r'\w+[cC]aptura\w*|[cC]aptura[A-Z_]\w*|[.\-/]captura\b'), '');
      if (sinIdent.contains('aptura')) malos.add(linea);
    }
    return malos;
  }

  test('la búsqueda de «captura» sí ve comillas dobles y simples, y no ve identificadores', () {
    expect(lineasConCaptura("Text('Sube la captura')"), isNotEmpty);
    expect(lineasConCaptura('Text("Sube la captura")'), isNotEmpty);
    expect(lineasConCaptura("  'Tu captura ya llegó'"), isNotEmpty);
    expect(lineasConCaptura("final bool x = capturaRepetida;"), isEmpty);
    expect(lineasConCaptura("import 'captura.dart';"), isEmpty);
    expect(lineasConCaptura("// la captura de pantalla 'x'"), isEmpty);
  });

  test('no queda «captura» en textos visibles', () {
    final List<String> malos = <String>[];
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      for (final String l in lineasConCaptura(f.readAsStringSync())) {
        malos.add('${f.path}: $l');
      }
    }
    expect(malos, isEmpty);
  });
}
