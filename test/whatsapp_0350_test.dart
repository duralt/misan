import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/real/mensajes.dart' show mensajeDeConexionWa, urlDeConexionWa;
import 'package:misan/real/textos_legales.dart';
import 'package:misan/real/whatsapp_real.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.35.0: avisos por WhatsApp. Conexión en dos pasos (mensaje con código; MiSan pregunta; la persona responde SÍ).
void main() {
  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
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

  Map<String, Object?> estadoWa({
    bool disponible = true,
    bool vinculado = false,
    bool esperando = false,
    String? termina,
  }) =>
      <String, Object?>{
        'disponible': disponible,
        'vinculado': vinculado,
        'esperando_confirmacion': esperando,
        'termina_en': termina,
        'desde': vinculado ? '2026-12-14T10:00:00Z' : null,
      };

  ServidorFalso conWa(Map<String, Object?> estado) {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['wa_estado'] = estado;
    f.respuestasRpc['wa_pedir_codigo'] = <Object?>[
      <String, Object?>{'codigo': 'ABC234', 'numero': '18095550100', 'vence': '2026-12-14T12:30:00Z'},
    ];
    return f;
  }

  setUp(enlacesAbiertos.clear);

  testWidgets('si el servidor dice que no está disponible, el bloque de WhatsApp no sale', (tester) async {
    prepararReal(conWa(estadoWa(disponible: false)));
    await abrir(tester, '/como-te-avisamos');
    expect(find.text('Conectar WhatsApp'), findsNothing);
    expect(find.textContaining('Quiero recibir los avisos de mi san por WhatsApp'), findsNothing);
    expect(find.text('Los avisos por WhatsApp todavía no están disponibles.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en Perfil, «Avisos por WhatsApp» abre su pantalla con el bloque de WhatsApp', (tester) async {
    prepararReal(conWa(estadoWa()));
    await abrir(tester, '/perfil');
    await tester.ensureVisible(find.text('Avisos por WhatsApp'));
    await tester.tap(find.text('Avisos por WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Avisos por WhatsApp'), findsOneWidget);
    expect(find.text('Conectar WhatsApp'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin conectar: el botón está apagado hasta marcar la casilla; pide el código y muestra los dos pasos',
      (tester) async {
    final ServidorFalso f = conWa(estadoWa());
    prepararReal(f);
    await abrir(tester, '/como-te-avisamos');
    expect(find.text('Quiero recibir los avisos de mi san por WhatsApp. Puedo quitarlos cuando quiera.'),
        findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Conectar WhatsApp')).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Conectar WhatsApp'));
    await tester.pumpAndSettle();
    expect(veces(f, 'wa_pedir_codigo'), 1);
    expect(find.text('1. Envía el mensaje que se abre en WhatsApp.'), findsOneWidget);
    expect(find.text('2. MiSan te pregunta si quieres conectar. Toca el botón para compartir tu número (o responde SÍ).'), findsOneWidget);
    expect(find.text('Tu código: ABC234 · vale 30 minutos'), findsOneWidget);
    // Abrir WhatsApp va en un segundo toque (Safari no deja abrir ventanas después de esperar al servidor).
    expect(enlacesAbiertos, isEmpty);
    await tester.tap(find.text('Abrir WhatsApp'));
    await tester.pump();
    expect(enlacesAbiertos, <String>[
      'https://wa.me/18095550100?text=${Uri.encodeComponent('Quiero recibir los avisos de MiSan. Mi código es ABC234')}',
    ]);
    await cerrar(tester);
  });

  testWidgets('al volver: «Falta un paso» y luego «Conectado al WhatsApp que termina en 1234.»', (tester) async {
    final ServidorFalso f = conWa(estadoWa());
    prepararReal(f);
    await abrir(tester, '/como-te-avisamos');
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Conectar WhatsApp'));
    await tester.pumpAndSettle();
    f.respuestasRpc['wa_estado'] = estadoWa(esperando: true);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.text('Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).'), findsOneWidget);
    f.respuestasRpc['wa_estado'] = estadoWa(vinculado: true, termina: '1234');
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.text('Conectado al WhatsApp que termina en 1234.'), findsOneWidget);
    expect(find.text('Quitar'), findsOneWidget);
    expect(find.text('Conectar WhatsApp'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('conectado: «Quitar» pide confirmar; «No» no hace nada y «Sí, quitar» llama wa_quitar', (tester) async {
    final ServidorFalso f = conWa(estadoWa(vinculado: true, termina: '1234'));
    prepararReal(f);
    await abrir(tester, '/como-te-avisamos');
    expect(find.text('Conectado al WhatsApp que termina en 1234.'), findsOneWidget);
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Quitar los avisos por WhatsApp?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(veces(f, 'wa_quitar'), 0);
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'wa_quitar') f.respuestasRpc['wa_estado'] = estadoWa();
    };
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, quitar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'wa_quitar'), 1);
    expect(find.text('Conectar WhatsApp'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el tope de códigos del día se dice con su texto; sin conexión también', (tester) async {
    final ServidorFalso f = conWa(estadoWa());
    prepararReal(f);
    await abrir(tester, '/como-te-avisamos');
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    f.fallarCon(ErrorDeServidor('Ya pediste 10 códigos hoy. Intenta mañana.'));
    await tester.tap(find.widgetWithText(FilledButton, 'Conectar WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Ya pediste 10 códigos hoy. Intenta mañana.'), findsOneWidget);
    expect(find.text('Tu código: ABC234 · vale 30 minutos'), findsNothing);
    f.fallarCon(ErrorDeServidor('Sin conexión.', sinRed: true));
    await tester.tap(find.widgetWithText(FilledButton, 'Conectar WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión.'), findsOneWidget);
    await cerrar(tester);
  });

  test('el mensaje y el enlace de conexión están bien codificados', () {
    expect(mensajeDeConexionWa('ABC234'), 'Quiero recibir los avisos de MiSan. Mi código es ABC234');
    expect(urlDeConexionWa('18095550100', 'ABC234'),
        'https://wa.me/18095550100?text=Quiero%20recibir%20los%20avisos%20de%20MiSan.%20Mi%20c%C3%B3digo%20es%20ABC234');
  });

  // ---------- quien organiza ----------

  ServidorFalso conSan({required bool organizo}) {
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: organizo ? 'p-1' : 'p-2', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: organizo ? 'organizadora' : 'miembro'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1, rol: organizo ? 'miembro' : 'organizadora'),
      filaMiembro('m-3', 's-1', 'p-3', 'Carlos Ruiz', 1),
      filaMiembro('m-4', 's-1', null, 'Dora Sosa', 1, estado: 'invitado'),
    ];
    return f;
  }

  testWidgets('quien organiza ve «N de M personas reciben avisos por WhatsApp»', (tester) async {
    final ServidorFalso f = conSan(organizo: true);
    f.respuestasRpc['wa_san_resumen'] = <String, Object?>{'activo': true, 'vinculados': 3, 'con_app': 4};
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    expect(find.text('3 de 4 personas reciben avisos por WhatsApp'), findsOneWidget);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'wa_san_resumen').$2,
        <String, Object?>{'p_san': 's-1'});
    await cerrar(tester);
  });

  testWidgets('la línea no sale si no está activo, si falla, ni a quien no organiza', (tester) async {
    final ServidorFalso a = conSan(organizo: true);
    a.respuestasRpc['wa_san_resumen'] = <String, Object?>{'activo': false, 'vinculados': 0, 'con_app': 4};
    prepararReal(a);
    await abrir(tester, '/san/s-1');
    expect(find.textContaining('reciben avisos por WhatsApp'), findsNothing);
    await cerrar(tester);

    final ServidorFalso b = conSan(organizo: true);
    b.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'wa_san_resumen') throw ErrorDeServidor('sin_acceso');
    };
    prepararReal(b);
    await abrir(tester, '/san/s-1');
    expect(find.textContaining('reciben avisos por WhatsApp'), findsNothing);
    await cerrar(tester);

    final ServidorFalso c = conSan(organizo: false);
    c.respuestasRpc['wa_san_resumen'] = <String, Object?>{'activo': true, 'vinculados': 3, 'con_app': 4};
    prepararReal(c);
    await abrir(tester, '/san/s-1');
    expect(find.textContaining('reciben avisos por WhatsApp'), findsNothing);
    expect(c.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'wa_san_resumen'), isEmpty);
    await cerrar(tester);
  });

  test('el aviso de privacidad dice que los mensajes viajan por WhatsApp (Meta)', () {
    expect(textoAvisoDePrivacidad,
        contains('Si vinculas tu WhatsApp, MiSan usa tu número solo para mandarte los avisos de tu san. Esos mensajes viajan por WhatsApp (Meta).'));
  });
}
