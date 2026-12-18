import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/almacen/almacen_vm.dart';
import 'package:misan/archivos/archivo_elegido.dart';
import 'package:misan/archivos/archivos_vm.dart';
import 'package:misan/archivos/comprobante_vm.dart';
import 'package:misan/archivos/descarga.dart' show tipoXlsx;
import 'package:misan/archivos/hoja_origen_foto.dart';
import 'package:misan/en_el_telefono.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/importar.dart' show ejemploExcel;
import 'package:misan/pantallas/invitacion.dart' show PantallaInvitacion;
import 'package:misan/pantallas/real/arranque_real.dart';
import 'package:misan/pantallas/real/avisos_real.dart' show DestinoDeAviso, destinoDeAviso;
import 'package:misan/pantallas/real/invitacion_real.dart';
import 'package:misan/real/admin_real.dart';
import 'package:misan/real/avisos_reales.dart' show AvisoReal;
import 'package:misan/real/caja_negra.dart' show claveBorradorNuevo;
import 'package:misan/tema.dart' show PreferenciasApariencia;
import 'package:misan/version/abrir_enlace_vm.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;
import 'package:url_launcher/url_launcher.dart' show LaunchMode;

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.39.0: la APK de Android hace lo mismo que la web. Elegir archivos y fotos, guardar descargas, recordar lo
/// guardado, entrar por un enlace https y abrir el panel de administración. Todo con piezas falsas: ninguna prueba
/// toca la plataforma.
void main() {
  // Lo que las pruebas cambian, para dejarlo como estaba.
  final bool Function() telefonoOriginal = enElTelefono;
  final Future<bool> Function(String, Uint8List, String) guardadorOriginal = guardadorDeArchivos;
  final Future<ArchivoElegido?> Function(List<String>) selectorOriginal = selectorDeArchivos;
  final Future<OrigenDeFoto?> Function() preguntaOriginal = preguntarOrigenDeFoto;
  final Future<({String nombre, Uint8List bytes})?> Function(OrigenDeFoto) tomadorOriginal = tomadorDeFotos;
  final Future<Uint8List?> Function(Uint8List) compresorOriginal = compresorDeComprobantes;
  final Future<bool> Function(Uri) paginasOriginal = abridorDePaginas;
  final Future<bool> Function(Uri) enlacesOriginal = abridorDeEnlaces;
  final Future<AlmacenLocal> Function() almacenOriginal = abridorDelAlmacen;
  final String servidorOriginal = servidorDelPanel;

  setUp(() {
    archivosDescargados.clear();
    enlacesAbiertos.clear();
  });

  tearDown(() {
    enElTelefono = telefonoOriginal;
    guardadorDeArchivos = guardadorOriginal;
    selectorDeArchivos = selectorOriginal;
    preguntarOrigenDeFoto = preguntaOriginal;
    tomadorDeFotos = tomadorOriginal;
    compresorDeComprobantes = compresorOriginal;
    abridorDePaginas = paginasOriginal;
    abridorDeEnlaces = enlacesOriginal;
    abridorDelAlmacen = almacenOriginal;
    servidorDelPanel = servidorOriginal;
    olvidarAlmacenDelTelefono();
  });

  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Una foto de mentira: puntos al azar (pesa como una foto de verdad), con su orientación si se da.
  Uint8List foto(int ancho, int alto, {int? orientacion, int calidad = 100}) {
    final img.Image imagen = img.Image(width: ancho, height: alto);
    final math.Random azar = math.Random(7);
    for (int y = 0; y < alto; y++) {
      for (int x = 0; x < ancho; x++) {
        imagen.setPixelRgb(x, y, azar.nextInt(256), azar.nextInt(256), azar.nextInt(256));
      }
    }
    if (orientacion != null) imagen.exif.imageIfd.orientation = orientacion;
    return img.encodeJpg(imagen, quality: calidad);
  }

  /// Si el JPEG trae datos de la foto (el bloque «Exif»).
  bool traeExif(Uint8List b) {
    for (int i = 0; i + 5 < b.length; i++) {
      if (b[i] == 0x45 && b[i + 1] == 0x78 && b[i + 2] == 0x69 && b[i + 3] == 0x66 && b[i + 4] == 0 && b[i + 5] == 0) {
        return true;
      }
    }
    return false;
  }

  // ---------- Descargar: el diálogo «Guardar» del sistema ----------

  group('descargar en el teléfono', () {
    late List<({String nombre, String tipo})> pedidos;

    setUp(() {
      enElTelefono = () => true;
      pedidos = <({String nombre, String tipo})>[];
    });

    Future<void> abrirPlantilla(WidgetTester tester) async {
      prepararReal(servidorConSesion());
      await abrir(tester, '/nuevo');
      await tocarTexto(tester, 'Traerlo de Excel');
    }

    testWidgets('se guardó: el mismo nombre que la web y «Listo» después de guardar', (WidgetTester tester) async {
      guardadorDeArchivos = (String nombre, Uint8List bytes, String tipo) async {
        pedidos.add((nombre: nombre, tipo: tipo));
        return true;
      };
      await abrirPlantilla(tester);
      await tocarTexto(tester, 'Todavía no: descargar la plantilla');
      expect(pedidos, hasLength(1));
      expect(pedidos.single.nombre, 'MiSan - plantilla.xlsx');
      expect(pedidos.single.tipo, tipoXlsx);
      expect(archivosDescargados.single.nombre, 'MiSan - plantilla.xlsx');
      expect(find.text('Listo: guardamos MiSan - plantilla.xlsx en la carpeta que elegiste.'), findsOneWidget);
      expect(find.textContaining('Llénalo con Nombre'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('la persona cerró el diálogo: no se dice nada y no se da por bajada', (WidgetTester tester) async {
      guardadorDeArchivos = (String nombre, Uint8List bytes, String tipo) async {
        pedidos.add((nombre: nombre, tipo: tipo));
        return false;
      };
      await abrirPlantilla(tester);
      await tocarTexto(tester, 'Todavía no: descargar la plantilla');
      expect(pedidos, hasLength(1));
      expect(archivosDescargados, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('Listo:'), findsNothing);
      expect(find.textContaining('Llénalo con Nombre'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('no se pudo guardar: el mismo aviso de fallo que la web', (WidgetTester tester) async {
      guardadorDeArchivos = (String nombre, Uint8List bytes, String tipo) async => throw PlatformException(code: 'x');
      await abrirPlantilla(tester);
      await tocarTexto(tester, 'Todavía no: descargar la plantilla');
      expect(find.text('No se pudo descargar el archivo. Inténtalo de nuevo.'), findsOneWidget);
      expect(find.textContaining('Listo:'), findsNothing);
      expect(find.textContaining('Llénalo con Nombre'), findsNothing);
      await cerrar(tester);
    });

    test('un segundo toque con el diálogo abierto no abre otro', () async {
      final Completer<bool> respuesta = Completer<bool>();
      int veces = 0;
      guardadorDeArchivos = (String nombre, Uint8List bytes, String tipo) {
        veces++;
        return respuesta.future;
      };
      final Future<Descarga> primera = descargarBytes('Cuadre de San de prueba.xlsx', Uint8List(4), tipoXlsx);
      expect(await descargarBytes('Cuadre de San de prueba.xlsx', Uint8List(4), tipoXlsx), Descarga.cancelada);
      respuesta.complete(true);
      expect(await primera, Descarga.guardada);
      expect(veces, 1);
      expect(archivosDescargados.single.nombre, 'Cuadre de San de prueba.xlsx');
    });

    test('un CSV se guarda con su nombre y como texto', () async {
      guardadorDeArchivos = (String nombre, Uint8List bytes, String tipo) async {
        pedidos.add((nombre: nombre, tipo: tipo));
        return true;
      };
      expect(await descargarTexto('lista.csv', 'a,b\n1,2'), Descarga.guardada);
      expect(pedidos.single, (nombre: 'lista.csv', tipo: 'text/csv'));
      expect(utf8.decode(archivosDescargados.single.bytes), 'a,b\n1,2');
    });

    test('en las pruebas de siempre no se abre ningún diálogo', () async {
      enElTelefono = telefonoOriginal;
      guardadorDeArchivos = (String nombre, Uint8List bytes, String tipo) async => fail('no debe abrir el diálogo');
      expect(await descargarBytes('MiSan - plantilla.xlsx', Uint8List(4), tipoXlsx), Descarga.bajada);
      expect(archivosDescargados.single.nombre, 'MiSan - plantilla.xlsx');
    });
  });

  // ---------- Elegir un archivo (Traer desde Excel) ----------

  group('elegir un archivo en el teléfono', () {
    late List<List<String>> pedidas;

    setUp(() {
      enElTelefono = () => true;
      pedidas = <List<String>>[];
    });

    testWidgets('«Elegir mi archivo» pide .xlsx, .xls y .csv (como la web) y lee el elegido', (WidgetTester tester) async {
      selectorDeArchivos = (List<String> extensiones) async {
        pedidas.add(extensiones);
        return ArchivoElegido('lista.csv', Uint8List.fromList(utf8.encode(ejemploExcel)));
      };
      prepararReal(servidorConSesion());
      await abrir(tester, '/importar');
      await tocarTexto(tester, 'Elegir mi archivo');
      expect(pedidas, <List<String>>[<String>['xlsx', 'xls', 'csv']]);
      expect(find.text('lista.csv'), findsOneWidget);
      expect(find.text('Revisa lo que leímos'), findsOneWidget);
      await cerrar(tester);
    });

    test('cancelar o un archivo que no se pudo leer: nulo, como en la web', () async {
      selectorDeArchivos = (List<String> extensiones) async => null;
      expect(await elegirArchivo(), isNull);
      selectorDeArchivos = (List<String> extensiones) async => throw PlatformException(code: 'unknown_path');
      expect(await elegirArchivo(), isNull);
    });

    test('con el selector abierto, otro toque no abre otro', () async {
      final Completer<ArchivoElegido?> respuesta = Completer<ArchivoElegido?>();
      int veces = 0;
      selectorDeArchivos = (List<String> extensiones) {
        veces++;
        return respuesta.future;
      };
      final Future<ArchivoElegido?> primera = elegirArchivo();
      expect(await elegirArchivo(), isNull);
      respuesta.complete(ArchivoElegido('lista.csv', Uint8List.fromList(utf8.encode('Nombre\nElsa Mora'))));
      expect((await primera)!.nombre, 'lista.csv');
      expect(veces, 1);
    });

    test('en las pruebas de siempre no se abre ningún selector', () async {
      enElTelefono = telefonoOriginal;
      selectorDeArchivos = (List<String> extensiones) async => fail('no debe abrir el selector');
      expect(await elegirArchivo(), isNull);
    });
  });

  // ---------- Fotos: «Tomar foto» o «Elegir de la galería» ----------

  group('la hoja de la foto', () {
    testWidgets('ofrece cámara o galería y devuelve lo elegido; cerrarla es nulo', (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(navigatorKey: claveNavegador, home: const Scaffold(body: SizedBox())));
      final Future<OrigenDeFoto?> galeria = preguntarOrigenConHoja();
      await tester.pumpAndSettle();
      expect(find.text('Tomar foto'), findsOneWidget);
      expect(find.text('Elegir de la galería'), findsOneWidget);
      await tester.tap(find.text('Elegir de la galería'));
      await tester.pumpAndSettle();
      expect(await galeria, OrigenDeFoto.galeria);

      final Future<OrigenDeFoto?> camara = preguntarOrigenConHoja();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tomar foto'));
      await tester.pumpAndSettle();
      expect(await camara, OrigenDeFoto.camara);

      final Future<OrigenDeFoto?> nada = preguntarOrigenConHoja();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Tomar foto'), findsNothing);
      expect(await nada, isNull);
    });
  });

  group('elegir una foto en el teléfono', () {
    late List<OrigenDeFoto> origenes;
    late Uint8List laFoto;

    setUp(() {
      enElTelefono = () => true;
      origenes = <OrigenDeFoto>[];
      laFoto = foto(640, 480);
      preguntarOrigenDeFoto = () async => OrigenDeFoto.camara;
      tomadorDeFotos = (OrigenDeFoto origen) async {
        origenes.add(origen);
        return (nombre: 'IMG_0001.jpg', bytes: laFoto);
      };
    });

    test('comprobante: sale comprobante.jpg de 300 KB o menos, sin los datos de la foto', () async {
      laFoto = foto(900, 600, orientacion: 6);
      final ArchivoElegido? a = await elegirComprobante();
      expect(a, isNotNull);
      expect(a!.nombre, 'comprobante.jpg');
      expect(a.bytes.length, lessThanOrEqualTo(maximoComprobante));
      expect(a.bytes.sublist(0, 2), <int>[0xFF, 0xD8]);
      expect(traeExif(a.bytes), isFalse);
      expect(origenes, <OrigenDeFoto>[OrigenDeFoto.camara]);
    });

    test('comprobante de la galería', () async {
      preguntarOrigenDeFoto = () async => OrigenDeFoto.galeria;
      expect((await elegirComprobante())!.nombre, 'comprobante.jpg');
      expect(origenes, <OrigenDeFoto>[OrigenDeFoto.galeria]);
    });

    test('cerrar la hoja o la cámara no hace nada (nulo y sin error)', () async {
      preguntarOrigenDeFoto = () async => null;
      expect(await elegirComprobante(), isNull);
      expect(origenes, isEmpty);
      preguntarOrigenDeFoto = () async => OrigenDeFoto.camara;
      tomadorDeFotos = (OrigenDeFoto origen) async => null;
      expect(await elegirComprobante(), isNull);
    });

    test('una foto que no se puede leer o una cámara que falla: el mismo error que la web', () async {
      laFoto = Uint8List.fromList(<int>[1, 2, 3, 4]);
      await expectLater(elegirComprobante(), throwsA(isA<NoSePudoLeerArchivo>()));
      tomadorDeFotos = (OrigenDeFoto origen) async => throw PlatformException(code: 'no_available_camera');
      await expectLater(elegirComprobante(), throwsA(isA<NoSePudoLeerArchivo>()));
      // Tras el error se puede volver a intentar.
      tomadorDeFotos = (OrigenDeFoto origen) async => (nombre: 'IMG_0002.jpg', bytes: foto(320, 240));
      expect((await elegirComprobante())!.nombre, 'comprobante.jpg');
    });

    test('«Tomar o elegir foto» devuelve el nombre de la foto, como la web', () async {
      expect(await elegirImagen(), 'IMG_0001.jpg');
      preguntarOrigenDeFoto = () async => null;
      expect(await elegirImagen(), isNull);
    });

    test('en las pruebas de siempre no se abre la hoja ni la cámara', () async {
      enElTelefono = telefonoOriginal;
      preguntarOrigenDeFoto = () async => fail('no debe preguntar');
      expect(await elegirComprobante(), isNull);
      expect(await elegirImagen(), isNull);
    });
  });

  group('achicar el comprobante como la web', () {
    test('una foto grande queda en 300 KB o menos, con el lado mayor de 1600 px o menos', () {
      final Uint8List grande = foto(2000, 1500);
      expect(grande.length, greaterThan(maximoComprobante));
      final Uint8List? jpg = comprimirComprobante(grande);
      expect(jpg, isNotNull);
      expect(jpg!.length, lessThanOrEqualTo(maximoComprobante));
      final img.Image leida = img.decodeJpg(jpg)!;
      expect(math.max(leida.width, leida.height), lessThanOrEqualTo(ladoMaximoComprobante));
      expect(leida.width / leida.height, closeTo(2000 / 1500, 0.01));
    });

    test('sale derecha según su orientación y sin datos de la foto', () {
      final Uint8List girada = foto(400, 300, orientacion: 6, calidad: 80);
      expect(traeExif(girada), isTrue);
      final Uint8List jpg = comprimirComprobante(girada)!;
      expect(traeExif(jpg), isFalse);
      final img.Image leida = img.decodeJpg(jpg)!;
      expect(leida.width, 300);
      expect(leida.height, 400);
    });

    test('una foto chica no se agranda', () {
      final img.Image leida = img.decodeJpg(comprimirComprobante(foto(320, 240, calidad: 80))!)!;
      expect(leida.width, 320);
      expect(leida.height, 240);
    });

    test('lo que no es una imagen, o una que no cabe ni a lo más chico: nulo', () {
      expect(comprimirComprobante(Uint8List.fromList(<int>[1, 2, 3])), isNull);
      expect(comprimirComprobante(foto(800, 600), maximo: 1000), isNull);
    });
  });

  // ---------- Lo guardado en el teléfono ----------

  group('lo guardado en el teléfono', () {
    test('en las pruebas de siempre no se toca el teléfono y no se guarda nada', () async {
      bool abierto = false;
      abridorDelAlmacen = () async {
        abierto = true;
        return AlmacenEnMemoria();
      };
      await prepararAlmacen();
      expect(abierto, isFalse);
      expect(almacenDelNavegador(), isA<AlmacenNulo>());
    });

    test('la apariencia y el borrador siguen ahí al cerrar y abrir la app (mismas claves que la web)', () async {
      enElTelefono = () => true;
      // Lo que queda escrito en el teléfono; al abrir la app se lee entero.
      final Map<String, String> enElDisco = <String, String>{};
      abridorDelAlmacen = () async {
        final Map<String, String> leido = Map<String, String>.of(enElDisco);
        return AlmacenDelTelefono(
          leer: (String clave) => leido[clave],
          escribir: (String clave, String valor) async {
            leido[clave] = valor;
            enElDisco[clave] = valor;
          },
        );
      };
      await prepararAlmacen();
      final AlmacenLocal primera = almacenDelNavegador();
      expect(primera, isA<AlmacenDelTelefono>());
      final PreferenciasApariencia antes = PreferenciasApariencia()..usarAlmacen(primera);
      antes.elegirModo(ThemeMode.dark);
      antes.elegirPaleta('larimar');
      primera.guardar(claveBorradorNuevo, '{"nombre":"San de prueba"}');
      await Future<void>.delayed(Duration.zero);
      expect(enElDisco['misan.modo'], 'dark');
      expect(enElDisco['misan.paleta'], 'larimar');

      // Se cierra la app y se vuelve a abrir.
      olvidarAlmacenDelTelefono();
      expect(almacenDelNavegador(), isA<AlmacenNulo>());
      await prepararAlmacen();
      final PreferenciasApariencia despues = PreferenciasApariencia()..usarAlmacen(almacenDelNavegador());
      expect(despues.modoElegido, ThemeMode.dark);
      expect(despues.paletaId, 'larimar');
      expect(almacenDelNavegador().leer(claveBorradorNuevo), '{"nombre":"San de prueba"}');
    });

    test('si el teléfono falla o tarda, la app abre igual sin recordar nada', () async {
      enElTelefono = () => true;
      abridorDelAlmacen = () async => throw StateError('sin almacén');
      await prepararAlmacen();
      expect(almacenDelNavegador(), isA<AlmacenNulo>());
      abridorDelAlmacen = () => Completer<AlmacenLocal>().future;
      await prepararAlmacen(espera: const Duration(milliseconds: 20));
      expect(almacenDelNavegador(), isA<AlmacenNulo>());
    });

    test('leer o guardar que falla no rompe nada', () async {
      final AlmacenDelTelefono roto = AlmacenDelTelefono(
        leer: (String clave) => throw StateError('no es un texto'),
        escribir: (String clave, String valor) async => throw StateError('sin espacio'),
      );
      expect(roto.leer('misan.modo'), isNull);
      expect(() => roto.guardar('misan.modo', 'dark'), returnsNormally);
      await Future<void>.delayed(Duration.zero);
    });
  });

  // ---------- Entrar por un enlace https (App Links) ----------

  group('entrar por un enlace https', () {
    Map<String, Object?> filaInvitacion() => <String, Object?>{
          'nombre': 'San del colmado',
          'modalidad': 'igual',
          'frecuencia': 'quincenal',
          'cuota': 1000,
          'cupo': 6,
          'organizadora': 'Berta Luna',
          'lugares_libres': 3,
          'medios': false,
          'ganancia_pct': 0,
          'ganancia_por_numero': 0,
        };

    test('rutaDelEnlace lee la dirección entera igual que la ruta de la web', () {
      // Como los comparte la app (con «#») y sin «#».
      expect(rutaDelEnlace('https://app.misan.do/#/u/K7M2QX9P'), '/u/K7M2QX9P');
      expect(rutaDelEnlace('https://app.misan.do/u/K7M2QX9P'), '/u/K7M2QX9P');
      expect(rutaDelEnlace('https://qa.misan.do/#/u/K7M2QX9P'), '/u/K7M2QX9P');
      expect(rutaDelEnlace('https://app.misan.do/#/d/AB12CD34'), '/d/AB12CD34');
      expect(rutaDelEnlace('https://app.misan.do/d/AB12CD34'), '/d/AB12CD34');
      expect(rutaDelEnlace('https://app.misan.do/sanes'), '/sanes');
      expect(rutaDelEnlace('https://app.misan.do/#/pagos'), '/pagos');
      expect(rutaDelEnlace('https://app.misan.do/perfil'), '/perfil');
      expect(rutaDelEnlace('misan://app/u/K7M2QX9P'), '/u/K7M2QX9P');
      // Con la app ya abierta llega sin el anfitrión.
      expect(rutaDelEnlace('/#/u/K7M2QX9P'), '/u/K7M2QX9P');
      // Lo demás abre por el camino de siempre.
      expect(rutaDelEnlace('https://app.misan.do/'), isNull);
      expect(rutaDelEnlace('https://app.misan.do'), isNull);
      expect(rutaDelEnlace('https://app.misan.do/u/'), isNull);
      expect(rutaDelEnlace('https://app.misan.do/#/pagar'), isNull);
      expect(rutaDelEnlace('https://app.misan.do/#/san/s-1'), isNull);
      // En la web no cambia nada.
      expect(rutaDelEnlace('/u/K7M2QX9P'), '/u/K7M2QX9P');
      expect(rutaDelEnlace('/pagos'), '/pagos');
      expect(rutaDelEnlace('/'), isNull);
      expect(rutaDelEnlace(null), isNull);
    });

    testWidgets('la APK abre en la invitación con la dirección https entera, aunque tarde en conectar',
        (WidgetTester tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = 'https://app.misan.do/#/u/ABCDEFGH';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
      prepararReal(f);
      telefonoReal(tester);
      // Como main(): el enlace se lee antes de abrir la app.
      final String? enlace = rutaDelEnlace(tester.binding.platformDispatcher.defaultRouteName);
      expect(enlace, '/u/ABCDEFGH');
      await tester.pumpWidget(ArranqueReal(
        iniciar: () => Future<void>.delayed(const Duration(milliseconds: 300)),
        app: MisanApp(rutaInicial: enlace),
      ));
      await tester.pump();
      expect(find.byType(PantallaInvitacionReal), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaInvitacionReal), findsOneWidget);
      expect(f.datosRpc.any(((String, Map<String, Object?>) d) => d.$1 == 'ver_invitacion'), isTrue);
      await cerrar(tester);
    });

    testWidgets('sin la ruta aparte, la app también abre la invitación de la dirección entera', (WidgetTester tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = 'https://app.misan.do/#/u/K7M2QX9P';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
      prepararReal(f);
      telefonoReal(tester);
      await tester.pumpWidget(const MisanApp());
      await tester.pumpAndSettle();
      expect(find.byType(PantallaInvitacionReal), findsOneWidget);
      expect(rutaVisible.value, '/u/K7M2QX9P');
      await cerrar(tester);
    });

    testWidgets('en la maqueta, la dirección entera también abre la invitación', (WidgetTester tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = 'https://app.misan.do/#/u/K7M2QX9P';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      telefonoReal(tester);
      await tester.pumpWidget(const MisanApp());
      await tester.pumpAndSettle();
      expect(find.byType(PantallaInvitacion), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con la app abierta, tocar el enlace abre la invitación encima', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
      prepararReal(f);
      telefonoReal(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/sanes'));
      await tester.pumpAndSettle();
      expect(find.byType(PantallaInvitacionReal), findsNothing);
      final ByteData mensaje = const JSONMethodCodec().encodeMethodCall(const MethodCall(
        'pushRouteInformation',
        <String, Object?>{'location': 'https://app.misan.do/#/u/K7M2QX9P', 'state': null},
      ));
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage('flutter/navigation', mensaje, (ByteData? _) {});
      await tester.pumpAndSettle();
      expect(find.byType(PantallaInvitacionReal), findsOneWidget);
      expect(rutaVisible.value, '/u/K7M2QX9P');
      await cerrar(tester);
    });
  });

  // ---------- «Administración de MiSan» abre el panel completo ----------

  group('Administración de MiSan', () {
    ServidorFalso conAdmin({required bool admin, int sinRevisar = 0}) {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['soy_admin'] = admin;
      f.respuestasRpc['resumen_admin'] = <Object?>[
        <String, Object?>{'reportes_personas': sinRevisar, 'errores_app': 4, 'opiniones_7_dias': 2},
      ];
      return f;
    }

    test('el subtítulo dice cuántos reportes faltan por revisar, en singular o plural', () {
      expect(subtituloDelPanel(0), 'Panel completo. Te pide tu código de verificación.');
      expect(subtituloDelPanel(1), '1 reporte sin revisar. Abre el panel completo; te pide tu código de verificación.');
      expect(subtituloDelPanel(3), '3 reportes sin revisar. Abre el panel completo; te pide tu código de verificación.');
    });

    for (final (int, String, bool) caso in <(int, String, bool)>[
      (0, 'Panel completo. Te pide tu código de verificación.', false),
      (1, '1 reporte sin revisar. Abre el panel completo; te pide tu código de verificación.', true),
      (3, '3 reportes sin revisar. Abre el panel completo; te pide tu código de verificación.', true),
    ]) {
      testWidgets('con ${caso.$1} sin revisar: «${caso.$2}» y ${caso.$3 ? 'con' : 'sin'} punto en Perfil',
          (WidgetTester tester) async {
        prepararReal(conAdmin(admin: true, sinRevisar: caso.$1));
        await abrir(tester, '/perfil');
        expect(find.text('Administración de MiSan'), findsOneWidget);
        expect(find.text(caso.$2), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('punto-perfil')), caso.$3 ? findsOneWidget : findsNothing);
        await cerrar(tester);
      });
    }

    test('el aviso «reporte» abre el panel con la misma función que la fila', () {
      servidorDelPanel = 'https://api.misan.do';
      final DestinoDeAviso? destino = destinoDeAviso(
        AvisoReal(
          id: 'a-1',
          tipo: 'reporte',
          texto: 'Elsa Mora reportó un problema.',
          sanId: null,
          leida: false,
          creada: DateTime(2030),
        ),
        sanEsMio: false,
      );
      expect(destino, isNotNull);
      expect(destino!.abrir, abrirPanelDeAdministracion);
      destino.abrir!();
      expect(enlacesAbiertos, <String>['https://api.misan.do/admin/']);
    });

    test('la dirección del panel es {MISAN_URL}/admin/', () {
      expect(direccionDelPanel('https://api.misan.do'), 'https://api.misan.do/admin/');
      expect(direccionDelPanel('https://api.misan.do/'), 'https://api.misan.do/admin/');
      expect(direccionDelPanel('https://qa-api.misan.do'), 'https://qa-api.misan.do/admin/');
    });

    testWidgets('quien administra ve la fila con su texto y al tocarla se abre el panel, no otra pantalla',
        (WidgetTester tester) async {
      servidorDelPanel = 'https://api.misan.do';
      prepararReal(conAdmin(admin: true));
      await abrir(tester, '/perfil');
      expect(find.text('Administración de MiSan'), findsOneWidget);
      expect(find.text('Panel completo. Te pide tu código de verificación.'), findsOneWidget);
      await tocarTexto(tester, 'Administración de MiSan');
      expect(enlacesAbiertos, <String>['https://api.misan.do/admin/']);
      expect(find.text('Administración de MiSan'), findsOneWidget);
      expect(find.text('Incluir cuentas de prueba'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('quien no administra no ve la fila', (WidgetTester tester) async {
      prepararReal(conAdmin(admin: false));
      await abrir(tester, '/perfil');
      expect(find.text('Administración de MiSan'), findsNothing);
      expect(find.text('Panel completo. Te pide tu código de verificación.'), findsNothing);
      await cerrar(tester);
    });

    test('en el teléfono el panel se abre con el abridor de páginas, no con el de WhatsApp', () async {
      enElTelefono = () => true;
      final List<Uri> paginas = <Uri>[];
      final List<Uri> enlaces = <Uri>[];
      abridorDePaginas = (Uri u) async {
        paginas.add(u);
        return true;
      };
      abridorDeEnlaces = (Uri u) async {
        enlaces.add(u);
        return true;
      };
      servidorDelPanel = 'https://api.misan.do';
      abrirPanelDeAdministracion();
      await Future<void>.delayed(Duration.zero);
      expect(paginas, <Uri>[Uri.parse('https://api.misan.do/admin/')]);
      expect(enlaces, isEmpty);
      expect(enlacesAbiertos, <String>['https://api.misan.do/admin/']);
    });

    test('dentro de la app con la vista de navegador del sistema; si no se puede, en el navegador', () async {
      final Uri panel = Uri.parse('https://api.misan.do/admin/');
      final List<LaunchMode> modos = <LaunchMode>[];
      Future<bool> Function(Uri, LaunchMode) lanzador(bool Function(LaunchMode modo) responde) =>
          (Uri u, LaunchMode modo) async {
            modos.add(modo);
            return responde(modo);
          };

      expect(await abrirEnlaceEnLaApp(panel, lanzar: lanzador((LaunchMode m) => true)), isTrue);
      expect(modos, <LaunchMode>[LaunchMode.inAppBrowserView]);

      modos.clear();
      expect(await abrirEnlaceEnLaApp(panel, lanzar: lanzador((LaunchMode m) => m == LaunchMode.externalApplication)),
          isTrue);
      expect(modos, <LaunchMode>[LaunchMode.inAppBrowserView, LaunchMode.externalApplication]);

      modos.clear();
      expect(
          await abrirEnlaceEnLaApp(panel, lanzar: lanzador((LaunchMode m) {
            if (m == LaunchMode.inAppBrowserView) throw StateError('sin vista de navegador');
            return true;
          })),
          isTrue);
      expect(modos, <LaunchMode>[LaunchMode.inAppBrowserView, LaunchMode.externalApplication]);

      expect(await abrirEnlaceEnLaApp(panel, lanzar: (Uri u, LaunchMode m) async => throw StateError('nada')), isFalse);
    });
  });
}
