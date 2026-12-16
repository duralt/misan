import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/invitacion_real.dart' show nombresCoinciden;
import 'package:misan/real/persona_real.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.33.2: al aceptar una invitación personal a nombre de otra persona, se pregunta «¿Eres …?».
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  const String codigo = 'aB3-dE5_gH7jK9mN';

  Map<String, Object?> fila(String? para) => <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'por_numeros',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta Luna',
        'lugares_libres': 2,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
        'orden': 'sorteo_app',
        'dias': <int>[15, 30],
        'primera_fecha': '2030-01-15',
        'numeros_por_fecha': 2,
        'tope_por_persona': 2,
        'entran_solos': false,
        'para_nombre': para,
        'numeros': para == null ? null : 2,
        'personal': para != null,
      };

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Future<ServidorFalso> abrir(WidgetTester tester,
      {required String? para, String cuenta = 'Carla Mena', bool conCelular = true, bool precargada = true}) async {
    telefonoReal(tester);
    final ServidorFalso f = servidorConSesion(nombre: cuenta.split(' ').first, apellido: cuenta.split(' ').skip(1).join(' '));
    f.respuestasRpc['mi_celular'] = conCelular
        ? <Object?>[
            <String, Object?>{'telefono': '+18095550123', 'validado': false},
          ]
        : <Object?>[];
    f.respuestasRpc['ver_invitacion'] = <Object?>[fila(para)];
    prepararReal(f);
    if (cuenta.isNotEmpty && precargada) {
      sanesReales.persona = PersonaReal(
          id: 'p-1',
          nombre: cuenta.split(' ').first,
          apellido: cuenta.split(' ').skip(1).join(' '),
          fotoPath: null,
          encontrable: true);
    }
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/$codigo'));
    await tester.pumpAndSettle();
    return f;
  }

  test('nombresCoinciden: la primera palabra, sin mayúsculas, tildes ni signos', () {
    expect(nombresCoinciden('Pedro R.', 'Pedro Rosario'), isTrue);
    expect(nombresCoinciden('PEDRO', 'pedro rosario'), isTrue);
    expect(nombresCoinciden('José', 'Jose Pérez'), isTrue);
    expect(nombresCoinciden('  Ana-María  ', 'ana maría Soto'), isTrue);
    expect(nombresCoinciden('Pedro Rosario', 'Carla Mena'), isFalse);
    expect(nombresCoinciden('Pedro Rosario', 'Rosario Pedro'), isFalse);
    // Sin nombre de un lado o del otro: no se pregunta.
    expect(nombresCoinciden(null, 'Carla Mena'), isTrue);
    expect(nombresCoinciden('', 'Carla Mena'), isTrue);
    expect(nombresCoinciden('Pedro Rosario', null), isTrue);
    expect(nombresCoinciden('Pedro Rosario', '  '), isTrue);
    expect(nombresCoinciden('...', 'Carla Mena'), isTrue);
  });

  testWidgets('nombres distintos: sale «¿Eres Pedro Rosario?» y «No es mía» no acepta ni pide celular ni llama al servidor',
      (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario', conCelular: false);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eres Pedro Rosario?'), findsOneWidget);
    expect(
        find.text('Esta invitación es para Pedro Rosario y tú entraste como Carla Mena. '
            'Si no es tuya, no la aceptes: mándale el enlace a esa persona.'),
        findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'No es mía'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sí, soy yo'), findsOneWidget);
    final int antes = f.datosRpc.length;
    await tester.tap(find.text('No es mía'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eres Pedro Rosario?'), findsNothing);
    expect(find.text('Antes de seguir, tu celular'), findsNothing);
    expect(veces(f, 'aceptar_invitacion'), 0);
    expect(f.datosRpc.length, antes);
    // Sigue en la invitación y puede volver a intentar.
    expect(find.text('Aceptar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Sí, soy yo» sigue el flujo de hoy: acepta una sola vez', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario');
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eres Pedro Rosario?'), findsOneWidget);
    await tester.tap(find.text('Sí, soy yo'));
    await tester.tap(find.text('Sí, soy yo'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('¿Eres Pedro Rosario?'), findsNothing);
    expect(veces(f, 'aceptar_invitacion'), 1);
    await cerrar(tester);
  });

  testWidgets('«Sí, soy yo» sin celular guardado: sigue a la hoja del celular', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario', conCelular: false);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, soy yo'));
    await tester.pumpAndSettle();
    expect(find.text('Antes de seguir, tu celular'), findsOneWidget);
    expect(veces(f, 'aceptar_invitacion'), 0);
    await cerrar(tester);
  });

  testWidgets('doble toque en «Aceptar»: un solo diálogo', (WidgetTester tester) async {
    await abrir(tester, para: 'Pedro Rosario');
    await tester.tap(find.text('Aceptar'));
    await tester.tap(find.text('Aceptar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('¿Eres Pedro Rosario?'), findsOneWidget);
    await cerrar(tester);
  });

  for (final (String, String) par in const <(String, String)>[
    ('Pedro R.', 'Pedro Rosario'),
    ('PEDRO', 'pedro rosario'),
    ('José', 'Jose Pérez'),
  ]) {
    testWidgets('primer nombre igual («${par.$1}» y «${par.$2}»): no pregunta y acepta', (WidgetTester tester) async {
      final ServidorFalso f = await abrir(tester, para: par.$1, cuenta: par.$2);
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('¿Eres'), findsNothing);
      expect(veces(f, 'aceptar_invitacion'), 1);
      await cerrar(tester);
    });
  }

  testWidgets('la cuenta sin nombre cargado: no pregunta', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario', cuenta: '');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Eres'), findsNothing);
    expect(veces(f, 'aceptar_invitacion'), 1);
    await cerrar(tester);
  });

  testWidgets('«Invitación 3» (sin nombre de verdad): no pregunta', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Invitación 3');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Eres'), findsNothing);
    expect(veces(f, 'aceptar_invitacion'), 1);
    await cerrar(tester);
  });

  testWidgets('«No voy» no pregunta nada', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario');
    await tester.tap(find.text('No voy'));
    await tester.pumpAndSettle();
    // 0.35.4: «No voy» pide confirmar antes de llamar al servidor.
    await tester.tap(find.text('Sí, no voy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Eres'), findsNothing);
    expect(veces(f, 'rechazar_invitacion'), 1);
    await cerrar(tester);
  });

  testWidgets('el enlace general del san no pregunta', (WidgetTester tester) async {
    telefonoReal(tester);
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mi_celular'] = <Object?>[
      <String, Object?>{'telefono': '+18095550123', 'validado': false},
    ];
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{...fila(null), 'entran_solos': true},
    ];
    prepararReal(f);
    sanesReales.persona =
        const PersonaReal(id: 'p-1', nombre: 'Carla', apellido: 'Mena', fotoPath: null, encontrable: true);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Eres'), findsNothing);
    expect(find.text('Sí, entrar'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- 0.33.4: el enlace abierto en frío (la persona de la cuenta todavía no está cargada) ----------

  testWidgets('en frío, nombres distintos: «Aceptar» espera la carga y sale «¿Eres Pedro Rosario?»',
      (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario', precargada: false);
    expect(sanesReales.persona, isNull);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Aceptar'));
    await tester.tap(find.text('Aceptar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('¿Eres Pedro Rosario?'), findsOneWidget);
    expect(find.textContaining('tú entraste como Carla Mena'), findsOneWidget);
    expect(veces(f, 'aceptar_invitacion'), 0);
    expect(f.llamadas.where((String l) => l == 'leer:personas').length, 1);
    await cerrar(tester);
  });

  testWidgets('en frío, primer nombre igual: no pregunta y acepta una sola vez', (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Carla M.', precargada: false);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Eres'), findsNothing);
    expect(veces(f, 'aceptar_invitacion'), 1);
    await cerrar(tester);
  });

  testWidgets('en frío, la hoja del celular lleva el nombre recién cargado', (WidgetTester tester) async {
    await abrir(tester, para: 'Carla M.', precargada: false, conCelular: false);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('Antes de seguir, tu celular'), findsOneWidget);
    expect(find.textContaining('el celular de tu cuenta (Carla Mena). No pongas'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en frío, si la carga falla: se sigue sin preguntar y «Aceptar» no se bloquea',
      (WidgetTester tester) async {
    final ServidorFalso f = await abrir(tester, para: 'Pedro Rosario', precargada: false);
    f.fallarCon(ErrorDeServidor('No se pudo leer.'));
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Eres'), findsNothing);
    expect(veces(f, 'aceptar_invitacion'), 1);
    await cerrar(tester);
  });
}
