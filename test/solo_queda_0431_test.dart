import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.43.1: la invitación entiende los textos nuevos de «Solo queda(n)…» que manda el servidor. Datos inventados.
void main() {
  Future<void> tocar(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// La invitación cree que hay sitio de sobra; pide [veces] pasos más y el servidor rechaza con [mensaje].
  Future<void> pedirYRechazar(WidgetTester tester, String mensaje, {int veces = 0, bool medios = false}) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'por_numeros',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'numeros_por_fecha': 3,
        'tope_por_persona': 3,
        'organizadora': 'Berta Luna',
        'lugares_libres': 3,
        'medios': medios,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      }
    ];
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'unirse_con_clave') throw ErrorDeServidor(mensaje);
    };
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Aceptar invitación'));
    await tester.pump(const Duration(milliseconds: 700));
    for (int i = 0; i < veces; i++) {
      await tocar(tester, find.byTooltip('Uno más'));
    }
    await tocar(tester, find.text('Sí, entrar'));
    expect(f.llamadas, contains('rpc:unirse_con_clave'));
  }

  testWidgets('«Solo queda 1 número» al pedir 2: ofrece tomar 1', (WidgetTester tester) async {
    await pedirYRechazar(tester, 'Solo queda 1 número', veces: 1);
    expect(find.text('Solo queda 1, ¿lo tomas?'), findsOneWidget);
    expect(find.text('Sí, lo tomo'), findsOneWidget);
    await tocar(tester, find.text('No'));
    await cerrar(tester);
  });

  testWidgets('«Solo queda ½ número» al pedir 1 (con medios): ofrece tomar ½', (WidgetTester tester) async {
    await pedirYRechazar(tester, 'Solo queda ½ número', medios: true);
    expect(find.text('Solo queda ½, ¿lo tomas?'), findsOneWidget);
    expect(find.text('Sí, lo tomo'), findsOneWidget);
    await tocar(tester, find.text('No'));
    await cerrar(tester);
  });

  testWidgets('«Solo quedan 2 números» al pedir 3: ofrece tomar 2', (WidgetTester tester) async {
    await pedirYRechazar(tester, 'Solo quedan 2 números', veces: 2);
    expect(find.text('Solo quedan 2, ¿los tomas?'), findsOneWidget);
    await tocar(tester, find.text('No'));
    await cerrar(tester);
  });

  testWidgets('«Ya no quedan números»: sin pregunta, el texto queda a la vista', (WidgetTester tester) async {
    await pedirYRechazar(tester, 'Ya no quedan números', veces: 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Ya no quedan números'), findsOneWidget);
    await cerrar(tester);
  });
}
