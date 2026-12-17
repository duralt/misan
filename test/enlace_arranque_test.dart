import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/arranque_real.dart';
import 'package:misan/pantallas/real/invitacion_real.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.20.7: el enlace de invitación abre la invitación también con la sesión ya abierta. Antes,
/// mientras la app conectaba, la pantalla de espera le informaba su ruta al navegador y el
/// enlace se perdía: la app abría en Inicio y había que escribir el código a mano.
void main() {
  Map<String, Object?> filaInvitacion() => <String, Object?>{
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

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  test('rutaDelEnlace: solo vale el enlace de invitación', () {
    expect(rutaDelEnlace('/u/ABCDEFGH'), '/u/ABCDEFGH');
    expect(rutaDelEnlace('/u/JRUE-PW3E-KFUF'), '/u/JRUE-PW3E-KFUF');
    expect(rutaDelEnlace('/u/'), isNull);
    expect(rutaDelEnlace('/'), isNull);
    expect(rutaDelEnlace(''), isNull);
    expect(rutaDelEnlace(null), isNull);
    expect(rutaDelEnlace('/inicio'), isNull);
    // Las pestañas principales se quedan donde estaban al recargar; lo demás abre como siempre.
    expect(rutaDelEnlace('/pagos'), '/pagos');
    expect(rutaDelEnlace('/pagar'), isNull);
  });

  testWidgets('con la sesión abierta, el enlace abre la invitación aunque la app tarde en conectar',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(ArranqueReal(
      iniciar: () => Future<void>.delayed(const Duration(milliseconds: 300)),
      app: MisanApp(rutaInicial: rutaDelEnlace('/u/ABCDEFGH')),
    ));
    await tester.pump();
    // Mientras conecta se ve la pantalla de espera, no la invitación.
    expect(find.byType(PantallaInvitacionReal), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    // Ya conectada: la invitación, no Inicio.
    expect(find.byType(PantallaInvitacionReal), findsOneWidget);
    expect(find.bySemanticsLabel('Hola, Ana'), findsNothing);
    expect(f.datosRpc.any(((String, Map<String, Object?>) d) => d.$1 == 'ver_invitacion'), isTrue);
    await cerrar(tester);
  });

  testWidgets('sin sesión, el enlace también abre la invitación tras conectar', (WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(ArranqueReal(
      iniciar: () => Future<void>.delayed(const Duration(milliseconds: 300)),
      app: MisanApp(rutaInicial: rutaDelEnlace('/u/ABCDEFGH')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaInvitacionReal), findsOneWidget);
    await cerrar(tester);
  });
}
