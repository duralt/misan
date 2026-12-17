import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/widgets/piezas_telefono.dart' show CabeceraPestana;
import 'package:misan/main.dart';
import 'package:misan/version/aviso_version.dart' show ConBandaDeVersion;
import 'package:misan/widgets/franja_fallo.dart' show ConFranjaDeFallo, claveNavegador;
import 'package:misan/widgets/marco_escritorio.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// E1 · El marco de escritorio: riel a la izquierda desde 1024 px; por debajo, todo como hoy.
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  void ventana(WidgetTester tester, double ancho, double alto) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Finder enRiel(String texto) => find.descendant(of: find.byType(RielEscritorio), matching: find.text(texto));

  ServidorFalso conElena() {
    final ServidorFalso f = servidorConSesion(nombre: 'Elena', apellido: 'Marte');
    ponerSanDeEjemplo(f, nombre: 'San de la oficina');
    return f;
  }

  testWidgets('a 1280×800 hay riel con sus destinos y no hay barra de abajo', (WidgetTester tester) async {
    prepararReal(conElena());
    ventana(tester, 1280, 800);
    await abrir(tester);
    expect(find.byType(RielEscritorio), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    for (final String n in <String>['Inicio', 'Sanes', 'Pagos', 'Perfil', 'Nuevo san', 'Unirme con un código']) {
      expect(enRiel(n), findsOneWidget, reason: n);
    }
    expect(enRiel('Elena M.'), findsOneWidget);
    // El riel mide 248 y el área de trabajo dice su propio ancho, no el de la ventana.
    expect(tester.getSize(find.byType(RielEscritorio)).width, anchoRiel);
    final BuildContext dentro = tester.element(find.text('Hola, Elena'));
    expect(MediaQuery.sizeOf(dentro).width, lessThanOrEqualTo(1280 - anchoRiel));
    expect(esEscritorio(dentro), isTrue);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  for (final Size tam in const <Size>[Size(390, 844), Size(800, 900), Size(1023, 800)]) {
    testWidgets('a ${tam.width.toInt()}×${tam.height.toInt()} no hay riel: barra de abajo como hoy',
        (WidgetTester tester) async {
      prepararReal(conElena());
      ventana(tester, tam.width, tam.height);
      await abrir(tester);
      expect(find.byType(RielEscritorio), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      // En el teléfono (y hasta 1023 px) Inicio lleva la cabecera sobre el papel con «Hola,» y el nombre.
      expect(find.bySemanticsLabel('Hola, Elena'), findsOneWidget);
      expect(esEscritorio(tester.element(find.byType(CabeceraPestana))), isFalse);
      await cerrar(tester);
    });
  }

  testWidgets('navegar con el riel cambia de pestaña y vuelve desde un san', (WidgetTester tester) async {
    prepararReal(conElena());
    ventana(tester, 1280, 800);
    await abrir(tester);
    await tester.tap(enRiel('Pagos'));
    await tester.pumpAndSettle();
    expect(pestanaPrincipal.value, 2);
    expect(find.text('Tus cuotas y lo que falta confirmar'), findsOneWidget);
    // Un san abierto encima: «Inicio» en el riel vuelve a la principal, en su pestaña.
    claveNavegador.currentState!.pushNamed('/san/s-1');
    await tester.pumpAndSettle();
    expect(rutaVisible.value, '/san/s-1');
    await tester.tap(enRiel('Inicio'));
    await tester.pumpAndSettle();
    expect(pestanaPrincipal.value, 0);
    expect(<String>['/inicio', '/sanes', '/pagos', '/perfil'], contains(rutaVisible.value));
    // La persona abre Perfil.
    await tester.tap(enRiel('Elena M.'));
    await tester.pumpAndSettle();
    expect(pestanaPrincipal.value, 3);
    expect(tester.takeException(), isNull);
    await cerrar(tester);
  });

  testWidgets('«Nuevo san» y «Unirme con un código» del riel abren lo suyo', (WidgetTester tester) async {
    prepararReal(conElena());
    ventana(tester, 1280, 800);
    await abrir(tester);
    await tester.tap(enRiel('Unirme con un código'));
    await tester.pumpAndSettle();
    expect(rutaVisible.value, '/unirme');
    await cerrar(tester);
  });

  testWidgets('sin sesión no hay riel aunque la ventana sea ancha', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    ventana(tester, 1280, 800);
    await abrir(tester);
    expect(rutaVisible.value, '/entrar');
    expect(find.byType(RielEscritorio), findsNothing);
    await cerrar(tester);
  });

  testWidgets('el riel es navegación con rótulos', (WidgetTester tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    prepararReal(conElena());
    ventana(tester, 1280, 800);
    await abrir(tester);
    expect(tester.getSemantics(enRiel('Inicio')), containsSemantics(isButton: true, isSelected: true));
    expect(tester.getSemantics(enRiel('Pagos')), containsSemantics(isButton: true, isSelected: false));
    h.dispose();
    await cerrar(tester);
  });

  testWidgets('cruzar 1024 px (900 → 1100 → 900) no desmonta nada: misma ruta, mismo texto, mismos elementos',
      (WidgetTester tester) async {
    prepararReal(conElena());
    ventana(tester, 900, 800);
    await abrir(tester);
    claveNavegador.currentState!.pushNamed('/unirme');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'K7Q2-PR');
    await tester.pump();
    final String texto = tester.widget<TextField>(find.byType(TextField).first).controller!.text;
    expect(texto, isNotEmpty);
    final Element banda = tester.element(find.byType(ConBandaDeVersion));
    final Element franja = tester.element(find.byType(ConFranjaDeFallo));
    final NavigatorState nav = claveNavegador.currentState!;
    final State<StatefulWidget> campo = tester.state(find.byType(EditableText).first);
    for (final double ancho in <double>[1100, 900]) {
      ventana(tester, ancho, 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$ancho');
      expect(rutaVisible.value, '/unirme', reason: '$ancho');
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, texto, reason: '$ancho');
      expect(identical(tester.element(find.byType(ConBandaDeVersion)), banda), isTrue, reason: 'banda a $ancho');
      expect(identical(tester.element(find.byType(ConFranjaDeFallo)), franja), isTrue, reason: 'franja a $ancho');
      expect(identical(claveNavegador.currentState, nav), isTrue, reason: 'navegador a $ancho');
      expect(identical(tester.state(find.byType(EditableText).first), campo), isTrue, reason: 'campo a $ancho');
    }
    await cerrar(tester);
  });
}
