import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/calculadora.dart' show DatosCalculadora;
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/importar.dart' show argumentoMigrar;
import 'package:misan/pantallas/nuevo.dart' show etiquetaNuevoVisible;
import 'package:misan/pantallas/real/migrar_san_real.dart' show claveDePasosDeMigrar;
import 'package:misan/pantallas/real/rutas_real.dart' show datosDeNuevoEnLaDireccion, nuevoPendiente;
import 'package:misan/real/caja_negra.dart' show cajaNegra;
import 'package:misan/servidor/servidor.dart' show ErrorDeServidor;
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// Pulido Impeccable 0.41.0 (parte de la app A1): «Pasar un san que ya empezó», el enlace de la calculadora de la
/// portada, Inicio vacío y los pasos de pasar el san. Todo con servidor de mentira y datos inventados.
void main() {
  String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime hoyReal() {
    final DateTime n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime dia(int desdeHoy) => hoyReal().add(Duration(days: desdeHoy));

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  void pantallaAlta(WidgetTester tester, [Size tam = const Size(390, 3000)]) {
    tester.view.physicalSize = tam;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  String textoVisible(WidgetTester tester) => <String>[
        for (final RichText r in tester.widgetList<RichText>(find.byType(RichText))) r.text.toPlainText(),
      ].join(' | ');

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  // ---------------------------------------------------------------------------------------------------------------
  // F7: «Nuevo san» con los datos de la calculadora de la portada en la dirección.
  // ---------------------------------------------------------------------------------------------------------------
  group('F7 · el enlace de la calculadora', () {
    const String bueno = '/nuevo?cuota=1500&numeros=8&frecuencia=mensual&primero=2030-03-15';

    test('lee cuota, números, frecuencia y primera fecha (de la ruta o de la dirección entera)', () {
      for (final String d in <String>[bueno, 'https://app.misan.do/#$bueno', 'https://app.misan.do$bueno']) {
        final DatosCalculadora? r = datosDeNuevoEnLaDireccion(d);
        expect(r, isNotNull, reason: d);
        expect(r!.cuota, 1500);
        expect(r.numeros, 8);
        expect(r.frecuencia, Frecuencia.mensual);
        expect(r.primerCobro, DateTime(2030, 3, 15));
        expect(r.comision, 0);
      }
      expect(datosDeNuevoEnLaDireccion('/nuevo?primero=2030-03-01&frecuencia=semanal&numeros=10&cuota=500')!.frecuencia,
          Frecuencia.semanal);
      expect(datosDeNuevoEnLaDireccion('/nuevo?cuota=500&numeros=10&frecuencia=quincenal&primero=2030-03-01')!.frecuencia,
          Frecuencia.quincenal);
    });

    test('datos raros o ausentes se ignoran sin romper', () {
      for (final String? d in <String?>[
        null,
        '',
        '/nuevo',
        '/nuevo?',
        '/nuevo?cuota=1500',
        '/nuevo?cuota=abc&numeros=8&frecuencia=mensual&primero=2030-03-15',
        '/nuevo?cuota=-5&numeros=8&frecuencia=mensual&primero=2030-03-15',
        '/nuevo?cuota=0&numeros=8&frecuencia=mensual&primero=2030-03-15',
        '/nuevo?cuota=1500&numeros=1&frecuencia=mensual&primero=2030-03-15',
        '/nuevo?cuota=1500&numeros=101&frecuencia=mensual&primero=2030-03-15',
        '/nuevo?cuota=1500&numeros=8&frecuencia=diaria&primero=2030-03-15',
        '/nuevo?cuota=1500&numeros=8&frecuencia=mensual&primero=2030-13-45',
        '/nuevo?cuota=1500&numeros=8&frecuencia=mensual&primero=ayer',
        '/nuevo?cuota=1500&numeros=8&frecuencia=mensual&primero=2030-02-31',
        '/nuevo?cuota=15.5&numeros=8&frecuencia=mensual&primero=2030-03-15',
        '/nuevo?cuota=%ZZ&numeros=8&frecuencia=mensual&primero=2030-03-15',
        '/otra?cuota=1500&numeros=8&frecuencia=mensual&primero=2030-03-15',
        'https://app.misan.do/#/u/K7M2QX9P',
      ]) {
        expect(datosDeNuevoEnLaDireccion(d), isNull, reason: '$d');
      }
    });

    test('rutaDelEnlace deja la ruta de «Nuevo san» solo si trae datos buenos', () {
      expect(rutaDelEnlace(bueno), bueno);
      expect(rutaDelEnlace('https://app.misan.do/#$bueno'), bueno);
      expect(rutaDelEnlace('/nuevo?cuota=abc'), isNull);
      expect(rutaDelEnlace('/nuevo'), isNull);
      // Lo de siempre no cambia.
      expect(rutaDelEnlace('/u/K7M2QX9P'), '/u/K7M2QX9P');
      expect(rutaDelEnlace('/pagos'), '/pagos');
    });

    testWidgets('con sesión: «Nuevo san» abre con esos datos y solo falta el nombre', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: bueno));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      await escribirCampo(tester, 'Nombre del san', 'San del enlace');
      await seguirPregunta(tester);
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.textContaining('Cada turno cobra ${pesos(12000)}'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con datos raros abre «Nuevo san» vacío, como hoy', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo?cuota=abc&numeros=8'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });

    testWidgets('sin sesión: pide entrar y recuerda los datos', (WidgetTester tester) async {
      nuevoPendiente = null;
      addTearDown(() => nuevoPendiente = null);
      prepararReal(ServidorFalso());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: bueno));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo se llama tu san?'), findsNothing);
      expect(nuevoPendiente, isNotNull);
      expect(nuevoPendiente!.cuota, 1500);
      expect(nuevoPendiente!.numeros, 8);
      await cerrar(tester);
    });

    testWidgets('al entrar con datos pendientes se llega a «Nuevo san» con ellos', (WidgetTester tester) async {
      nuevoPendiente = DatosCalculadora(
          numeros: 8, cuota: 1500, frecuencia: Frecuencia.mensual, primerCobro: DateTime(2030, 3, 15), comision: 0);
      addTearDown(() => nuevoPendiente = null);
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      expect(nuevoPendiente, isNull);
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      await cerrar(tester);
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  // F5, F24, F37, F38, F40: la puerta y las filas de «Nuevo san».
  // ---------------------------------------------------------------------------------------------------------------
  group('la puerta de «Pasar un san que ya empezó»', () {
    test('F40: la etiqueta «NUEVO» caduca', () {
      expect(etiquetaNuevoVisible(DateTime(2026, 12, 20)), isTrue);
      expect(etiquetaNuevoVisible(DateTime(2027, 1, 31)), isTrue);
      expect(etiquetaNuevoVisible(DateTime(2027, 2, 1)), isFalse);
    });

    testWidgets('F37/F38: las filas de «¿Qué quieres hacer?» llevan flecha y no dicen «Se guarda solo»',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres hacer?'), findsOneWidget);
      expect(find.text('Se guarda solo'), findsNothing);
      expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsAtLeastNWidgets(3));
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      expect(find.text('¿Dónde lo llevas hoy?'), findsOneWidget);
      expect(find.text('Se guarda solo'), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(2));
      await cerrar(tester);
    });

    testWidgets('F5/F24: Inicio sin nada es un solo bloque con tres caminos; «Pasar un san…» abre «¿Dónde lo llevas hoy?»',
        (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester, const Size(390, 844));
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      expect(find.text('Nada por ahora'), findsNothing);
      expect(find.text('Empezar un san nuevo'), findsOneWidget);
      expect(find.text('Pasar un san que ya empezó'), findsOneWidget);
      expect(find.text('Unirme con un código'), findsOneWidget);
      await tocarTexto(tester, 'Pasar un san que ya empezó');
      expect(find.text('¿Dónde lo llevas hoy?'), findsOneWidget);
      expect(find.text('¿Qué quieres hacer?'), findsNothing);
      // Atrás sale de «Nuevo san»: no hay una pregunta de más.
      await tester.tap(find.byTooltip('Volver').first);
      await tester.pumpAndSettle();
      expect(find.text('¿Dónde lo llevas hoy?'), findsNothing);
      expect(find.text('Empieza tu primer san'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('F71: el importador de un san que ya empezó lo dice', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      claveNavegador.currentState!.pushNamed('/importar', arguments: argumentoMigrar);
      await tester.pumpAndSettle();
      expect(find.text('Pasar tu san a MiSan'), findsOneWidget);
      expect(find.text('Sube la lista de tu san que ya empezó.'), findsOneWidget);
      expect(find.text('Después te pregunto lo que falte.'), findsOneWidget);
      await cerrar(tester);
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  // Los pasos de pasar el san.
  // ---------------------------------------------------------------------------------------------------------------
  /// Un san por pasar de 8 personas inventadas y 8 fechas (las 5 primeras ya pasaron). Organiza Ana.
  ServidorFalso sanPorPasar() {
    final List<int> dias = <int>[-75, -60, -45, -30, -15, 15, 30, 45];
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
      id: 's-1',
      nombre: 'San de la libreta',
      modalidad: 'igual',
      cupo: dias.length,
      numerosPorFecha: 1,
      tope: null,
      medios: false,
      estado: 'formando',
      orden: 'a_mano',
      organizadoraId: 'p-1',
      primerPago: iso(dia(dias.first)),
      migracion: 'pendiente',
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
    f.tablas['cobros'] = <Map<String, Object?>>[
      for (int i = 0; i < dias.length; i++)
        filaCobro('c-${i + 1}', 'f-${i + 1}', i == dias.length - 1 ? 'm-1' : 'm-${i + 2}', 1),
    ];
    return f;
  }

  Future<void> abrirSan(WidgetTester tester) async {
    pantallaAlta(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester tester, int n) async {
    await tester.tap(find.byKey(ValueKey<String>('fecha-$n')));
    await tester.pumpAndSettle();
  }

  Finder masDe(String persona) => find.descendant(
      of: find.byKey(ValueKey<String>('debe-$persona')), matching: find.widgetWithIcon(IconButton, Icons.add_rounded));

  group('pasar el san', () {
    testWidgets('F4/F8: el san por pasar dice que falta un paso y su botón dice «Pasar a MiSan»', (WidgetTester tester) async {
      prepararReal(sanPorPasar());
      await abrirSan(tester);
      expect(find.text('Falta un paso para pasar tu san'), findsOneWidget);
      expect(find.text('Pasar a MiSan'), findsOneWidget);
      expect(find.text('Empezar el san'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('F4: en Inicio, «Para organizar» dice que falta decir hasta dónde va', (WidgetTester tester) async {
      prepararReal(sanPorPasar());
      pantallaAlta(tester);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
      await tester.pumpAndSettle();
      expect(find.text('Falta decir hasta dónde va'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('F34/F30/F10/F9/F35/F69: textos de los dos pasos', (WidgetTester tester) async {
      prepararReal(sanPorPasar());
      await abrirSan(tester);
      await tocarTexto(tester, 'Pasar a MiSan');
      expect(find.text('Pasar tu san a MiSan'), findsOneWidget);
      // F34: antes de elegir, «Cobra», no «Le toca».
      expect(find.text('Le toca'), findsNothing);
      expect(find.text('Cobra'), findsAtLeastNWidgets(3));
      // F30: «Seguir» apagado dice por qué.
      expect(find.text('Elige una fecha para seguir.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      await elegir(tester, 5);
      expect(find.text('Elige una fecha para seguir.'), findsNothing);
      await tocarTexto(tester, 'Seguir');
      // F10 y F9.
      expect(find.text('No le mandamos ningún mensaje a nadie por lo de antes. Tú decides si se lo recuerdas.'),
          findsOneWidget);
      expect(find.text('Se anotan en las fechas más recientes de antes.'), findsNothing);
      await tocarTexto(tester, 'Sí, hay quien debe');
      expect(find.text('Se anotan en las fechas más recientes de antes.'), findsOneWidget);
      // F35: quien organiza sale como «Tú».
      expect(find.descendant(of: find.byKey(const ValueKey<String>('debe-p-1')), matching: find.text('Tú')), findsOneWidget);
      // F69: «−» y «+» dicen de quién.
      expect(find.byTooltip('Agregar una cuota a Berta L.'), findsOneWidget);
      expect(find.byTooltip('Quitar una cuota a Berta L.'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('F1/F12: antes de pasar hay una hoja que resume y avisa; «Revisar» no llama; al confirmar sale «Listo»',
        (WidgetTester tester) async {
      final ServidorFalso f = sanPorPasar();
      prepararReal(f);
      await abrirSan(tester);
      await tocarTexto(tester, 'Pasar a MiSan');
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      await tester.tap(masDe('p-2'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Pasar mi san');
      expect(find.text('¿Pasamos tu san así?'), findsOneWidget);
      final String hoja = textoVisible(tester);
      expect(hoja, contains('Ya cobraron 5 de 8:'));
      expect(hoja, contains('Debe de antes:'));
      expect(hoja, contains('Berta L., 1 cuota'));
      expect(hoja, contains('Desde el ${fechaCorta(dia(15))}'));
      expect(hoja, contains('A nadie le llega aviso por lo de antes.'));
      expect(hoja, contains('Esto no se puede deshacer.'));
      expect(veces(f, 'migrar_san'), 0);
      // «Revisar» vuelve sin llamar.
      await tocarTexto(tester, 'Revisar');
      expect(find.text('¿Pasamos tu san así?'), findsNothing);
      expect(veces(f, 'migrar_san'), 0);
      expect(find.text('¿Alguien quedó debiendo?'), findsOneWidget);
      // Confirmar llama UNA vez y sale «Listo» con lo que pasó.
      await tocarTexto(tester, 'Pasar mi san');
      await tocarTexto(tester, 'Sí, pasar mi san');
      expect(veces(f, 'migrar_san'), 1);
      expect(find.text('Listo: tu san ya está en MiSan'), findsOneWidget);
      expect(find.text('Ya cobraron 5 de 8'), findsOneWidget);
      expect(find.text('Lo de antes quedó anotado.'), findsOneWidget);
      expect(find.text('Berta L. debe 1 cuota'), findsOneWidget);
      expect(find.textContaining('Próxima: ${fechaCorta(dia(15))}'), findsOneWidget);
      expect(find.text('Ver el san'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('F11: si el servidor se niega, el error sale junto al botón', (WidgetTester tester) async {
      final ServidorFalso f = sanPorPasar();
      prepararReal(f);
      await abrirSan(tester);
      await tocarTexto(tester, 'Pasar a MiSan');
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      f.fallarCon(ErrorDeServidor('Este san ya se pasó.'));
      await tocarTexto(tester, 'Pasar mi san');
      await tocarTexto(tester, 'Sí, pasar mi san');
      expect(find.text('Este san ya se pasó.'), findsOneWidget);
      final double error = tester.getTopLeft(find.text('Este san ya se pasó.')).dy;
      final double boton = tester.getTopLeft(find.text('Pasar mi san')).dy;
      expect(error, lessThan(boton));
      expect(boton - error, lessThan(80));
      await cerrar(tester);
    });

    testWidgets('F68: lo marcado se recuerda si la app se cierra a mitad de los pasos', (WidgetTester tester) async {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      cajaNegra.almacen = alm;
      addTearDown(() => cajaNegra.almacen = const AlmacenNulo());
      final ServidorFalso f = sanPorPasar();
      prepararReal(f);
      await abrirSan(tester);
      await tocarTexto(tester, 'Pasar a MiSan');
      await elegir(tester, 4);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Sí, hay quien debe');
      await tester.tap(masDe('p-2'));
      await tester.pumpAndSettle();
      expect(alm.leer(claveDePasosDeMigrar('s-1')), isNotEmpty);
      // Se cierra todo y se abre otra vez.
      await cerrar(tester);
      prepararReal(f);
      await abrirSan(tester);
      await tocarTexto(tester, 'Pasar a MiSan');
      expect(find.text('¿Alguien quedó debiendo?'), findsOneWidget);
      expect(find.text('Debe 1 cuota'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver').first);
      await tester.pumpAndSettle();
      expect(find.text('Ya cobró'), findsNWidgets(4));
      await cerrar(tester);
    });

    testWidgets('sin desbordes a 360 de ancho con letra 1.3 en la hoja y en «Listo»', (WidgetTester tester) async {
      prepararReal(sanPorPasar());
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      pantallaAlta(tester, const Size(360, 3000));
      await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tocarTexto(tester, 'Pasar a MiSan');
      await elegir(tester, 5);
      await tocarTexto(tester, 'Seguir');
      await tocarTexto(tester, 'Pasar mi san');
      expect(tester.takeException(), isNull);
      await tocarTexto(tester, 'Sí, pasar mi san');
      expect(find.text('Listo: tu san ya está en MiSan'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await cerrar(tester);
    });
  });
}
