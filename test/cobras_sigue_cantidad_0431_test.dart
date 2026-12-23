import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.43.1: en la invitación general de un san por números, «Cobras … una vez» sigue la cantidad elegida.
/// Datos inventados.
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

  /// Desplaza hasta [f]: hacia abajo con [paso] positivo, hacia arriba con negativo.
  Future<void> ver(WidgetTester tester, Finder f, {double paso = 200}) async {
    await tester.scrollUntilVisible(f, paso, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  Future<void> abrir(WidgetTester tester, {bool medios = false}) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'por_numeros',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 40,
        'numeros_por_fecha': 5,
        'tope_por_persona': 5,
        'organizadora': 'Berta Luna',
        'lugares_libres': 30,
        'medios': medios,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      }
    ];
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
  }

  Future<void> aceptar(WidgetTester tester) async {
    await tocar(tester, find.text('Aceptar invitación'));
    await tester.pump(const Duration(milliseconds: 700));
  }

  testWidgets('san por números: «Cobras» sigue la cantidad al subir y al bajar', (WidgetTester tester) async {
    await abrir(tester);
    await ver(tester, find.text('Cobras RD\$8,000 una vez'));
    expect(find.text('1 número × RD\$8,000'), findsOneWidget);

    await aceptar(tester);
    await tocar(tester, find.byTooltip('Uno más'));
    expect(find.text('2 números · Pagas RD\$2,000 cada quincena'), findsOneWidget);
    await ver(tester, find.text('Cobras RD\$16,000 una vez'));
    expect(find.text('2 números × RD\$8,000'), findsOneWidget);
    expect(find.text('Cobras RD\$8,000 una vez'), findsNothing);

    await ver(tester, find.byTooltip('Uno menos'), paso: -200);
    await tocar(tester, find.byTooltip('Uno menos'));
    await ver(tester, find.text('Cobras RD\$8,000 una vez'));
    expect(find.text('1 número × RD\$8,000'), findsOneWidget);
    expect(find.text('Cobras RD\$16,000 una vez'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('san por números con medios: con ½ número cobra la mitad', (WidgetTester tester) async {
    await abrir(tester, medios: true);
    await aceptar(tester);
    await tocar(tester, find.byTooltip('Uno menos'));
    expect(find.text('medio número · Pagas RD\$500 cada quincena'), findsOneWidget);
    await ver(tester, find.text('Cobras RD\$4,000 una vez'));
    expect(find.text('medio número × RD\$8,000'), findsOneWidget);
    await cerrar(tester);
  });
}
