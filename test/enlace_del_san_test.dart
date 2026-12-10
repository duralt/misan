import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/real/sesion_real.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.20.5: el enlace del san como camino principal para invitar (modo real, servidor falso).
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

  List<String> portapapeles(WidgetTester tester) {
    final List<String> copiado = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      if (c.method == 'Clipboard.setData') copiado.add((c.arguments as Map<Object?, Object?>)['text']! as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return copiado;
  }

  Map<String, Object?> invitacion({
    String modalidad = 'igual',
    bool medios = false,
    num libres = 3,
    num? tope,
  }) =>
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': modalidad,
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta L.',
        'lugares_libres': libres,
        'medios': medios,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
        'entran_solos': true,
        'tope_por_persona': tope,
        'numeros_por_fecha': 2,
        'personal': false,
      };

  setUp(() => usarAlmacenDeInvitacion(AlmacenEnMemoria()));
  tearDown(() => usarAlmacenDeInvitacion(const AlmacenNulo()));

  testWidgets('«Copiar el mensaje» con la entrada apagada la enciende una vez y copia el enlace del san',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', estado: 'formando');
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    prepararReal(f);
    final List<String> copiado = portapapeles(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    expect(find.text('Mándalo a quien quieras invitar. Con él entra sola al san.'), findsOneWidget);
    await tester.tap(find.text('Copiar el mensaje'));
    await tester.pumpAndSettle();
    // Esperar al servidor gasta el toque (Safari bloquea copiar después): se enciende y se copia con otro toque.
    expect(copiado, isEmpty);
    expect(find.text('Listo: la entrada con el enlace está encendida. Toca otra vez.'), findsOneWidget);
    await tester.tap(find.text('Copiar el mensaje'));
    await tester.pumpAndSettle();
    expect(veces(f, 'cambiar_entran_solos'), 1);
    expect(datosDe(f, 'cambiar_entran_solos'), <String, Object?>{'p_san': 's-1', 'p_si': true});
    expect(copiado.length, 1);
    expect(copiado.single, contains('te invita a su san'));
    expect(copiado.single, endsWith('Entra aquí para ver los detalles y aceptar: https://duralt.github.io/misan/beta/#/u/ABCDEFGH'));
    await cerrar(tester);
  });

  testWidgets('sin sesión: portada → aceptar → entrar → «Tus datos» → vuelve → confirmar → unirse_con_clave(1)',
      (WidgetTester tester) async {
    const String correo = 'nueva@ejemplo.com';
    final ServidorFalso f = ServidorFalso();
    f.tablas['personas']!.add(<String, Object?>{
      'id': 'persona-${correo.hashCode.abs()}',
      'nombre': '',
      'apellido': '',
      'foto_path': null,
      'encontrable': true,
    });
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion()];
    prepararReal(f);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Berta L. te invitó a formar parte de un san'), findsOneWidget);
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), correo);
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa');
    await tester.enterText(find.widgetWithText(TextField, 'Apellido'), 'Mora');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    // De vuelta sola en la invitación.
    expect(find.text('Berta L. te invitó a formar parte de un san'), findsOneWidget);
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Berta L. te invitó al san San del colmado. ¿Estás de acuerdo?'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'unirse_con_clave'), 1);
    expect(datosDe(f, 'unirse_con_clave'), <String, Object?>{'p_clave': 'ABCD-EFGH', 'p_numeros': 1});
    // Entró: ya no queda pendiente.
    expect(invitacionGuardada, isNull);
    await cerrar(tester);
  });

  testWidgets('por números con medios y tope 2: de ½ a 2 y se manda lo elegido', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion(modalidad: 'por_numeros', medios: true, libres: 5, tope: 2)];
    prepararReal(f);
    await abrir(tester, '/u/ABCDEFGH');
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    final Finder menos = find.byTooltip('Uno menos');
    final Finder mas = find.byTooltip('Uno más');
    await tester.tap(menos);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove_rounded)).onPressed, isNull);
    for (int i = 0; i < 6; i++) {
      await tester.tap(mas, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_rounded)).onPressed, isNull);
    expect(find.textContaining('2 números · Pagas RD\$2,000 cada quincena'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'unirse_con_clave'), <String, Object?>{'p_clave': 'ABCD-EFGH', 'p_numeros': 2});
    await cerrar(tester);
  });

  testWidgets('«Tienes una invitación pendiente» sale en Inicio y se descarta', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion()];
    guardarInvitacion('ABCDEFGH');
    prepararReal(f);
    await abrir(tester);
    expect(find.text('Tienes una invitación pendiente'), findsOneWidget);
    expect(find.text('Berta L. te invitó al san San del colmado'), findsOneWidget);
    expect(find.text('Ver invitación'), findsOneWidget);
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Tienes una invitación pendiente'), findsNothing);
    expect(invitacionGuardada, isNull);
    await cerrar(tester);
  });

  testWidgets('san completo: lo dice y no hay botón para aceptar', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacion(libres: 0)];
    prepararReal(f);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Este san ya tiene sus 6 personas. Pídele a Berta L. que te avise si se abre un lugar.'), findsOneWidget);
    expect(find.text('Volver a Inicio'), findsOneWidget);
    expect(find.text('Ahora no'), findsNothing);
    expect(find.text('Aceptar invitación'), findsNothing);
    expect(find.text('Sí, entrar'), findsNothing);
    await cerrar(tester);
  });
}
