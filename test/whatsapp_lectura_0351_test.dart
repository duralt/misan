import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.35.1: cada texto del bloque de WhatsApp es su propio nodo de lectura, con su etiqueta EXACTA
/// (el robot de Safari y VoiceOver leen el árbol de semántica, no lo que se ve).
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

  Map<String, Object?> estadoWa({bool vinculado = false, bool esperando = false, String? termina}) =>
      <String, Object?>{
        'disponible': true,
        'vinculado': vinculado,
        'esperando_confirmacion': esperando,
        'termina_en': termina,
        'desde': null,
      };

  ServidorFalso conWa(Map<String, Object?> estado) {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['wa_estado'] = estado;
    f.respuestasRpc['wa_pedir_codigo'] = <Object?>[
      <String, Object?>{'codigo': 'ABC234', 'numero': '18095550100', 'vence': '2026-12-14T12:30:00Z'},
    ];
    return f;
  }

  void etiquetaExacta(WidgetTester tester, String texto) {
    expect(tester.getSemantics(find.text(texto)).label, texto, reason: texto);
  }

  testWidgets('con el código pedido: los dos pasos y el código se leen cada uno por su cuenta', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    prepararReal(conWa(estadoWa()));
    await abrir(tester, '/como-te-avisamos');
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Conectar WhatsApp'));
    await tester.pumpAndSettle();
    etiquetaExacta(tester, '1. Envía el mensaje que se abre en WhatsApp.');
    etiquetaExacta(tester, '2. MiSan te pregunta si quieres conectar. Toca el botón para compartir tu número (o responde SÍ).');
    etiquetaExacta(tester, 'Tu código: ABC234 · vale 30 minutos');
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('esperando el SÍ: «Falta un paso» se lee solo', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    prepararReal(conWa(estadoWa(esperando: true)));
    await abrir(tester, '/como-te-avisamos');
    etiquetaExacta(tester, 'Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).');
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('conectado: «Conectado al WhatsApp que termina en 1234.» se lee solo', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    prepararReal(conWa(estadoWa(vinculado: true, termina: '1234')));
    await abrir(tester, '/como-te-avisamos');
    etiquetaExacta(tester, 'Conectado al WhatsApp que termina en 1234.');
    await cerrar(tester);
    h.dispose();
  });

  testWidgets('la línea de quien organiza se lee sola en la pantalla del san', (tester) async {
    final SemanticsHandle h = tester.ensureSemantics();
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(estado: 'formando', organizadoraId: 'p-1', medios: false));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-2', 's-1', 'p-2', 'Berta Luna', 1),
      filaMiembro('m-3', 's-1', 'p-3', 'Carlos Ruiz', 1),
      filaMiembro('m-4', 's-1', null, 'Dora Sosa', 1, estado: 'invitado'),
    ];
    f.respuestasRpc['wa_san_resumen'] = <String, Object?>{'activo': true, 'vinculados': 3, 'con_app': 4};
    prepararReal(f);
    await abrir(tester, '/san/s-1');
    etiquetaExacta(tester, '3 de 4 personas reciben avisos por WhatsApp');
    await cerrar(tester);
    h.dispose();
  });
}
