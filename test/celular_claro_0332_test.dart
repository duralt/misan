import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/real/persona_real.dart';
import 'package:misan/real/sanes_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.33.2: la hoja del celular obligatorio dice de quién es el número.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Map<String, Object?> invitacionGeneral() => <String, Object?>{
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

  Future<void> abrirHoja(WidgetTester tester, {required String? nombre}) async {
    telefonoReal(tester);
    // 0.35.3: la invitación lee los sanes de la cuenta al abrir; la cuenta del servidor falso lleva el mismo nombre.
    final ServidorFalso f = nombre == null
        ? servidorConSesion(nombre: '', apellido: '')
        : servidorConSesion(nombre: nombre.split(' ').first, apellido: nombre.split(' ').skip(1).join(' '));
    f.respuestasRpc['mi_celular'] = <Object?>[];
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionGeneral()];
    prepararReal(f);
    if (nombre != null) {
      sanesReales.persona = PersonaReal(
          id: 'p-1', nombre: nombre.split(' ').first, apellido: nombre.split(' ').skip(1).join(' '), fotoPath: null, encontrable: true);
    }
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Antes de seguir, tu celular'), findsOneWidget);
  }

  testWidgets('con nombre de la cuenta: dice de quién queda el celular', (WidgetTester tester) async {
    await abrirHoja(tester, nombre: 'Carla Mena');
    expect(
        find.text('Es obligatorio: el que usas con WhatsApp. Queda guardado como el celular de tu cuenta (Carla Mena). '
            'No pongas el de otra persona.'),
        findsOneWidget);
    expect(find.text('Guardar y seguir'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin nombre de la cuenta: la misma frase sin paréntesis', (WidgetTester tester) async {
    await abrirHoja(tester, nombre: null);
    expect(
        find.text('Es obligatorio: el que usas con WhatsApp. Queda guardado como el celular de tu cuenta. '
            'No pongas el de otra persona.'),
        findsOneWidget);
    await cerrar(tester);
  });
}
