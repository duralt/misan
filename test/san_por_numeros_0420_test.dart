import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/nuevo.dart';
import 'package:misan/pantallas/real/avisos_real.dart';
import 'package:misan/pantallas/real/barra_san_real.dart' show textoOfrecerLibres;
import 'package:misan/real/avisos_reales.dart';

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.42.0: san por números (fechas del san, fecha preferida, «Tu fecha de cobro» y tomar más).
void main() {
  Future<void> abrir(WidgetTester tester, String ruta) async {
    telefonoReal(tester);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  Future<void> tocar(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  test('las duraciones que reparten parejo, la que se propone y la nota', () {
    expect(duracionesDe(100), <int>[2, 4, 5, 10, 20, 25, 50]);
    expect(duracionPropuesta(duracionesDe(100)), 10);
    expect(notaDeDuraciones(100, duracionesDe(100)),
        'Con 100 números puede durar 4, 5, 10, 20 o 25 fechas: son las que reparten parejo.');
    expect(duracionesDe(7), <int>[7]);
    expect(notaDeDuraciones(7, duracionesDe(7)), 'Con 7 números solo puede durar 7 fechas.');
  });

  test('el botón de ofrecer los números libres', () {
    expect(textoOfrecerLibres(2, 1), 'Ofrecer los 2 que quedan a quienes ya están');
    expect(textoOfrecerLibres(1, 1), 'Ofrecer el que queda a quienes ya están');
    expect(textoOfrecerLibres(1, 2), 'Ofrecer el medio que queda a quienes ya están');
  });

  test('a dónde llevan los avisos «tu_fecha» y «numeros_libres»', () {
    AvisoReal aviso(String tipo) =>
        AvisoReal(id: 'a', tipo: tipo, texto: 'x', sanId: 's-1', leida: false, creada: DateTime(2030));
    expect(destinoDeAviso(aviso('tu_fecha'), sanEsMio: true)!.ruta, '/mi-fecha/s-1');
    expect(destinoDeAviso(aviso('numeros_libres'), sanEsMio: true)!.ruta, '/tomar-mas/s-1');
    expect(destinoDeAviso(aviso('tu_fecha'), sanEsMio: false), isNull);
  });

  testWidgets('crear: con el interruptor encendido el resumen lo dice y se manda pide_fecha', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/nuevo'));
    await tester.pumpAndSettle();
    await llegarAlResumen(tester, porNumeros: true, porFecha: '10', cadaQuienElige: true, pideFecha: true);
    expect(find.text('Fecha preferida'), findsOneWidget);
    expect(find.text('Cada quien la dice'), findsOneWidget);
    await tocarTexto(tester, 'Crear san');
    expect((datosDe(f, 'crear_san')['p']! as Map<Object?, Object?>)['pide_fecha'], true);
    await cerrar(tester);
  });

  testWidgets('invitación: pedir más de lo que queda pregunta «Solo quedan 2, ¿los tomas?»', (WidgetTester tester) async {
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
        'lugares_libres': 2,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      }
    ];
    prepararReal(f);
    await abrir(tester, '/u/ABCDEFGH');
    await tocar(tester, find.text('Aceptar invitación'));
    await tester.pump(const Duration(milliseconds: 700));
    await tocar(tester, find.byTooltip('Uno más'));
    await tocar(tester, find.byTooltip('Uno más'));
    expect(find.text('Solo quedan 2, ¿los tomas?'), findsOneWidget);
    await tocar(tester, find.text('Sí, los tomo'));
    expect(find.textContaining('2 números · Pagas'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('quien organiza ofrece los números que quedan a quienes ya están', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0]['estado'] = 'formando';
    f.tablas['sanes']![0]['cupo'] = 8;
    f.tablas['sanes']![0]['organizadora_id'] = 'p-1';
    f.tablas['miembros']![0]['rol'] = 'miembro';
    f.tablas['miembros']![1]['rol'] = 'organizadora';
    f.respuestasRpc['ofrecer_libres'] = 2;
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tocar(tester, find.text('Ofrecer los 4 que quedan a quienes ya están'));
    expect(datosDe(f, 'ofrecer_libres'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Listo: les avisamos a 2 personas.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('invitación: paso 2 «¿Cuándo prefieres cobrar?», y al entrar se guarda con decir_fecha',
      (WidgetTester tester) async {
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
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      }
    ];
    f.respuestasRpc['fechas_para_pedir'] = <String, Object?>{
      'pide_fecha': true,
      'libres': 3,
      'opciones': <Object?>[1, 3],
      'fechas': <Object?>[
        <String, Object?>{'n': 1, 'fecha': '2030-01-15', 'pedidas': 3},
        <String, Object?>{'n': 2, 'fecha': '2030-01-30', 'pedidas': 0},
      ],
    };
    f.respuestasRpc['unirse_con_clave'] = 'm-5';
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion != 'unirse_con_clave') return;
      f.tablas['sanes']!.add(filaSan(id: 's-7', nombre: 'San del colmado', estado: 'formando', medios: false));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-7', 'p-2', 'Berta Luna', 1, rol: 'organizadora'),
        filaMiembro('m-5', 's-7', 'p-1', 'Ana Pérez', 1),
      ];
    };
    prepararReal(f);
    await abrir(tester, '/u/ABCDEFGH');
    await tocar(tester, find.text('Aceptar invitación'));
    await tester.pump(const Duration(milliseconds: 700));
    // Las cantidades son las de «opciones»: de 1 se pasa a 3.
    await tocar(tester, find.byTooltip('Uno más'));
    expect(find.textContaining('3 números · Pagas'), findsOneWidget);
    await tocar(tester, find.byTooltip('Uno menos'));
    await tocar(tester, find.text('Seguir'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuándo prefieres cobrar?'), findsOneWidget);
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    expect(find.text('Me da igual'), findsOneWidget);
    expect(find.text('La pidieron 3'), findsOneWidget);
    expect(find.text('Nadie la ha pedido'), findsOneWidget);
    await tocar(tester, find.text('30 de enero'));
    expect(find.text('La pidió 1, contigo'), findsOneWidget);
    await tocar(tester, find.text('Aceptar invitación'));
    expect(datosDe(f, 'unirse_con_clave')['p_numeros'], 1);
    expect(datosDe(f, 'decir_fecha'), <String, Object?>{'p_san': 's-7', 'p_n': 2});
    await cerrar(tester);
  });

  testWidgets('«Tu fecha de cobro»: lo que salió, con quién cambiar y pedir el cambio', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mi_sorteo'] = <String, Object?>{
      'n': 2,
      'fecha': '2030-02-15',
      'pidio_fecha': '2030-01-15',
      'salio': false,
      'pidieron': 6,
      'cabian': 3,
    };
    f.respuestasRpc['turnos_para_cambiar'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-1', 'nombre': 'Berta L.', 'fecha_id': 'f-1', 'fecha': '2030-01-15'},
    ];
    prepararReal(f);
    await abrir(tester, '/mi-fecha/s-1');
    expect(find.text('Tu fecha de cobro'), findsOneWidget);
    expect(find.text('Ya se hizo la rifa'), findsOneWidget);
    expect(find.text('Te toca el 15 de febrero'), findsOneWidget);
    expect(find.text('Ese día cobras RD\$2,000 por tu número.'), findsOneWidget);
    expect(find.text('Pediste el 15 de enero. La pidieron 6 personas y cabían 3: se sorteó y no saliste.'), findsOneWidget);
    expect(find.text('Me quedo con el 15 de febrero'), findsOneWidget);
    await tocar(tester, find.text('Pedir cambio'));
    expect(find.text('¿Pedirle el cambio a Berta Luna?'), findsOneWidget);
    expect(find.text('Le pediremos a Berta que acepte.'), findsOneWidget);
    await tocar(tester, find.text('Pedir el cambio'));
    expect(datosDe(f, 'pedir_cambio'),
        <String, Object?>{'p_fecha_mia': 'f-2', 'p_con_miembro': 'm-1', 'p_fecha_suya': 'f-1'});
    await cerrar(tester);
  });

  testWidgets('«Tu fecha de cobro» tras un cambio: dice lo que pedí, sin «te tocó» con la fecha vieja',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mi_sorteo'] = <String, Object?>{'pidio_fecha': '2030-01-15', 'salio': true, 'pidieron': 1, 'cabian': 2};
    prepararReal(f);
    await abrir(tester, '/mi-fecha/s-1');
    expect(find.text('Te toca el 15 de febrero'), findsOneWidget);
    expect(find.text('Pediste el 15 de enero.'), findsOneWidget);
    expect(find.textContaining('te tocó'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('tomar más números: «Tomar» llama a tomar_mas', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0]['estado'] = 'formando';
    f.tablas['sanes']![0]['cupo'] = 8;
    prepararReal(f);
    await abrir(tester, '/tomar-mas/s-1');
    expect(find.text('Quedan 4 números libres'), findsOneWidget);
    expect(find.text('¿Cuántos más quieres?'), findsOneWidget);
    await tocar(tester, find.text('Tomar'));
    expect(datosDe(f, 'tomar_mas')['p_san'], 's-1');
    expect(datosDe(f, 'tomar_mas')['p_numeros'], 1);
    await cerrar(tester);
  });
}
