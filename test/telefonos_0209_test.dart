import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/celular_propio.dart';
import 'package:misan/real/conectado.dart' show textoProximaEntrega;
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.20.9: teléfonos no repetidos, «Guardar» y flecha en la hoja de la persona, celular en Perfil
/// y el san en formación con menos gente que el cupo.
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    tester.view.physicalSize = const Size(390, 7000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  Finder campoDe(String etiqueta) => find.widgetWithText(TextField, etiqueta);

  group('telefonoRepetido', () {
    final Armado a = armadoCooperativa();
    // p19 es Marisol Cabrera (+1 809 555 0101); p27 es Domingo Báez, sin teléfono.
    test('el mismo número con otro formato es el mismo', () {
      expect(telefonoRepetido(a, 'p27', '809-555-0101'), 'Marisol Cabrera');
      expect(telefonoRepetido(a, 'p27', '+1 809 555 0101'), 'Marisol Cabrera');
      expect(telefonoRepetido(a, 'p27', '+18095550101'), 'Marisol Cabrera');
    });

    test('un número que nadie tiene no está repetido', () {
      expect(telefonoRepetido(a, 'p27', '809-555-0191'), isNull);
    });

    test('la misma persona no cuenta contra sí misma', () {
      expect(telefonoRepetido(a, 'p19', '809-555-0101'), isNull);
    });

    test('vacío o ilegible no está repetido', () {
      expect(telefonoRepetido(a, 'p27', ''), isNull);
      expect(telefonoRepetido(a, 'p27', 'abc'), isNull);
    });
  });

  group('hoja de la persona (maqueta)', () {
    testWidgets('un número repetido no se aplica, «Guardar» no cierra y con uno bueno sí cierra',
        (WidgetTester tester) async {
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Domingo Báez'));
      await tester.enterText(campoDe('Teléfono'), '809-555-0101');
      await tester.pump();
      expect(find.text('Ese número ya lo tiene Marisol Cabrera en este san.'), findsOneWidget);
      await tocar(tester, find.text('Guardar'));
      // Sigue abierta, con el error a la vista.
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Ese número ya lo tiene Marisol Cabrera en este san.'), findsOneWidget);
      await tester.enterText(campoDe('Teléfono'), '809-555-0191');
      await tester.pump();
      await tocar(tester, find.text('Guardar'));
      expect(find.byType(BottomSheet), findsNothing);
      // Quedó guardado: al abrir otra vez la hoja está el número bueno.
      await tocar(tester, find.text('Domingo Báez'));
      expect(tester.widget<TextField>(campoDe('Teléfono')).controller!.text, contains('555'));
      expect(tester.widget<TextField>(campoDe('Teléfono')).controller!.text, contains('0191'));
      await cerrar(tester);
    });

    testWidgets('con el repetido sin corregir, el armado sigue sin su teléfono', (WidgetTester tester) async {
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Domingo Báez'));
      final String antes = tester.widget<TextField>(campoDe('Teléfono')).controller!.text;
      await tester.enterText(campoDe('Teléfono'), '809-555-0101');
      await tester.pump();
      await tocar(tester, find.descendant(of: find.byType(BottomSheet), matching: find.byTooltip('Volver')));
      expect(find.byType(BottomSheet), findsNothing);
      // El número repetido no se aplicó: al abrir otra vez, Domingo sigue como estaba.
      await tocar(tester, find.text('Domingo Báez'));
      expect(tester.widget<TextField>(campoDe('Teléfono')).controller!.text, antes);
      await cerrar(tester);
    });

    testWidgets('la flecha «Volver» cierra la hoja', (WidgetTester tester) async {
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Domingo Báez'));
      expect(find.byType(BottomSheet), findsOneWidget);
      await tocar(tester, find.descendant(of: find.byType(BottomSheet), matching: find.byTooltip('Volver')));
      expect(find.byType(BottomSheet), findsNothing);
      await cerrar(tester);
    });

    testWidgets('agregar a alguien con un número repetido no deja', (WidgetTester tester) async {
      await abrir(tester, '/armar');
      await tocar(tester, find.text('Agregar persona'));
      await tester.enterText(campoDe('Nombre'), 'Hansel Soto');
      await tester.enterText(campoDe('Teléfono'), '809-555-0101');
      await tester.pump();
      expect(find.text('Ese número ya lo tiene Marisol Cabrera en este san.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Agregar')).onPressed, isNull);
      await cerrar(tester);
    });
  });

  /// Un san de 3 en formación con solo 2 personas (quien organiza, que es la persona de la sesión,
  /// y un invitado sin cuenta).
  ServidorFalso sanDeTresConDos() {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        id: 's-1', nombre: 'San de prueba', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null,
        medios: false, estado: 'formando', organizadoraId: 'p-1'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-2', 's-1', null, 'Carlos Ruiz', 1, estado: 'invitado'),
    ];
    return f;
  }

  group('san en formación con menos gente que el cupo', () {
    testWidgets('«Sortear» y «Empezar» apagados con el porqué, «3 fechas» y «Dejarlo en 2»',
        (WidgetTester tester) async {
      final ServidorFalso f = sanDeTresConDos();
      prepararReal(f);
      await abrir(tester, '/san/s-1');
      // 0.37.0 (teléfono): lo dice el bloque de arriba; abajo no se repite y va en el tooltip de «Empezar el san».
      expect(find.text('Para empezar falta 1 persona'), findsOneWidget);
      expect(find.text('Falta 1 persona: hay 2 y el san es de 3.'), findsNothing);
      expect(find.byTooltip('Falta 1 persona: hay 2 y el san es de 3.'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Sortear')).onPressed, isNull);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Empezar el san')).onPressed, isNull);
      expect(find.bySemanticsLabel(RegExp(r'· 3 turnos')), findsOneWidget);
      expect(find.text('3 turnos'), findsOneWidget);
      expect(find.text('Faltan miembros: hay 2 y el cupo es 3'), findsNothing);
      await tocar(tester, find.text('Dejarlo en 2'));
      expect(find.text('¿Dejar el san en 2 participantes?'), findsOneWidget);
      expect(find.text('Tendrá 2 fechas.'), findsOneWidget);
      await tocar(tester, find.text('Dejarlo'));
      expect(veces(f, 'cambiar_cupo'), 1);
      expect(datosDe(f, 'cambiar_cupo'), <String, Object?>{'p_san': 's-1', 'p_cupo': 2});
      await cerrar(tester);
    });

    testWidgets('en su hoja, quien organiza no tiene campo de teléfono', (WidgetTester tester) async {
      final ServidorFalso f = sanDeTresConDos();
      prepararReal(f);
      await abrir(tester, '/san/s-1');
      await tocar(tester, find.text('Personas y fechas'));
      // Quien organiza lleva la marca «Tú» junto al nombre.
      await tocar(tester, find.textContaining('Ana Pérez'));
      expect(find.text('Tu celular se pone en Perfil.'), findsOneWidget);
      expect(campoDe('Teléfono'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('mi propio celular no se le puede poner a otra persona', (WidgetTester tester) async {
      final ServidorFalso f = sanDeTresConDos();
      prepararReal(f);
      celularPropio.telefono = '+18095550150';
      await abrir(tester, '/san/s-1');
      await tocar(tester, find.text('Personas y fechas'));
      await tocar(tester, find.text('Carlos Ruiz'));
      await tester.enterText(campoDe('Teléfono'), '809-555-0150');
      await tester.pump();
      expect(find.text('Ese es tu propio número.'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('celular en Perfil', () {
    testWidgets('sin celular dice «Agregar tu celular»; guardar llama una vez y Perfil lo enseña',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['guardar_mi_telefono'] = '+18095550150';
      prepararReal(f);
      await abrir(tester, '/perfil');
      expect(find.text('Agregar tu celular'), findsOneWidget);
      await tocar(tester, find.text('Agregar tu celular'));
      expect(find.text('Tu celular'), findsOneWidget);
      expect(find.text('Pon tu número personal de celular, el que usas con WhatsApp; no el de la casa ni el del trabajo. Con él te encuentran quienes te invitan. Más adelante lo validaremos por WhatsApp.'),
          findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar')).onPressed, isNull);
      await tester.enterText(campoDe('Tu celular personal'), '809-555-0150');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'guardar_mi_telefono'), 1);
      expect(datosDe(f, 'guardar_mi_telefono'), <String, Object?>{'p_telefono': '+18095550150'});
      expect(find.text('Celular guardado.'), findsOneWidget);
      expect(find.text('+1 (809) 555-0150'), findsOneWidget);
      expect(find.text('Sin validar todavía'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el error del servidor se ve bajo el campo', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.alLlamar = (String funcion, Map<String, Object?> d) {
        if (funcion == 'guardar_mi_telefono') throw ErrorDeServidor('Ese número ya está en otra cuenta.');
      };
      prepararReal(f);
      await abrir(tester, '/perfil/celular');
      await tester.enterText(campoDe('Tu celular personal'), '809-555-0150');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Ese número ya está en otra cuenta.'), findsOneWidget);
      expect(find.text('Tu celular'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('si el servidor aún no tiene las funciones: «Esto llega en la próxima entrega»',
        (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.alLlamar = (String funcion, Map<String, Object?> d) {
        if (funcion == 'mi_celular' || funcion == 'guardar_mi_telefono') {
          throw ErrorDeServidor('Algo salió mal.', funcionNoExiste: true);
        }
      };
      prepararReal(f);
      await abrir(tester, '/perfil');
      expect(find.text(textoProximaEntrega), findsOneWidget);
      expect(find.text('Agregar tu celular'), findsNothing);
      await cerrar(tester);
    });
  });
}
