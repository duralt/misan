import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/version/version.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.0: gestionar un san en formación, borrar mi cuenta, reportar un problema, invitación con estado,
/// pestañas al recargar y guardar a medias en Armar. Servidor falso, nombres inventados.
void main() {
  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  /// Un san de ejemplo. [organizo]: Ana (la persona de la sesión) lo organiza; si no, lo organiza Berta Luna.
  ServidorFalso conSan({bool organizo = true, String estado = 'formando'}) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: estado, organizadoraId: organizo ? 'p-1' : 'p-2', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: organizo ? 'organizadora' : 'miembro'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1, rol: organizo ? 'miembro' : 'organizadora'),
      filaMiembro('m-3', 's-1', 'p-3', 'Carlos Ruiz', 1),
      filaMiembro('m-4', 's-1', null, 'Dora Sosa', 1, estado: 'invitado'),
    ];
    return f;
  }

  Future<void> abrirMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester tester, String texto) async {
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
  }

  // ---------- A. san en formación ----------

  testWidgets('quien organiza un san en formación ve nombre, cuota, borrar y reportar; no «Salir»', (tester) async {
    prepararReal(conSan());
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    expect(find.text('Cambiar el nombre'), findsOneWidget);
    expect(find.text('Cambiar la cuota'), findsOneWidget);
    expect(find.text('Borrar este san'), findsOneWidget);
    expect(find.text('Reportar un problema'), findsOneWidget);
    expect(find.text('Salir de este san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('si el san ya empezó, ni «Cambiar la cuota» ni «Borrar este san»; el nombre sí', (tester) async {
    final ServidorFalso f = conSan(estado: 'activo');
    f.tablas['fechas'] = <Map<String, Object?>>[filaFecha('f-1', 's-1', 1, '2030-01-15')];
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    expect(find.text('Cambiar el nombre'), findsOneWidget);
    expect(find.text('Cambiar la cuota'), findsNothing);
    expect(find.text('Borrar este san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('quien no organiza, en formación: «Salir de este san» llama una vez y avisa', (tester) async {
    final ServidorFalso f = conSan(organizo: false);
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    expect(find.text('Cambiar el nombre'), findsNothing);
    expect(find.text('Borrar este san'), findsNothing);
    await elegir(tester, 'Salir de este san');
    expect(find.text('¿Salir del san San de ejemplo?'), findsOneWidget);
    expect(
        find.text('Le avisamos a Berta L. Puedes volver a entrar con el enlace si todavía hay lugar.'), findsOneWidget);
    await elegir(tester, 'Salir del san');
    expect(veces(f, 'salir_del_san'), 1);
    expect(datosDe(f, 'salir_del_san'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Saliste del san San de ejemplo.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Borrar este san»: el diálogo lleva nombre y número; una llamada; aviso', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    await elegir(tester, 'Borrar este san');
    expect(find.text('¿Borrar el san San de ejemplo?'), findsOneWidget);
    expect(
        find.text('Se borra para ti y para las 2 personas que ya entraron, y se les avisa. No se puede deshacer.'),
        findsOneWidget);
    await elegir(tester, 'Borrar el san');
    expect(veces(f, 'borrar_san'), 1);
    expect(datosDe(f, 'borrar_san'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Se borró el san San de ejemplo.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el error del servidor al borrar se enseña tal cual', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    await elegir(tester, 'Borrar este san');
    f.fallarCon(ErrorDeServidor('Llegaste al tope de hoy (5). Mañana puedes seguir.'));
    await elegir(tester, 'Borrar el san');
    expect(find.text('Llegaste al tope de hoy (5). Mañana puedes seguir.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('función que aún no existe: hoja «Esto llega en la próxima entrega»', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    await elegir(tester, 'Borrar este san');
    f.fallarCon(ErrorDeServidor('no existe', funcionNoExiste: true));
    await elegir(tester, 'Borrar el san');
    expect(find.text('Esto llega en la próxima entrega'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Cambiar la cuota» dice de cuánto a cuánto y a cuántas personas se avisa', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    await elegir(tester, 'Cambiar la cuota');
    await tester.enterText(find.widgetWithText(TextField, 'Cuota nueva en RD\$'), '1500');
    await tester.pumpAndSettle();
    expect(find.text('La cuota pasa de RD\$1,000 a RD\$1,500 por número. Se lo avisamos a las 2 personas que ya entraron.'),
        findsOneWidget);
    await elegir(tester, 'Guardar la cuota');
    expect(veces(f, 'cambiar_san'), 1);
    expect(datosDe(f, 'cambiar_san'), <String, Object?>{'p_san': 's-1', 'p_cuota': 1500});
    await cerrar(tester);
  });

  testWidgets('«Cambiar el nombre» llama a cambiar_san con p_nombre', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await abrirMenu(tester);
    await elegir(tester, 'Cambiar el nombre');
    await tester.enterText(find.widgetWithText(TextField, 'Nombre del san'), 'San del barrio');
    await tester.pumpAndSettle();
    await elegir(tester, 'Guardar');
    expect(datosDe(f, 'cambiar_san'), <String, Object?>{'p_san': 's-1', 'p_nombre': 'San del barrio'});
    expect(veces(f, 'cambiar_san'), 1);
    await cerrar(tester);
  });

  testWidgets('en Miembros, quien organiza toca a Carlos Ruiz y lo quita del san con una llamada', (tester) async {
    final ServidorFalso f = conSan();
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Carlos Ruiz'));
    await tester.pumpAndSettle();
    await elegir(tester, 'Quitar del san');
    expect(find.text('¿Quitar a Carlos R. del san San de ejemplo?'), findsOneWidget);
    expect(find.text('Se le avisa.'), findsOneWidget);
    await elegir(tester, 'Quitar a Carlos R.');
    expect(veces(f, 'quitar_miembro'), 1);
    expect(datosDe(f, 'quitar_miembro'), <String, Object?>{'p_miembro': 'm-3'});
    expect(find.text('Quitaste a Carlos R.'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- B. borrar mi cuenta ----------

  testWidgets('borrar mi cuenta: el error del servidor queda fijo en la pantalla', (tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, '/perfil/borrar');
    expect(find.text('No se puede borrar si sigues en un san en marcha o con pagos sin cerrar.'), findsOneWidget);
    await elegir(tester, 'Borrar mi cuenta para siempre');
    expect(find.text('Se borra la cuenta de ana@ejemplo.com.'), findsOneWidget);
    f.fallarCon(ErrorDeServidor('No puedes borrar tu cuenta todavía: sigues en San de ejemplo.'));
    await elegir(tester, 'Sí, borrarla');
    expect(find.text('No puedes borrar tu cuenta todavía: sigues en San de ejemplo.'), findsOneWidget);
    expect(find.text('Borrar mi cuenta para siempre'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('borrar mi cuenta con éxito: se cierra la sesión y Entrar dice «Tu cuenta se borró.»', (tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, '/perfil/borrar');
    await elegir(tester, 'Borrar mi cuenta para siempre');
    await elegir(tester, 'Sí, borrarla');
    expect(veces(f, 'borrar_mi_cuenta'), 1);
    expect(find.text('Tu cuenta se borró.'), findsOneWidget);
    expect(find.text('Borrar mi cuenta para siempre'), findsNothing);
    await cerrar(tester);
  });

  // ---------- C. reportar un problema ----------

  testWidgets('reportar: mínimo 10 letras, un solo envío y sus parámetros', (tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, '/perfil');
    final Finder fila = find.text('Reportar un problema');
    await tester.ensureVisible(fila);
    await tester.pumpAndSettle();
    await tester.tap(fila);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'corto');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar')).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Toqué Pagos y se quedó en blanco');
    await tester.pump();
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Enviar'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'reportar_problema'), 1);
    expect(datosDe(f, 'reportar_problema'), <String, Object?>{
      'p_texto': 'Toqué Pagos y se quedó en blanco',
      'p_pantalla': '/perfil',
      'p_version': versionCompilada,
    });
    expect(find.text('Gracias. Lo recibimos y lo vamos a revisar.'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- D. invitación con estado ----------

  testWidgets('invitación: san terminado dice «ya terminó»', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{'nombre': 'San del colmado', 'organizadora': 'Berta Luna', 'estado': 'terminado'},
    ];
    prepararReal(f);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('El san San del colmado ya terminó.'), findsOneWidget);
    expect(find.text('Aceptar invitación'), findsNothing);
    await cerrar(tester);
  });

  // ---------- E. pendientes ----------

  test('rutaDelEnlace deja las pestañas principales y los enlaces de invitación', () {
    expect(rutaDelEnlace('/sanes'), '/sanes');
    expect(rutaDelEnlace('/pagos'), '/pagos');
    expect(rutaDelEnlace('/perfil'), '/perfil');
    expect(rutaDelEnlace('/u/ABCD1234'), '/u/ABCD1234');
    expect(rutaDelEnlace('/pagar'), isNull);
    expect(rutaDelEnlace('/san/s-1'), isNull);
    expect(rutaDelEnlace('/'), isNull);
    expect(rutaDelEnlace(''), isNull);
  });

  testWidgets('Armar: si solo falta gente, «Guardar y seguir después» guarda lo que hay', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null,
        medios: false, estado: 'formando', organizadoraId: 'p-1'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    prepararReal(f);
    await abrir(tester, '/san/s-9');
    final Finder ir = find.text('Agregar personas').evaluate().isNotEmpty
        ? find.text('Agregar personas')
        : find.text('Personas y fechas');
    await tester.ensureVisible(ir.first);
    await tester.pumpAndSettle();
    await tester.tap(ir.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar persona').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('La llevo yo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Elsa Mora');
    await tester.enterText(find.widgetWithText(TextField, 'Teléfono'), '8095550101');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('Falta 1 número por repartir. Puedes agregar a esa persona después.'), findsOneWidget);
    expect(find.text('Listo'), findsNothing);
    await tester.tap(find.text('Guardar y seguir después'));
    await tester.pumpAndSettle();
    expect(veces(f, 'armar_san'), 1);
    await cerrar(tester);
  });
}
