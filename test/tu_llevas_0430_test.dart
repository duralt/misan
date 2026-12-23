import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/idioma.dart';
import 'package:misan/main.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.43.0: «Tú llevas N números» y la hoja «¿Cuántos números llevas tú?». Datos inventados.
void main() {
  /// El renglón de la fila: la cifra va pegada a la palabra de antes y el «·» a la primera mitad.
  String renglon(String pagas, String cobras) =>
      '${pagas.replaceAll(' RD\$', '\u00A0RD\$')}\u00A0· ${cobras.replaceAll(' RD\$', '\u00A0RD\$')}';

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  List<Map<String, Object?>> llamadas(ServidorFalso f) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == 'cambiar_mis_numeros') d.$2,
      ];

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// 30 números, 5 por fecha, RD$1,000 el número, mensual. Con [organizo], Ana (la sesión) organiza.
  ServidorFalso conSan(
      {bool organizo = true, num mios = 1, num ajenos = 0, String modalidad = 'por_numeros', String estado = 'formando'}) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        modalidad: modalidad,
        estado: estado,
        organizadoraId: organizo ? 'p-1' : 'p-2',
        medios: false,
        cupo: 30,
        numerosPorFecha: 5,
        tope: 5,
        primerPago: '2030-01-15'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', mios, rol: organizo ? 'organizadora' : 'miembro'),
      if (!organizo) filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1, rol: 'organizadora'),
      if (ajenos > 0) filaMiembro('m-3', 's-1', 'p-3', 'Carlos Ruiz', ajenos),
    ];
    return f;
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f) async {
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
  }

  Finder boton(IconData i) => find.widgetWithIcon(IconButton, i);

  testWidgets('quien organiza ve su fila en singular, con lo que paga y cobra', (WidgetTester tester) async {
    await abrir(tester, conSan());
    expect(find.text('Tú llevas 1 número'), findsOneWidget);
    expect(find.text(renglon('Pagas RD\$1,000 cada mes', 'cobras RD\$6,000')), findsOneWidget);
    expect(find.text('Cambiar'), findsOneWidget);
    // Lo que se lee (lector de pantalla y robots) lleva espacios normales.
    expect(find.bySemanticsLabel(RegExp('Pagas RD\\\$1,000 cada mes · cobras RD\\\$6,000')), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en francés solo la cifra va pegada: lo demás se parte por los espacios', (WidgetTester tester) async {
    fijarIdiomaParaPruebas(Idioma.fr,
        catalogo: (jsonDecode(File('assets/idiomas/fr.json').readAsStringSync()) as Map<String, dynamic>).cast<String, String>());
    addTearDown(() => fijarIdiomaParaPruebas(Idioma.es));
    await abrir(tester, conSan());
    expect(find.text('Vous payez\u00A0RD\$1,000 chaque mois\u00A0· vous recevez\u00A0RD\$6,000'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Vous payez RD\\\$1,000 chaque mois · vous recevez RD\\\$6,000')), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('un miembro la ve en plural', (WidgetTester tester) async {
    await abrir(tester, conSan(organizo: false, mios: 2));
    expect(find.text('Tú llevas 2 números'), findsOneWidget);
    expect(find.text(renglon('Pagas RD\$2,000 cada mes', 'cobras RD\$12,000')), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('no sale con la fecha puesta, en un san igual ni con el san andando', (WidgetTester tester) async {
    final ServidorFalso conFecha = conSan();
    conFecha.tablas['fechas'] = <Map<String, Object?>>[filaFecha('f-1', 's-1', 1, '2030-01-15')];
    conFecha.tablas['cobros'] = <Map<String, Object?>>[filaCobro('c-1', 'f-1', 'm-1', 1)];
    for (final ServidorFalso f in <ServidorFalso>[conFecha, conSan(modalidad: 'igual'), conSan(estado: 'activo')]) {
      await abrir(tester, f);
      expect(find.textContaining('Tú llevas'), findsNothing);
      await cerrar(tester);
    }
  });

  testWidgets('la hoja: límites del − y el +, y «Guardar» manda la cantidad final', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    await abrir(tester, f);
    await tocar(tester, find.text('Cambiar'));
    expect(find.text('¿Cuántos números llevas tú?'), findsOneWidget);
    expect(find.text('Puedes cambiarlo mientras no se haya hecho la rifa.'), findsOneWidget);
    expect(find.text('Pagas cada mes'), findsOneWidget);
    expect(find.text('Cobras una vez'), findsOneWidget);
    expect(find.text('Máximo 5 por persona · quedan 29 libres.'), findsOneWidget);
    expect(tester.widget<IconButton>(boton(Icons.remove_rounded)).onPressed, isNull);
    await tocar(tester, boton(Icons.add_rounded));
    await tocar(tester, boton(Icons.add_rounded));
    expect(find.text('RD\$3,000'), findsOneWidget);
    expect(find.text('RD\$18,000'), findsOneWidget);
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));
    expect(llamadas(f), <Map<String, Object?>>[
      <String, Object?>{'p_san': 's-1', 'p_numeros': 3},
    ]);
    expect(find.text('Listo: ahora llevas 3 números.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el + se apaga al llegar al máximo por persona', (WidgetTester tester) async {
    await abrir(tester, conSan(mios: 5));
    await tocar(tester, find.text('Cambiar'));
    expect(tester.widget<IconButton>(boton(Icons.add_rounded)).onPressed, isNull);
    expect(tester.widget<IconButton>(boton(Icons.remove_rounded)).onPressed, isNotNull);
    await cerrar(tester);
  });

  testWidgets('el + se apaga al acabarse lo que queda', (WidgetTester tester) async {
    await abrir(tester, conSan(ajenos: 28));
    await tocar(tester, find.text('Cambiar'));
    expect(find.text('Máximo 5 por persona · queda 1 libre.'), findsOneWidget);
    await tocar(tester, boton(Icons.add_rounded));
    expect(tester.widget<IconButton>(boton(Icons.add_rounded)).onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('el error del servidor se ve en la hoja, y «Cancelar» no llama', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'cambiar_mis_numeros') throw ErrorDeServidor('Con 2 el san ya no cuadra. Elige otra cantidad.');
    };
    await abrir(tester, f);
    await tocar(tester, find.text('Cambiar'));
    await tocar(tester, find.text('Cancelar'));
    expect(llamadas(f), isEmpty);
    await tocar(tester, find.text('Cambiar'));
    await tocar(tester, boton(Icons.add_rounded));
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));
    expect(find.text('Con 2 el san ya no cuadra. Elige otra cantidad.'), findsOneWidget);
    expect(find.text('¿Cuántos números llevas tú?'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin conexión: la hoja lo dice y los botones vuelven a servir', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'cambiar_mis_numeros') throw Exception('sin red');
    };
    await abrir(tester, f);
    await tocar(tester, find.text('Cambiar'));
    await tocar(tester, boton(Icons.add_rounded));
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));
    expect(find.text('No pudimos guardar. Revisa tu conexión e inténtalo de nuevo.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar')).onPressed, isNotNull);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Cancelar')).onPressed, isNotNull);
    await cerrar(tester);
  });

  testWidgets('si guardó pero volver a leer tarda, la hoja se cierra como guardada', (WidgetTester tester) async {
    final ServidorFalso f = conSan();
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'cambiar_mis_numeros') f.demora = const Duration(seconds: 25);
    };
    await abrir(tester, f);
    await tocar(tester, find.text('Cambiar'));
    await tocar(tester, boton(Icons.add_rounded));
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuántos números llevas tú?'), findsNothing);
    expect(find.text('Listo: ahora llevas 2 números.'), findsOneWidget);
    f.demora = null;
    await cerrar(tester);
  });
}
