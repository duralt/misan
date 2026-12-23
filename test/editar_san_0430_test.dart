import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/avisos_real.dart';
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.43.0: «Editar el san» (⋮ de quien organiza, con el san en formación) y sus avisos. Datos inventados.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  List<Map<String, Object?>> llamadas(ServidorFalso f, String funcion) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == funcion) d.$2,
      ];

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// San por números en formación: 30 números, 5 por fecha (6 fechas), RD$1,000 el número, mensual el día 30.
  /// Organiza Ana (la sesión) con 1; con [otros], entran hasta 4 personas (llevan 3, 3, 3 y 2).
  ServidorFalso sanEditable({int otros = 0, String modalidad = 'por_numeros', Object? topePersonas}) {
    final ServidorFalso f = servidorConSesion();
    final bool numeros = modalidad == 'por_numeros';
    f.tablas['sanes']!.add(<String, Object?>{
      ...filaSan(
          nombre: 'San Enero',
          modalidad: modalidad,
          estado: 'formando',
          organizadoraId: 'p-1',
          medios: false,
          dias: <int>[30],
          cupo: numeros ? 30 : 10,
          numerosPorFecha: numeros ? 5 : 1,
          tope: numeros ? 5 : 1,
          primerPago: '2030-01-30'),
      'tope_personas': topePersonas,
      'pide_fecha': false,
    });
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      for (int i = 0; i < otros; i++)
        filaMiembro('m-${i + 2}', 's-1', 'p-${i + 2}', <String>['Berta Luna', 'Carlos Ruiz', 'Dora Sosa', 'Elías Mota'][i],
            numeros ? <int>[3, 3, 3, 2][i] : 1),
    ];
    return f;
  }

  Future<void> abrirSan(WidgetTester tester, ServidorFalso f) async {
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
  }

  Future<void> abrirEditar(WidgetTester tester, ServidorFalso f) async {
    await abrirSan(tester, f);
    await tocar(tester, find.byTooltip('Más opciones'));
    await tocar(tester, find.text('Editar el san'));
  }

  bool puedeGuardar(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar cambios')).onPressed != null;

  Future<void> cambiarCampo(WidgetTester tester, String fila, String valor) async {
    await tocar(tester, find.text(fila));
    await tester.enterText(find.byType(TextField), valor);
    await tester.pumpAndSettle();
  }

  Future<void> guardarYVolver(WidgetTester tester) => tocar(tester, find.text('Guardar y volver'));

  testWidgets('⋮: «Editar el san» reemplaza los tres «Cambiar…»', (WidgetTester tester) async {
    await abrirSan(tester, sanEditable());
    await tocar(tester, find.byTooltip('Más opciones'));
    expect(find.text('Editar el san'), findsOneWidget);
    for (final String t in <String>['Cambiar el nombre', 'Cambiar la cuota', 'Cambiar el tope de personas']) {
      expect(find.text(t), findsNothing);
    }
    await cerrar(tester);
  });

  testWidgets('sin más gente: el recuadro, las filas editables y «Guardar cambios» apagado', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable());
    expect(find.text('Todavía no ha entrado nadie más: puedes cambiar lo que quieras.'), findsOneWidget);
    expect(find.text('Toca una línea para cambiarla.'), findsOneWidget);
    for (final String t in <String>[
      'Nombre',
      'Cada número',
      'Se paga',
      'Primer pago',
      'Números',
      'Fechas',
      'Fecha preferida',
      'Máximo por persona',
      'Tope de personas',
      'Se le paga',
      'Comisión',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    for (final String t in <String>['Tipo de san', 'Reparte los números', '¿Quién cobra primero?', 'Más opciones']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    expect(find.text('Mensual · día 30'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('Se guarda solo'), findsNothing);
    expect(puedeGuardar(tester), isFalse);
    await cerrar(tester);
  });

  testWidgets('el recuadro con 1 persona y con varias; «ya hay N tomados»', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable(otros: 1));
    expect(
        find.text(
            'Ya entró 1 persona. Si cambias la cuota o las fechas, le llega un aviso y puede salir si no está de acuerdo.'),
        findsOneWidget);
    await cerrar(tester);
    await abrirEditar(tester, sanEditable(otros: 4));
    expect(
        find.text(
            'Ya entraron 4 personas. Si cambias la cuota o las fechas, les llega un aviso y pueden salir si no están de acuerdo.'),
        findsOneWidget);
    expect(find.text('30 · ya hay 12 tomados'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('con las fechas repartidas solo se cambia el nombre', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable(otros: 1);
    f.tablas['fechas'] = <Map<String, Object?>>[filaFecha('f-1', 's-1', 1, '2030-01-30')];
    f.tablas['cobros'] = <Map<String, Object?>>[filaCobro('c-1', 'f-1', 'm-2', 3)];
    await abrirEditar(tester, f);
    expect(find.text('Ya se repartieron las fechas: solo puedes cambiar el nombre.'), findsOneWidget);
    expect(find.text('Nombre'), findsOneWidget);
    expect(find.text('Cada número'), findsNothing);
    expect(find.text('Comisión'), findsNothing);
    await cambiarCampo(tester, 'Nombre', 'San de la loma');
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    expect(llamadas(f, 'editar_san'), <Map<String, Object?>>[
      <String, Object?>{
        'p_san': 's-1',
        'p': <String, Object?>{'nombre': 'San de la loma'},
      },
    ]);
    await cerrar(tester);
  });

  testWidgets('cambiar la cuota: confirma a cuántos se avisa y manda solo la cuota', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable(otros: 4);
    f.respuestasRpc['editar_san'] = <String, Object?>{'avisados': 4};
    await abrirEditar(tester, f);
    await cambiarCampo(tester, 'Cada número', '1500');
    await guardarYVolver(tester);
    expect(find.text('RD\$1,500'), findsOneWidget);
    expect(puedeGuardar(tester), isTrue);
    await tocar(tester, find.text('Guardar cambios'));
    expect(find.text('Les llegará un aviso a 4 personas. ¿Guardar los cambios?'), findsOneWidget);
    await tocar(tester, find.text('Cancelar'));
    expect(llamadas(f, 'editar_san'), isEmpty);
    await tocar(tester, find.text('Guardar cambios'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));
    expect(llamadas(f, 'editar_san'), <Map<String, Object?>>[
      <String, Object?>{
        'p_san': 's-1',
        'p': <String, Object?>{'cuota': 1500},
      },
    ]);
    expect(find.text('Cambios guardados.'), findsOneWidget);
    expect(find.text('Editar el san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con 1 persona la confirmación va en singular', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable(otros: 1));
    await cambiarCampo(tester, 'Cada número', '2000');
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    expect(find.text('Le llegará un aviso a 1 persona. ¿Guardar los cambios?'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('a quien está invitado con cuenta también le llega el aviso', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable(otros: 2);
    f.tablas['miembros']![2]['estado'] = 'invitado';
    await abrirEditar(tester, f);
    expect(find.textContaining('Ya entró 1 persona.'), findsOneWidget);
    await cambiarCampo(tester, 'Cada número', '2000');
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    expect(find.text('Les llegará un aviso a 2 personas. ¿Guardar los cambios?'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('san a la medida: ni los días ni el primer pago se tocan', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable();
    f.tablas['sanes']![0]['frecuencia'] = 'a_medida';
    await abrirEditar(tester, f);
    expect(find.text('Primer pago'), findsNothing);
    expect(find.text('Números'), findsNothing);
    await tocar(tester, find.text('Se paga'));
    expect(find.text('Guardar y volver'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('de mensual a semanal viajan la frecuencia, los días y el primer pago', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable();
    // Día 5 del mes y viernes (5 de la semana): el mismo número, y aun así los días viajan.
    f.tablas['sanes']![0]['dias'] = <int>[5];
    f.tablas['sanes']![0]['primer_pago'] = '2030-01-05';
    await abrirEditar(tester, f);
    await tocar(tester, find.text('Se paga'));
    await tocar(tester, find.text('Semanal'));
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    final Map<Object?, Object?> p = llamadas(f, 'editar_san').single['p']! as Map<Object?, Object?>;
    expect(p.keys.toSet(), <String>{'frecuencia', 'dias', 'primer_pago'});
    expect(p['frecuencia'], 'semanal');
    expect(p['dias'], <int>[5]);
    expect(DateTime.parse(p['primer_pago']! as String).weekday, DateTime.friday);
    await cerrar(tester);
  });

  testWidgets('cambiar solo el día del mes manda los días y el primer pago, sin la frecuencia',
      (WidgetTester tester) async {
    final ServidorFalso f = sanEditable();
    await abrirEditar(tester, f);
    await tocar(tester, find.text('Se paga'));
    await tocar(tester, find.byType(DropdownButtonFormField<int>));
    await tocar(tester, find.text('28').last);
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    final Map<Object?, Object?> p = llamadas(f, 'editar_san').single['p']! as Map<Object?, Object?>;
    expect(p.keys.toSet(), <String>{'dias', 'primer_pago'});
    expect(p['dias'], <int>[28]);
    expect(DateTime.parse(p['primer_pago']! as String).day, 28);
    await cerrar(tester);
  });

  testWidgets('la flecha de una pregunta no guarda lo escrito', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable());
    await cambiarCampo(tester, 'Cada número', '9000');
    await tocar(tester, find.byTooltip('Volver'));
    expect(find.text('RD\$1,000'), findsOneWidget);
    expect(puedeGuardar(tester), isFalse);
    await cerrar(tester);
  });

  testWidgets('los números no pueden ser menos que los tomados', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable(otros: 4));
    await tocar(tester, find.text('Números'));
    await tester.enterText(find.byType(TextField), '10');
    await tester.pumpAndSettle();
    expect(find.text('Ya hay 12 números tomados: el san no puede tener menos.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar y volver')).onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('con sorteo, cada fecha no puede cobrar menos de lo que alguien ya lleva', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable(otros: 4));
    await tocar(tester, find.text('Fechas'));
    await tocar(tester, find.byKey(const Key('mas-fechas')));
    await tocar(tester, find.byKey(const Key('mas-fechas')));
    expect(find.text('Con esos cambios el san ya no cuadra con los números que ya tomaron.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar y volver')).onPressed, isNull);
    await cerrar(tester);
  });

  testWidgets('el máximo por persona no baja de lo que ya lleva alguien', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable(otros: 4));
    await tocar(tester, find.text('Máximo por persona'));
    await tocar(tester, find.text('Pongo otro máximo'));
    await tocar(tester, find.byTooltip('Menos'));
    await tocar(tester, find.byTooltip('Menos'));
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove_rounded)).onPressed, isNull);
    await guardarYVolver(tester);
    expect(find.text('3 números'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('fecha preferida y tope de personas: solo viaja lo que cambió', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable(otros: 1, topePersonas: 8);
    await abrirEditar(tester, f);
    await tocar(tester, find.text('Fecha preferida'));
    await tocar(tester, find.byType(Switch));
    await guardarYVolver(tester);
    await cambiarCampo(tester, 'Tope de personas', '');
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    // Ni la fecha preferida ni el tope avisan: no hay confirmación.
    expect(llamadas(f, 'editar_san'), <Map<String, Object?>>[
      <String, Object?>{
        'p_san': 's-1',
        'p': <String, Object?>{'tope_personas': null, 'pide_fecha': true},
      },
    ]);
    await cerrar(tester);
  });

  testWidgets('san igual: sus filas, y no menos personas de las que ya son', (WidgetTester tester) async {
    await abrirEditar(tester, sanEditable(modalidad: 'igual', otros: 4));
    for (final String t in <String>['Nombre', 'Cuota por persona', 'Se paga', 'Primer pago', 'Personas', 'Comisión']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    for (final String t in <String>['Fechas', 'Máximo por persona', 'Fecha preferida', 'Tope de personas']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    await tocar(tester, find.text('Personas'));
    await tester.enterText(find.byType(TextField), '4');
    await tester.pumpAndSettle();
    expect(find.text('Ya son 5 personas: el san no puede tener menos.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el error del servidor queda a la vista y no se sale', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable();
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'editar_san') throw ErrorDeServidor('Eso no se puede cambiar en un san ya creado.');
    };
    await abrirEditar(tester, f);
    await cambiarCampo(tester, 'Nombre', 'San nuevo');
    await guardarYVolver(tester);
    await tocar(tester, find.text('Guardar cambios'));
    expect(find.text('Eso no se puede cambiar en un san ya creado.'), findsOneWidget);
    expect(find.text('Editar el san'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('salir con cambios sin guardar pregunta', (WidgetTester tester) async {
    final ServidorFalso f = sanEditable();
    await abrirEditar(tester, f);
    await cambiarCampo(tester, 'Nombre', 'San nuevo');
    await guardarYVolver(tester);
    await tocar(tester, find.byTooltip('Volver'));
    expect(find.text('¿Salir sin guardar los cambios?'), findsOneWidget);
    await tocar(tester, find.text('Seguir editando'));
    expect(find.text('San nuevo'), findsOneWidget);
    await tocar(tester, find.byTooltip('Volver'));
    await tocar(tester, find.text('Salir'));
    expect(find.text('Editar el san'), findsNothing);
    expect(llamadas(f, 'editar_san'), isEmpty);
    await cerrar(tester);
  });

  test('los avisos «san_cambiado» y «cambio_numeros» abren el san', () {
    for (final String tipo in <String>['san_cambiado', 'cambio_numeros']) {
      final AvisoReal a = AvisoReal(
          id: 'a-1', tipo: tipo, texto: 'Aviso de prueba', sanId: 's-1', leida: false, creada: DateTime(2026, 12, 22));
      expect(destinoDeAviso(a, sanEsMio: true)!.ruta, '/san/s-1');
    }
  });

  testWidgets('no tiene la fila «Tú llevas»; si guardó y volver a leer tarda, termina como guardado',
      (WidgetTester tester) async {
    final ServidorFalso f = sanEditable();
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'editar_san') f.demora = const Duration(seconds: 40);
    };
    await abrirEditar(tester, f);
    expect(find.text('Tú llevas'), findsNothing);
    await cambiarCampo(tester, 'Nombre', 'San Febrero');
    await guardarYVolver(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar cambios'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('Cambios guardados.'), findsOneWidget);
    f.demora = null;
    await cerrar(tester);
  });
}
