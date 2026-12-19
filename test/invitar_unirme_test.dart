import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/sesion_real.dart';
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

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  /// Anota lo que la app copia al portapapeles.
  List<String> portapapeles(WidgetTester tester) {
    final List<String> copiado = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      if (c.method == 'Clipboard.setData') copiado.add((c.arguments as Map<Object?, Object?>)['text']! as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return copiado;
  }

  const String codigoPersonal = 'aB3-dE5_gH7jK9mN';

  Map<String, Object?> filaInv({bool personal = false, bool? entranSolos = true}) => <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'igual',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta L.',
        'lugares_libres': 3,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
        'entran_solos': entranSolos,
        'para_nombre': personal ? 'Elsa Mora' : null,
        'numeros': personal ? 1 : null,
        'personal': personal,
      };

  /// Un san que se está armando y organiza la persona de la sesión (Ana).
  ServidorFalso conSanQueOrganizo() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', estado: 'formando');
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 1, estado: 'invitado'),
    ];
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-3', 'nombre': 'Carlos Ruiz', 'numeros': 1, 'codigo': codigoPersonal},
    ];
    return f;
  }

  test('lo que se pega en «Unirme con un código»', () {
    expect(codigoDeTexto('https://duralt.github.io/misan/beta/#/u/ABCDEFGH'), 'ABCDEFGH');
    expect(codigoDeTexto('  https://duralt.github.io/misan/beta/#/u/ABCDEFGH/  '), 'ABCDEFGH');
    expect(codigoDeTexto('https://duralt.github.io/misan/beta/#/u/$codigoPersonal'), codigoPersonal);
    expect(codigoDeTexto('abcd-efgh'), 'ABCDEFGH');
    expect(codigoDeTexto('abcd efgh ijkl'), 'ABCDEFGHIJKL');
    expect(codigoDeTexto(codigoPersonal), codigoPersonal);
    expect(codigoDeTexto('   '), isNull);
    expect(claveNormal('abcdefghijkl'), 'ABCD-EFGH-IJKL');
  });

  testWidgets('el interruptor llama una vez a cambiar_entran_solos y cambia lo que se ofrece',
      (WidgetTester tester) async {
    final ServidorFalso f = conSanQueOrganizo();
    prepararReal(f);
    telefonoReal(tester);
    final List<String> copiado = portapapeles(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    // El enlace del san va primero y siempre se ve, aunque la entrada esté apagada.
    expect(find.text('Enlace del san'), findsOneWidget);
    expect(find.text('Personas que agregaste tú'), findsOneWidget);
    expect(find.text('Apagado: solo entra quien tú agregues.'), findsOneWidget);
    expect(find.text('Copiar código'), findsOneWidget);
    expect(find.text('Copiar el mensaje'), findsOneWidget);
    expect(find.text('ABCD-EFGH'), findsOneWidget);
    expect(find.text('Copiar su mensaje'), findsOneWidget);
    expect(find.text('Copiar su código'), findsOneWidget);
    // Encendido.
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(veces(f, 'cambiar_entran_solos'), 1);
    expect(datosDe(f, 'cambiar_entran_solos'), <String, Object?>{'p_san': 's-1', 'p_si': true});
    expect(find.text('Encendido: quien tenga el enlace entra, hasta llenar el cupo.'), findsOneWidget);
    await tester.tap(find.text('Copiar el mensaje'));
    await tester.pumpAndSettle();
    // Ya estaba encendida: no se vuelve a llamar.
    expect(veces(f, 'cambiar_entran_solos'), 1);
    expect(copiado.last, contains('te invita a su san'));
    expect(copiado.last, endsWith('Entra aquí para ver los detalles y aceptar: https://duralt.github.io/misan/beta/#/u/ABCDEFGH'));
    await cerrar(tester);
  });

  testWidgets('con el san cerrado no se copia el enlace general; el código personal sí sale',
      (WidgetTester tester) async {
    final ServidorFalso f = conSanQueOrganizo();
    prepararReal(f);
    telefonoReal(tester);
    final List<String> copiado = portapapeles(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Copiar su código'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copiar su código'));
    await tester.pumpAndSettle();
    expect(copiado, <String>[codigoPersonal]);
    expect(copiado.any((String t) => t.contains('ABCDEFGH')), isFalse);
    await cerrar(tester);
  });

  testWidgets('si el servidor se niega, el interruptor se queda como estaba y se ve el mensaje',
      (WidgetTester tester) async {
    final ServidorFalso f = conSanQueOrganizo();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    f.fallarCon(ErrorDeServidor('No se pudo cambiar la entrada del san.'));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cambiar la entrada del san.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.text('Apagado: solo entra quien tú agregues.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('/u/<clave general> de un san cerrado: título claro y ningún botón de unirse',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInv(entranSolos: false)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Este san es por invitación'), findsOneWidget);
    expect(
        find.text('Pídele a Berta L. tu enlace personal o que encienda la entrada con el código del san.'),
        findsOneWidget);
    expect(find.text('Unirme'), findsNothing);
    expect(find.text('Aceptar invitación'), findsNothing);
    expect(find.text('Aceptar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('/u/<clave general> de un san abierto ofrece «Aceptar invitación»', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInv(entranSolos: true)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Este san es por invitación'), findsNothing);
    expect(find.text('Aceptar invitación'), findsOneWidget);
    await cerrar(tester);
  });

  for (final (String, String, bool) caso in <(String, String, bool)>[
    ('un enlace completo', 'https://duralt.github.io/misan/beta/#/u/ABCDEFGH', false),
    ('el código con guiones y en minúsculas', 'abcd-efgh', false),
    ('un código personal tal cual', codigoPersonal, true),
  ]) {
    testWidgets('«Unirme con un código»: pegar ${caso.$1} abre la invitación correcta',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['ver_invitacion'] = <Object?>[filaInv(personal: caso.$3)];
      prepararReal(f);
      telefonoReal(tester);
      await abrir(tester);
      await tester.tap(find.text('Unirme con un código'));
      await tester.pumpAndSettle();
      expect(find.text('Buscar invitación'), findsOneWidget);
      await tester.enterText(find.byType(TextField), caso.$2);
      await tester.pump();
      await tester.tap(find.text('Buscar invitación'));
      await tester.pumpAndSettle();
      expect(datosDe(f, 'ver_invitacion'), <String, Object?>{'p_clave': caso.$3 ? codigoPersonal : 'ABCD-EFGH'});
      expect(find.text('San del colmado'), findsOneWidget);
      expect(find.text(caso.$3 ? 'Aceptar' : 'Aceptar invitación'), findsOneWidget);
      await cerrar(tester);
    });
  }

  testWidgets('«Unirme con un código»: un código que no existe da el mensaje de la invitación; vacío no busca',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/unirme');
    await tester.tap(find.text('Buscar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe las 8 letras y números del código.'), findsOneWidget);
    expect(veces(f, 'ver_invitacion'), 0);
    await tester.enterText(find.byType(TextField), 'zzzz9999');
    await tester.pump();
    await tester.tap(find.text('Buscar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Ese enlace o código no existe. Revisa que esté completo.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('cuenta nueva: entrar → «Tus datos» → vuelve a la invitación con sus botones',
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
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInv(personal: true)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigoPersonal');
    expect(find.text('Entrar para responder'), findsOneWidget);
    await tester.tap(find.text('Entrar para responder'));
    await tester.pumpAndSettle();
    expect(invitacionPendiente, codigoPersonal);
    await tester.enterText(find.byType(TextField), correo);
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    // Persona nueva: primero sus datos.
    expect(find.text('Tus datos'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa');
    await tester.enterText(find.widgetWithText(TextField, 'Apellido'), 'Mora');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    // De vuelta en la invitación, ya con sesión y con sus botones.
    expect(invitacionPendiente, isNull);
    expect(find.text('Elsa Mora, te invitaron a'), findsOneWidget);
    expect(find.text('Aceptar'), findsOneWidget);
    expect(find.text('No voy'), findsOneWidget);
    await cerrar(tester);
  });
}
