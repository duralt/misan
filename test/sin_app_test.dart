import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart' show RegistroPago, EstadoMovimiento;
import 'package:misan/main.dart';

/// 0.20.0 en la maqueta: personas «sin la app» (quien organiza las lleva y anota por ellas).
void main() {
  Future<void> abrir(WidgetTester tester, String ruta, {double alto = 3000}) async {
    tester.view.physicalSize = Size(390, alto);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  tearDown(() {
    estado.limpiarArmados();
    estado.ponerSinApp('contabilidad', GenteConta.lisbeth, false);
  });

  testWidgets('«Agregar persona» ofrece «Tiene la app» y «La llevo yo»; sin la app no pide teléfono',
      (WidgetTester tester) async {
    await abrir(tester, '/armar');
    await tocar(tester, find.text('Agregar persona').first);
    expect(find.text('Tiene la app'), findsOneWidget);
    expect(find.text('Le mandas el enlace y acepta'), findsOneWidget);
    expect(find.text('La llevo yo'), findsOneWidget);
    expect(find.text('No usa la app: tú anotas por esa persona'), findsOneWidget);
    await tester.tap(find.text('La llevo yo'));
    await tester.pumpAndSettle();
    expect(find.text('Opcional: con su celular le avisas por WhatsApp.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Fausto Prueba');
    await tester.pumpAndSettle();
    await tocar(tester, find.widgetWithText(FilledButton, 'Agregar'));
    final Armado a = estado.armadoDe('cooperativa')!;
    final PersonaArmada p = a.personas.firstWhere((PersonaArmada x) => x.nombre == 'Fausto Prueba');
    expect(p.sinApp, isTrue);
    expect(p.telefono, '');
    // Sin la app no cuenta como «falta el teléfono».
    expect(a.personas.where((PersonaArmada x) => x.telefono.trim().isEmpty && !x.sinApp).length, a.sinTelefono);
    expect(find.text('Sin la app · la llevas tú'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('quien organiza ve «Sin la app · la llevas tú», anota que pagó y sale «Anotado por…»',
      (WidgetTester tester) async {
    estado.ponerSinApp('contabilidad', GenteConta.lisbeth, true);
    await abrir(tester, '/san/contabilidad/miembros');
    expect(find.textContaining('Sin la app · la llevas tú'), findsOneWidget);
    await tocar(tester, find.text('Anotar que pagó'));
    expect(find.textContaining('¿Lisbeth O. ya te pagó RD\$'), findsOneWidget);
    await tocar(tester, find.text('Sí, ya me pagó'));
    expect(find.textContaining('Anotado por ${yo.corto}'), findsOneWidget);
    expect(find.text('Anotar que pagó'), findsNothing);
    await cerrar(tester);
  });

  test('el pago anotado guarda quién lo anotó en el libro', () {
    final RegistroPago r = RegistroPago(
      sanId: 's',
      entrega: 0,
      de: 'a',
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: DateTime(2026, 12, 3),
      anotadoPor: 'g-yo',
    );
    expect(r.aJson()['ap'], 'g-yo');
    expect(RegistroPago.deJson(r.aJson())!.anotadoPor, 'g-yo');
  });

  testWidgets('en el San familiar, Nena va sin la app y cobra por quien organiza', (WidgetTester tester) async {
    await abrir(tester, '/familiar');
    // El San familiar tiene animación continua: se avanza con pump, no con pumpAndSettle.
    await tester.tap(find.text('Miembros'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Sin la app · Cobra por ${familiar.organizadora.corto}'), findsOneWidget);
    await cerrar(tester);
  });
}
