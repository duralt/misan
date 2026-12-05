import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/servidor/modo.dart';
import 'package:misan/servidor/servidor.dart';

import 'servidor_falso.dart';

void main() {
  test('sin --dart-define, la app está en modo maqueta', () {
    expect(modoReal, isFalse);
  });

  testWidgets('en modo maqueta la app arranca en la ruta de siempre', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  test('ServidorFalso: código bueno abre sesión y código malo falla', () async {
    final ServidorFalso f = ServidorFalso();
    await f.pedirCodigo('ana@ejemplo.com');
    await expectLater(f.entrarConCodigo('ana@ejemplo.com', '000000'), throwsA(isA<ErrorDeServidor>()));
    final SesionReal s = await f.entrarConCodigo('ana@ejemplo.com', '123456');
    expect(f.sesion?.correo, 'ana@ejemplo.com');
    expect(s.correo, 'ana@ejemplo.com');
    f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    await expectLater(f.salir(), throwsA(isA<ErrorDeServidor>()));
    await f.salir();
    expect(f.sesion, isNull);
    expect(f.llamadas.first, 'pedirCodigo:ana@ejemplo.com');
  });

  test('ServidorFalso.cambiar: solo personas y con iguales, si no ArgumentError', () async {
    final ServidorFalso f = ServidorFalso();
    await expectLater(f.cambiar('sanes', <String, Object?>{'a': 1}, iguales: <String, Object?>{'id': '1'}),
        throwsArgumentError);
    await expectLater(f.cambiar('personas', <String, Object?>{'a': 1}, iguales: <String, Object?>{}),
        throwsArgumentError);
    expect(f.llamadas, isEmpty);
  });
}
