import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'nuevo_ayuda.dart';
import 'package:misan/calculadora.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/nuevo.dart';
import 'package:misan/real/sanes_reales.dart' show miembroReal;
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.23.0: calculadora del san (usa las mismas cuentas que un san de verdad). Siempre con Inicio debajo.
void main() {
  // Un viernes.
  final DateTime viernes = DateTime(2030, 3, 15);

  Future<ServidorFalso> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/calculadora', arguments: viernes);
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> escribir(WidgetTester tester, String numeros, String cuota) async {
    await tester.enterText(find.widgetWithText(TextField, '¿Cuántos números?'), numeros);
    await tester.enterText(find.widgetWithText(TextField, 'Cuota por número en RD\$'), cuota);
    await tester.pumpAndSettle();
  }

  /// El valor que está bajo un rótulo de resultado.
  String valorDe(WidgetTester tester, String rotulo) {
    final Finder col = find.ancestor(of: find.text(rotulo), matching: find.byType(Column)).first;
    return tester.widget<Text>(find.descendant(of: col, matching: find.byType(Text)).at(1)).data!;
  }

  /// El monto (a la derecha) del renglón de «Las cuentas al cobrar» con este rótulo.
  String montoDe(WidgetTester tester, String rotulo) {
    final Finder fila = find.ancestor(of: find.text(rotulo), matching: find.byType(Row)).first;
    return tester.widget<Text>(find.descendant(of: fila, matching: find.byType(Text)).at(1)).data!;
  }

  Future<void> ponerComision(WidgetTester tester, int pct) async {
    for (int i = 0; i < pct; i++) {
      await tester.tap(find.byTooltip('Más'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> compara(WidgetTester tester, int n, int cuota, Frecuencia fr, int pct, String etiquetaFr) async {
    await abrir(tester);
    await escribir(tester, '$n', '$cuota');
    await tester.tap(find.text(etiquetaFr));
    await tester.pumpAndSettle();
    await ponerComision(tester, pct);
    // Un san de verdad con esos datos: n personas con un número cada una.
    final San s = San(
      id: 'prueba',
      nombre: 'Prueba',
      rol: Rol.administras,
      cuota: cuota,
      frecuencia: fr.name,
      numeros: n,
      ganancia: 0,
      gananciaPct: pct,
      entrega: cuota * n,
      fechaCuota: '',
      proximo: 0,
      tuNumero: 0,
      administradora: yo.corto,
      gracia: 2,
      orden: OrdenSan.sorteo,
      ordenFecha: '',
      ordenPor: yo.corto,
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      modalidad: ModalidadSan.porNumeros,
      asignaNumeros: AsignaNumeros.organizadora,
      valorNumero: cuota,
      topeNumeros: 1,
      numerosPorFecha: 1,
      participaciones: <Participacion>[
        Participacion(yo, 1),
        for (int i = 1; i < n; i++) Participacion(miembroReal(id: 'p$i', nombre: 'Persona $i'), 1),
      ],
      calendario: calendarioDeCalculadora(fr, viernes),
      primerPago: viernes,
    );
    final int cobro = s.cobroDeUnidades(1);
    expect(montoDe(tester, 'En cada fecha se recoge'), pesos(cobro));
    // Las cuentas al cobrar: una sola cifra de lo que llega, con sus restas a la vista.
    expect(find.text('Las cuentas al cobrar'), findsOneWidget);
    expect(find.text('Quien cobra recibe'), findsNothing);
    expect(montoDe(tester, 'Tu turno'), pesos(cobro));
    expect(montoDe(tester, 'Menos tu cuota de esa fecha'), '− ${pesos(s.cuotaDeUnidades(1))}');
    expect(montoDe(tester, 'Cada persona aporta en total'), pesos(cobro));
    expect(find.text('$n cuotas de ${pesos(cuota)}'), findsOneWidget);
    if (pct == 0) {
      expect(find.text('Menos la comisión'), findsNothing);
      expect(find.textContaining('Quien organiza no cobra comisión'), findsNothing);
      expect(montoDe(tester, 'Te llegan'), pesos(cobro - s.cuotaDeUnidades(1)));
    } else {
      final int g = s.gananciaDe(cobro);
      expect(montoDe(tester, 'Menos la comisión'), '− ${pesos(g)}');
      expect(montoDe(tester, 'Te llegan'), pesos(cobro - s.cuotaDeUnidades(1) - g));
      expect(find.text('Quien organiza no cobra comisión en su propio turno: ${pesos(g)} × ${n - 1} = ${pesos(g * (n - 1))}.'),
          findsOneWidget);
    }
    final List<DateTime> fechas = s.fechasCobro;
    expect(valorDe(tester, 'Dura'),
        '${fechas.length} fechas: del ${fechaCorta(fechas.first)} ${fechas.first.year} al ${fechaCorta(fechas.last)} ${fechas.last.year}');
    await tester.ensureVisible(find.text('Ver todas').evaluate().isNotEmpty ? find.text('Ver todas') : find.text('Dura'));
    if (find.text('Ver todas').evaluate().isNotEmpty) {
      await tester.tap(find.text('Ver todas'));
      await tester.pumpAndSettle();
    }
    for (int i = 0; i < fechas.length; i++) {
      expect(find.text('Turno ${i + 1} · ${fechaCorta(fechas[i])} ${fechas[i].year}'), findsOneWidget);
    }
    await cerrar(tester);
  }

  testWidgets('10 × RD\$1,000 semanal, sin comisión: igual a un san de verdad', (tester) async {
    await compara(tester, 10, 1000, Frecuencia.semanal, 0, 'Semanal');
  });

  testWidgets('5 × RD\$500 mensual con 5 %: igual a un san de verdad', (tester) async {
    await compara(tester, 5, 500, Frecuencia.mensual, 5, 'Mensual');
  });

  testWidgets('12 × RD\$2,000 quincenal con 10 %: igual a un san de verdad', (tester) async {
    await compara(tester, 12, 2000, Frecuencia.quincenal, 10, 'Quincenal');
  });

  testWidgets('textos de los rótulos y la línea de quien cobra', (tester) async {
    await abrir(tester);
    expect(find.text('En cada fecha se recoge'), findsOneWidget);
    expect(find.text('Te llegan'), findsOneWidget);
    expect(find.text('Quien cobra recibe'), findsNothing);
    expect(find.text('Su propia cuota no se la paga a sí mismo.'), findsNothing);
    expect(find.text('Cada persona aporta en total'), findsOneWidget);
    expect(find.text('Dura'), findsOneWidget);
    expect(find.text('Calendario de cobros'), findsOneWidget);
    expect(find.text('Crear un san con estos datos'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('con más de 6 fechas se pliega y «Ver todas» las abre', (tester) async {
    await abrir(tester);
    expect(find.textContaining('Turno 6 ·'), findsOneWidget);
    expect(find.textContaining('Turno 7 ·'), findsNothing);
    await tester.ensureVisible(find.text('Ver todas'));
    await tester.tap(find.text('Ver todas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Turno 10 ·'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('límites: 1 número o 101 no calculan y dicen por qué', (tester) async {
    await abrir(tester);
    for (final String n in <String>['1', '101']) {
      await escribir(tester, n, '1000');
      expect(find.text('Pon entre 2 y 100 números.'), findsOneWidget);
      expect(find.text('En cada fecha se recoge'), findsNothing);
      expect(find.text('Crear un san con estos datos'), findsNothing);
    }
    await escribir(tester, '100', '1000');
    expect(find.text('En cada fecha se recoge'), findsOneWidget);
    await escribir(tester, '10', '0');
    expect(find.text('Pon la cuota por número, en pesos.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Crear un san con estos datos» abre Nuevo san con los valores (doble toque = una pantalla)',
      (tester) async {
    await abrir(tester);
    await escribir(tester, '8', '1500');
    await ponerComision(tester, 5);
    final Finder boton = find.widgetWithText(FilledButton, 'Crear un san con estos datos');
    await tester.ensureVisible(boton);
    final VoidCallback alTocar = tester.widget<FilledButton>(boton).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(find.byType(PantallaNuevoSan), findsOneWidget);
    expect(find.text('Nuevo san'), findsOneWidget);
    // Trae todo menos el nombre: pregunta solo eso y sigue al resumen.
    expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
    await escribirCampo(tester, 'Nombre del san', 'San de la calculadora');
    await seguirPregunta(tester);
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.text(pesos(1500)), findsWidgets);
    expect(find.textContaining('Cada turno cobra ${pesos(12000)}'), findsOneWidget);
    await cerrar(tester);
  });
}
