import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/comprobante_real.dart' show enlaceDeComprobanteVer;
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/real/textos_legales.dart' show versionDeTerminos, textoAvisoDePrivacidad;
import 'package:misan/real/pagos_reales.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.1: comprobante repetido, reportes para quien administra, términos y privacidad, entradas escondidas.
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

  // ---------- 1. comprobante repetido ----------

  Map<String, Object?> pago(String id, String de, int monto) => <String, Object?>{
        'id': id,
        'fecha_id': 'f-2',
        'de_miembro_id': de,
        'para_miembro_id': 'm-2',
        'tipo': 'cuota',
        'monto': monto,
        'estado': 'enviado',
        'captura_path': 'p-4/comprobante.jpg',
        'enviado': '2030-02-14T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      };

  ServidorFalso conUnPago({String? repetidoDonde, bool repetido = true}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'm-4', 500)];
    f.respuestasRpc['pagos_por_confirmar'] = <Object?>[
      <String, Object?>{'id': 'g-1', 'repetido': repetido, 'repetido_donde': repetidoDonde},
    ];
    return f;
  }

  test('el texto de la franja con cada forma de repetido_donde', () {
    String t(String d) => textoComprobanteRepetido(d);
    expect(t('cuota del 15 dic'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic). Revisa en tu banco antes de confirmar.');
    expect(t('cuota del 15 dic en San de la oficina'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic en San de la oficina). Revisa en tu banco antes de confirmar.');
    expect(t('cuota del 15 dic (lo envió otra persona)'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic; lo envió otra persona). Revisa en tu banco antes de confirmar.');
    expect(t('(cuota del 15 dic) (lo envió otra persona)'),
        'Este comprobante ya se usó en otro pago (cuota del 15 dic; lo envió otra persona). Revisa en tu banco antes de confirmar.');
    expect(t('en otro san'),
        'Este comprobante ya se usó en otro pago (en otro san). Revisa en tu banco antes de confirmar.');
    expect(t(''), 'Este comprobante ya se usó en otro pago. Revisa en tu banco antes de confirmar.');
  });

  testWidgets('con la franja, «Me llegó» pregunta primero; «Volver» no confirma', (tester) async {
    final ServidorFalso f = conUnPago(repetidoDonde: 'cuota del 15 dic');
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(
        find.text('Este comprobante ya se usó en otro pago (cuota del 15 dic). Revisa en tu banco antes de confirmar.'),
        findsOneWidget);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text('Este comprobante ya se usó en otro pago. ¿Ya viste los RD\$500 de Dora Sosa en tu banco?'),
        findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 0);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, me llegó'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    await cerrar(tester);
  });

  testWidgets('con la franja, «Ver comprobante» es el botón principal y «Me llegó» y «No llegó» pesan igual',
      (tester) async {
    final ServidorFalso f = conUnPago(repetidoDonde: 'cuota del 15 dic');
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(find.widgetWithText(FilledButton, 'Ver comprobante'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Me llegó'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'No me llegó'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Me llegó'), findsNothing);
    final Size a = tester.getSize(find.widgetWithText(OutlinedButton, 'Me llegó'));
    final Size b = tester.getSize(find.widgetWithText(OutlinedButton, 'No me llegó'));
    expect(a, b);
    await cerrar(tester);
  });

  testWidgets('F73: el visor del comprobante dice de quién es y cuánto se espera, con «No me llegó» y «Me llegó» iguales',
      (tester) async {
    enlaceDeComprobanteVer = (String ruta) async => 'https://ejemplo.invalid/c.jpg';
    addTearDown(() => enlaceDeComprobanteVer = enlaceDeComprobante);
    final ServidorFalso f = conUnPago(repetido: false);
    prepararReal(f);
    await abrir(tester, '/validar');
    await tester.tap(find.text('Ver comprobante'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dora Sosa · cuota del '), findsOneWidget);
    expect(find.textContaining('RD\$500 esperados'), findsOneWidget);
    final Finder no = find.widgetWithText(OutlinedButton, 'No me llegó');
    final Finder si = find.widgetWithText(FilledButton, 'Me llegó');
    expect(no, findsNWidgets(2));
    expect(si, findsWidgets);
    final Finder siDelVisor = find.descendant(of: find.byType(BottomSheet), matching: find.text('Me llegó'));
    expect(siDelVisor, findsOneWidget);
    expect(tester.getSize(find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(OutlinedButton, 'No me llegó'))),
        tester.getSize(find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(FilledButton, 'Me llegó'))));
    // «Me llegó» en el visor cierra el visor y confirma una sola vez.
    await tester.tap(siDelVisor);
    await tester.pumpAndSettle();
    expect(find.textContaining('esperados'), findsNothing);
    expect(veces(f, 'revisar_pago'), 1);
    await cerrar(tester);
  });

  testWidgets('sin franja, «Me llegó» confirma sin preguntar', (tester) async {
    final ServidorFalso f = conUnPago(repetido: false);
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(find.textContaining('ya se usó en otro pago'), findsNothing);
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(veces(f, 'revisar_pago'), 1);
    await cerrar(tester);
  });

  testWidgets('si la función no devuelve nada, la pantalla se ve como antes', (tester) async {
    final ServidorFalso f = conUnPago();
    f.respuestasRpc.remove('pagos_por_confirmar');
    prepararReal(f);
    await abrir(tester, '/validar');
    expect(find.textContaining('ya se usó en otro pago'), findsNothing);
    expect(find.text('Me llegó'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- 4. lo que no está conectado no se enseña ----------

  testWidgets('el menú del san conectado no ofrece plantilla ni «próximo san» (Excel sí, desde 0.25.1)', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar el nombre'), findsOneWidget);
    expect(find.text('Guardar como plantilla'), findsNothing);
    expect(find.text('Descargar Excel completo del san'), findsOneWidget); // 0.25.1: ya está conectado
    expect(find.text('Preparar el próximo san'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Nuevo san conectado no ofrece plantilla, foto ni pagos extra', (tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, '/nuevo');
    // Conectado quedan «Crear un san», «Calcular un san primero» y «Traerlo de Excel».
    expect(find.text('Crear un san'), findsOneWidget);
    expect(find.text('Desde una plantilla'), findsNothing);
    expect(find.text('Traerlo de Excel'), findsOneWidget);
    expect(find.text('Desde una foto'), findsNothing);
    await cerrar(tester);
  });

  // ---------- 2. reportes para quien administra ----------

  Map<String, Object?> reporte(String id, String texto, {String estado = 'abierto'}) => <String, Object?>{
        'id': id,
        'creado': DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String(),
        'texto': texto,
        'pantalla': '/pagos',
        'version': '0.22.0',
        'estado': estado,
        'de_nombre': 'Elsa Mora',
      };

  ServidorFalso conAdmin() {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['soy_admin'] = true;
    f.respuestasRpc['resumen_admin'] = <Object?>[
      <String, Object?>{'reportes_personas': 2, 'errores_app': 0, 'opiniones_7_dias': 0},
    ];
    f.respuestasRpc['reportes_para_revisar'] = <Object?>[
      reporte('r-1', 'Toqué Pagos y se quedó en blanco'),
      reporte('r-2', 'No me sale el botón de enviar'),
    ];
    return f;
  }

  testWidgets('quien no administra no ve la fila ni la ruta de reportes', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['soy_admin'] = false;
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.text('Reportes de problemas'), findsNothing);
    expect(find.text('Administración'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/admin/reportes');
    await tester.pumpAndSettle();
    expect(find.text('Marcar como visto'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('quien administra ve «2 sin revisar», la lista y marca un reporte con una llamada', (tester) async {
    final ServidorFalso f = conAdmin();
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.text('2 reportes de personas · 0 errores de la app · 0 opiniones esta semana'), findsOneWidget);
    await tester.tap(find.text('Administración de MiSan'));
    await tester.pumpAndSettle();
    expect(find.text('Toqué Pagos y se quedó en blanco'), findsOneWidget);
    expect(find.textContaining('Elsa Mora · hace 2 h · en /pagos · versión 0.22.0'), findsNWidgets(2));
    await tester.tap(find.text('Marcar como visto').first);
    await tester.pumpAndSettle();
    expect(veces(f, 'marcar_reporte'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'marcar_reporte').$2,
        <String, Object?>{'p_reporte': 'r-1', 'p_estado': 'visto'});
    expect(find.text('Toqué Pagos y se quedó en blanco'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('sin reportes: «No hay reportes sin revisar.»', (tester) async {
    final ServidorFalso f = conAdmin();
    f.respuestasRpc['reportes_para_revisar'] = <Object?>[];
    f.respuestasRpc['resumen_admin'] = <Object?>[
      <String, Object?>{'reportes_personas': 0, 'errores_app': 0, 'opiniones_7_dias': 0},
    ];
    prepararReal(f);
    await abrir(tester, '/perfil');
    expect(find.text('Nada pendiente'), findsOneWidget);
    await tester.tap(find.text('Administración de MiSan'));
    await tester.pumpAndSettle();
    expect(find.text('No hay reportes sin revisar.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('un aviso viejo de tipo reporte ya no sale en la campana ni cuenta', (tester) async {
    final ServidorFalso f = conAdmin();
    f.respuestasRpc['mis_avisos'] = <Object?>[
      <String, Object?>{
        'id': 'a-1',
        'tipo': 'reporte',
        'texto': 'Elsa Mora reportó un problema.',
        'leida': false,
        'creada': DateTime.now().toUtc().toIso8601String(),
        'datos': <String, Object?>{'reporte_id': 'r-1'},
      },
    ];
    prepararReal(f);
    await abrir(tester, '/inicio');
    expect(avisosReales.sinLeer, 0);
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/avisos');
    await tester.pumpAndSettle();
    expect(find.text('Elsa Mora reportó un problema.'), findsNothing);
    await cerrar(tester);
  });

  // ---------- 3. términos y privacidad ----------

  testWidgets('crear la cuenta: casilla obligatoria y aceptar_terminos con la versión', (tester) async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester, '/');
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.text('Marca la casilla para seguir.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana');
    await tester.enterText(find.widgetWithText(TextField, 'Apellido'), 'Pérez');
    await tester.pump();
    await tester.tap(find.text('Continuar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_terminos'), 0);
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(find.text('Marca la casilla para seguir.'), findsNothing);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_terminos'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'aceptar_terminos').$2,
        <String, Object?>{'p_version': '2026-12-13'});
    await cerrar(tester);
  });

  testWidgets('cuenta sin aceptar: hoja «Antes de seguir» que se acepta una vez', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['personas']!.first['terminos_version'] = null;
    f.tablas['personas']!.first['terminos_aceptados_en'] = null;
    prepararReal(f);
    await abrir(tester, '/inicio');
    expect(find.text('Antes de seguir'), findsOneWidget);
    expect(find.text('MiSan anota tu san; no guarda ni mueve dinero. Lee los términos de uso y el aviso de privacidad.'),
        findsOneWidget);
    await tester.tap(find.text('Acepto y sigo'));
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_terminos'), 1);
    expect(find.text('Antes de seguir'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('cuenta que ya aceptó esta versión: no sale la hoja', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['personas']!.first['terminos_version'] = '2026-12-13';
    f.tablas['personas']!.first['terminos_aceptados_en'] = '2026-12-13T10:00:00Z';
    prepararReal(f);
    await abrir(tester, '/inicio');
    expect(find.text('Antes de seguir'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('cuenta que aceptó la versión anterior (2026-12-06): vuelve a salir la hoja', (tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['personas']!.first['terminos_version'] = '2026-12-06';
    f.tablas['personas']!.first['terminos_aceptados_en'] = '2026-12-06T10:00:00Z';
    prepararReal(f);
    await abrir(tester, '/inicio');
    expect(find.text('Antes de seguir'), findsOneWidget);
    await cerrar(tester);
  });

  test('guardiana: el aviso habla de la copia de seguridad y la versión es 2026-12-13', () {
    expect(versionDeTerminos, '2026-12-13');
    expect(textoAvisoDePrivacidad, contains('copia de seguridad'));
    expect(textoAvisoDePrivacidad, contains('Las copias de seguridad se borran solas'));
  });

  testWidgets('/terminos y /privacidad se leen sin sesión', (tester) async {
    prepararReal(ServidorFalso());
    await abrir(tester, '/terminos');
    expect(find.text('Términos de uso de MiSan (versión del piloto, 13 de diciembre de 2026)'), findsOneWidget);
    expect(find.textContaining('MiSan no guarda ni mueve dinero.', findRichText: true), findsOneWidget);
    await cerrar(tester);
    prepararReal(ServidorFalso());
    await abrir(tester, '/privacidad');
    expect(find.text('Aviso de privacidad de MiSan (versión del piloto, 13 de diciembre de 2026)'), findsOneWidget);
    await cerrar(tester);
  });
}
