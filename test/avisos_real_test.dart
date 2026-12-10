import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/san_real.dart';
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/servidor/servidor.dart';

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

  String hace(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();

  /// Un aviso con la forma de `mis_avisos`.
  Map<String, Object?> fila(String id, String texto,
          {String tipo = 'se_unio', bool leida = false, Object? datos = const <String, Object?>{'san_id': 's-1'}, Duration antes = const Duration(seconds: 30)}) =>
      <String, Object?>{'id': id, 'tipo': tipo, 'texto': texto, 'datos': datos, 'leida': leida, 'creada': hace(antes)};

  group('cuandoTexto', () {
    final DateTime ahora = DateTime(2026, 12, 6, 10, 0);

    test('ahora, minutos, horas, ayer y fecha', () {
      expect(cuandoTexto(DateTime(2026, 12, 6, 9, 59, 40), ahora), 'ahora');
      expect(cuandoTexto(DateTime(2026, 12, 6, 9, 55), ahora), 'hace 5 min');
      expect(cuandoTexto(DateTime(2026, 12, 6, 7, 0), ahora), 'hace 3 h');
      expect(cuandoTexto(DateTime(2026, 12, 5, 8, 0), ahora), 'ayer');
      expect(cuandoTexto(DateTime(2026, 12, 6, 0, 0), DateTime(2026, 12, 6, 23, 0)), 'hace 23 h');
      expect(cuandoTexto(DateTime(2026, 12, 6, 8, 0), DateTime(2026, 12, 12, 10, 0)), '6 dic');
    });

    test('con otro año lleva el año', () {
      expect(cuandoTexto(DateTime(2025, 12, 6, 8, 0), ahora), '6 dic 2025');
    });
  });

  group('AvisoReal.deFila', () {
    test('fila completa', () {
      final AvisoReal? a = AvisoReal.deFila(<String, Object?>{
        'id': 'a-1',
        'tipo': 'se_unio',
        'texto': 'Carla Mora se unió a Prueba',
        'datos': <String, Object?>{'san_id': 's-1', 'miembro_id': 'm-9'},
        'leida': false,
        'creada': '2026-12-06T14:00:00Z',
      });
      expect(a, isNotNull);
      expect(a!.id, 'a-1');
      expect(a.tipo, 'se_unio');
      expect(a.texto, 'Carla Mora se unió a Prueba');
      expect(a.sanId, 's-1');
      expect(a.leida, isFalse);
      expect(a.creada.toUtc(), DateTime.utc(2026, 12, 6, 14));
    });

    test('con datos nulo no trae san', () {
      final AvisoReal? a = AvisoReal.deFila(<String, Object?>{
        'id': 'a-2',
        'tipo': 'pago_revisado',
        'texto': 'Te confirmaron un pago',
        'datos': null,
        'leida': true,
        'creada': '2026-12-06T14:00:00Z',
      });
      expect(a, isNotNull);
      expect(a!.sanId, isNull);
      expect(a.leida, isTrue);
    });

    test('sin id (o sin texto) se descarta', () {
      expect(AvisoReal.deFila(<String, Object?>{'texto': 'Hola', 'creada': '2026-12-06T14:00:00Z'}), isNull);
      expect(AvisoReal.deFila(<String, Object?>{'id': 'a-3', 'creada': '2026-12-06T14:00:00Z'}), isNull);
    });
  });

  testWidgets('Inicio: la campana dice cuántos avisos hay sin leer', (WidgetTester tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mis_avisos'] = <Object?>[
      fila('a-1', 'Carla Mora se unió a Prueba'),
      fila('a-2', 'Berta Luna confirmó tu pago', tipo: 'pago_revisado', leida: true),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.bySemanticsLabel('Avisos, 1 sin leer'), findsOneWidget);
    expect(datosDe(f, 'mis_avisos'), <String, Object?>{'p_limite': 50});
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('Inicio: sin avisos sin leer la campana dice «Avisos»', (WidgetTester tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mis_avisos'] = <Object?>[fila('a-2', 'Berta Luna confirmó tu pago', tipo: 'pago_revisado', leida: true)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.bySemanticsLabel('Avisos'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('sin leer')), findsNothing);
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('la campana abre los avisos, los marca leídos una vez y al volver ya no hay punto',
      (WidgetTester tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_avisos'] = <Object?>[
      fila('a-1', 'Carla Mora se unió a Prueba'),
      fila('a-2', 'Berta Luna confirmó tu pago', tipo: 'pago_revisado', leida: true, antes: const Duration(days: 2)),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    await tester.tap(find.byTooltip('Avisos'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Avisos')), findsOneWidget);
    expect(find.text('Carla Mora se unió a Prueba'), findsOneWidget);
    expect(find.text('Berta Luna confirmó tu pago'), findsOneWidget);
    // El título de la pantalla y el del grupo «Avisos».
    expect(find.text('Avisos'), findsNWidgets(2));
    expect(find.text('ahora'), findsOneWidget);
    // El punto de esta visita se queda aunque ya se marcó como leído.
    expect(find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == 'Sin leer'), findsOneWidget);
    expect(veces(f, 'marcar_leidas'), 1);
    // El servidor ya los tiene leídos: al volver, Inicio los lee otra vez y no hay punto.
    f.respuestasRpc['mis_avisos'] = <Object?>[
      fila('a-1', 'Carla Mora se unió a Prueba', leida: true),
      fila('a-2', 'Berta Luna confirmó tu pago', tipo: 'pago_revisado', leida: true, antes: const Duration(days: 2)),
    ];
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Avisos'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('sin leer')), findsNothing);
    expect(veces(f, 'marcar_leidas'), 1);
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('sin avisos: «No tienes avisos.» y no se marca nada', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mis_avisos'] = <Object?>[];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/avisos');
    expect(find.text('No tienes avisos.'), findsOneWidget);
    expect(find.text('Aquí verás cuando alguien se una a tu san, te envíe un pago o te lo confirme.'), findsOneWidget);
    expect(veces(f, 'marcar_leidas'), 0);
    await cerrar(tester);
  });

  testWidgets('si el servidor aún no tiene mis_avisos, se ve vacío y sin error', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'mis_avisos') throw ErrorDeServidor('Algo salió mal. Inténtalo otra vez.', funcionNoExiste: true);
    };
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/avisos');
    expect(find.text('No tienes avisos.'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(find.text('Algo salió mal. Inténtalo otra vez.'), findsNothing);
    expect(veces(f, 'marcar_leidas'), 0);
    await cerrar(tester);
  });

  testWidgets('un error de red enseña el mensaje y «Reintentar» trae la lista', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mis_avisos'] = <Object?>[fila('a-1', 'Carla Mora se unió a Prueba')];
    int intentos = 0;
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      // Falla la primera lectura (la de la pantalla); la de «Reintentar» sale bien.
      if (funcion == 'mis_avisos' && ++intentos <= 1) {
        throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
      }
    };
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/avisos');
    expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(veces(f, 'marcar_leidas'), 0);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Carla Mora se unió a Prueba'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('tocar un aviso de un san mío abre ese san; si no es mío no hace nada', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_avisos'] = <Object?>[
      fila('a-1', 'Carla Mora se unió a Prueba'),
      fila('a-2', 'Otro aviso de otro san', datos: <String, Object?>{'san_id': 's-99'}),
    ];
    prepararReal(f);
    telefonoReal(tester);
    // Se llega desde Inicio, que es donde se cargan mis sanes.
    await abrir(tester);
    await tester.tap(find.byTooltip('Avisos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otro aviso de otro san'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaSanReal), findsNothing);
    await tester.tap(find.text('Carla Mora se unió a Prueba'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaSanReal), findsOneWidget);
    await cerrar(tester);
  });

  group('avisos que se borran (DB38)', () {
    Future<ServidorFalso> conDos(WidgetTester tester, {void Function(ServidorFalso)? ajustar}) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      f.respuestasRpc['mis_avisos'] = <Object?>[
        fila('a-1', 'Carla Mora se unió a Prueba'),
        fila('a-2', 'Otro aviso de otro san', datos: <String, Object?>{'san_id': 's-99'}),
      ];
      ajustar?.call(f);
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/avisos');
      return f;
    }

    testWidgets('enseña la línea de ayuda y «Borrar los avisos»', (WidgetTester tester) async {
      await conDos(tester);
      expect(find.text('Lo pendiente se queda hasta que lo hagas. Lo demás se quita al abrirlo; desliza a la izquierda para borrarlo.'),
          findsOneWidget);
      expect(find.text('Borrar los avisos'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('tocar un aviso sin destino lo quita de la lista', (WidgetTester tester) async {
      final ServidorFalso f = await conDos(tester);
      await tester.tap(find.text('Otro aviso de otro san'));
      await tester.pumpAndSettle();
      expect(find.text('Otro aviso de otro san'), findsNothing);
      expect(find.text('Carla Mora se unió a Prueba'), findsOneWidget);
      expect(datosDe(f, 'ocultar_aviso')['p_id'], 'a-2');
      await cerrar(tester);
    });

    testWidgets('tocar un aviso con destino lo abre y lo quita', (WidgetTester tester) async {
      final ServidorFalso f = await conDos(tester);
      await tester.tap(find.text('Carla Mora se unió a Prueba'));
      await tester.pumpAndSettle();
      expect(datosDe(f, 'ocultar_aviso')['p_id'], 'a-1');
      await cerrar(tester);
    });

    testWidgets('deslizar a la izquierda lo borra y sale «Aviso borrado»', (WidgetTester tester) async {
      final ServidorFalso f = await conDos(tester);
      await tester.drag(find.text('Carla Mora se unió a Prueba'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Carla Mora se unió a Prueba'), findsNothing);
      expect(find.text('Aviso borrado'), findsOneWidget);
      expect(datosDe(f, 'ocultar_aviso')['p_id'], 'a-1');
      await cerrar(tester);
    });

    testWidgets('«Borrar los avisos» pregunta y vacía la lista', (WidgetTester tester) async {
      final ServidorFalso f = await conDos(tester);
      await tester.tap(find.text('Borrar los avisos'));
      await tester.pumpAndSettle();
      expect(find.text('¿Borrar los avisos?'), findsOneWidget);
      expect(find.text('Los que tienen algo pendiente se quedan.'), findsNothing);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'ocultar_aviso'), 0);
      expect(find.text('Carla Mora se unió a Prueba'), findsOneWidget);
      await tester.tap(find.text('Borrar los avisos'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Borrar')));
      await tester.pumpAndSettle();
      expect(veces(f, 'ocultar_aviso'), 2);
      expect(find.text('Carla Mora se unió a Prueba'), findsNothing);
      expect(find.text('No tienes avisos.'), findsOneWidget);
      expect(find.text('Borrar los avisos'), findsNothing);
      await cerrar(tester);
    });

    Future<ServidorFalso> conPendiente(WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      ponerSanDeEjemplo(f);
      f.respuestasRpc['mis_avisos'] = <Object?>[
        <String, Object?>{...fila('a-1', 'Berta Luna te envió un pago', tipo: 'recordatorio', datos: <String, Object?>{'san_id': 's-99'}), 'pendiente': true},
        fila('a-2', 'Otro aviso de otro san', datos: <String, Object?>{'san_id': 's-99'}),
      ];
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester, '/avisos');
      return f;
    }

    testWidgets('lo pendiente lleva su etiqueta y un grupo aparte, y tocarlo no lo quita', (WidgetTester tester) async {
      final ServidorFalso f = await conPendiente(tester);
      expect(find.text('Pendiente (1)'), findsOneWidget);
      expect(find.text('Pendiente'), findsOneWidget);
      await tester.tap(find.text('Berta Luna te envió un pago'));
      await tester.pumpAndSettle();
      expect(veces(f, 'ocultar_aviso'), 0);
      await cerrar(tester);
    });

    testWidgets('deslizar lo pendiente es «Ignorar»: lo quita y dice que lo pendiente sigue en Inicio',
        (WidgetTester tester) async {
      final ServidorFalso f = await conPendiente(tester);
      await tester.drag(find.text('Berta Luna te envió un pago'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Aviso ignorado. Lo pendiente sigue en Inicio.'), findsOneWidget);
      expect(datosDe(f, 'ocultar_aviso')['p_id'], 'a-1');
      await cerrar(tester);
    });

    testWidgets('«Borrar los avisos» deja los pendientes y lo dice', (WidgetTester tester) async {
      final ServidorFalso f = await conPendiente(tester);
      await tester.tap(find.text('Borrar los avisos'));
      await tester.pumpAndSettle();
      expect(find.text('Los que tienen algo pendiente se quedan.'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Borrar')));
      await tester.pumpAndSettle();
      expect(veces(f, 'ocultar_aviso'), 1);
      expect(datosDe(f, 'ocultar_aviso')['p_id'], 'a-2');
      expect(find.text('Berta Luna te envió un pago'), findsOneWidget);
      expect(find.text('Borrar los avisos'), findsNothing);
      await cerrar(tester);
    });

    test('sin «pendiente» en la respuesta todos son informativos; la campanita cuenta pendientes y no leídos', () {
      final AvisoReal? a = AvisoReal.deFila(<String, Object?>{
        'id': 'a-1', 'tipo': 'se_unio', 'texto': 'Hola', 'datos': <String, Object?>{}, 'leida': true,
        'creada': '2026-12-06T14:00:00Z',
      });
      expect(a!.pendiente, isFalse);
      final AvisoReal? p = AvisoReal.deFila(<String, Object?>{
        'id': 'a-2', 'tipo': 'pago_enviado', 'texto': 'Pago', 'datos': <String, Object?>{}, 'leida': true,
        'creada': '2026-12-06T14:00:00Z', 'pendiente': true,
      });
      expect(p!.pendiente, isTrue);
      final AvisosReales r = AvisosReales()..lista = <AvisoReal>[a, p];
      expect(r.sinLeer, 1);
    });

    testWidgets('sin las funciones en el servidor la pantalla queda como antes', (WidgetTester tester) async {
      final ServidorFalso f = await conDos(tester, ajustar: (ServidorFalso f) {
        f.alLlamar = (String funcion, Map<String, Object?> datos) {
          if (funcion == 'ocultar_aviso' || funcion == 'ocultar_avisos') {
            throw ErrorDeServidor('Algo salió mal.', funcionNoExiste: true);
          }
        };
      });
      await tester.tap(find.text('Otro aviso de otro san'));
      await tester.pumpAndSettle();
      // Vuelve, y ya no hay deslizar, línea de ayuda ni «Borrar los avisos».
      expect(find.text('Otro aviso de otro san'), findsOneWidget);
      expect(find.byType(Dismissible), findsNothing);
      expect(find.text('Borrar los avisos'), findsNothing);
      expect(find.textContaining('Desliza a la izquierda'), findsNothing);
      expect(find.text('Algo salió mal.'), findsNothing);
      expect(veces(f, 'ocultar_aviso'), 1);
      await cerrar(tester);
    });

    testWidgets('si falla la red el aviso vuelve a la lista y sale el aviso de sin conexión',
        (WidgetTester tester) async {
      await conDos(tester, ajustar: (ServidorFalso f) {
        f.alLlamar = (String funcion, Map<String, Object?> datos) {
          if (funcion == 'ocultar_aviso') throw ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true);
        };
      });
      await tester.tap(find.text('Otro aviso de otro san'));
      await tester.pumpAndSettle();
      expect(find.text('Otro aviso de otro san'), findsOneWidget);
      expect(find.text('Sin conexión. Inténtalo otra vez.'), findsOneWidget);
      await cerrar(tester);
    });
  });
}

Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
    f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;
