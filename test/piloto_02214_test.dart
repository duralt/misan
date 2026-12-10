import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/armar.dart';
import 'package:misan/pantallas/real/llenar_san_real.dart' show codigoBonito;
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.14: al crear un san, lo primero es elegir cómo llenarlo (enlace o a mano). Siempre con Inicio debajo.
void main() {
  Future<ServidorFalso> abrir(WidgetTester tester, String ruta, {bool conSan = true}) async {
    enlacesAbiertos.clear();
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ServidorFalso f = servidorConSesion();
    f.tablas['sanes']!.add(filaSan(
        id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 3, numerosPorFecha: 1, tope: null,
        cuota: 500, medios: false, estado: 'formando', organizadoraId: 'p-1'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
    ];
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    if (ruta == '/llenar' || ruta == '/invita-enlace') {
      claveNavegador.currentState!.pushNamed(ruta, arguments: sanPorId('s-9'));
    } else {
      claveNavegador.currentState!.pushNamed(ruta);
    }
    await tester.pumpAndSettle();
    return f;
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String fn) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == fn).length;

  VoidCallback alTocarOpcion(WidgetTester tester, String texto) =>
      tester.widget<InkWell>(find.ancestor(of: find.text(texto), matching: find.byType(InkWell)).first).onTap!;

  testWidgets('la pantalla de elegir trae los dos textos exactos', (tester) async {
    await abrir(tester, '/llenar');
    expect(find.text('¿Cómo vas a llenar tu san?'), findsOneWidget);
    expect(find.text('Enlace general del san'), findsOneWidget);
    expect(find.text('Mandas un enlace y cada persona entra sola al san.'), findsOneWidget);
    expect(find.text('Las llevo yo'), findsOneWidget);
    expect(find.text('Escribes sus nombres y armas las fechas tú.'), findsOneWidget);
    expect(find.text('Puedes usar las dos formas: después también podrás invitar o agregar.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Las llevo yo» abre Armar; doble toque = una sola navegación', (tester) async {
    await abrir(tester, '/llenar');
    final VoidCallback alTocar = alTocarOpcion(tester, 'Las llevo yo');
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(find.byType(PantallaArmar), findsOneWidget);
    expect(find.text('Armar el san'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Con un enlace» enciende la entrada una vez y enseña el enlace con WhatsApp y copiar', (tester) async {
    final ServidorFalso f = await abrir(tester, '/llenar');
    final VoidCallback alTocar = alTocarOpcion(tester, 'Enlace general del san');
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(veces(f, 'cambiar_entran_solos'), 1);
    expect(f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == 'cambiar_entran_solos').$2,
        <String, Object?>{'p_san': 's-9', 'p_si': true});
    expect(find.text('Invita con el enlace'), findsOneWidget);
    final String enlace = enlaceDelSan('s-9');
    expect(enlace, startsWith('https://duralt.github.io/misan/beta/#/u/'));
    expect(find.text(codigoBonito(enlace)), findsOneWidget);
    // El enlace queda a la vista y se puede seleccionar, debajo del botón de copiar.
    expect(find.text(enlace), findsOneWidget);
    expect(find.textContaining('Cada persona que entre con el enlace queda en el san. Te avisamos cuando alguien entre. Caben '),
        findsOneWidget);
    await tester.tap(find.text('Enviar por WhatsApp'));
    await tester.pumpAndSettle();
    final String url = enlacesAbiertos.single;
    expect(url, startsWith('https://wa.me/?text='));
    final String texto = Uri.parse(url).queryParameters['text']!;
    expect(texto, contains('San de prueba'));
    expect(texto, contains('RD\$500'));
    expect(texto, contains(enlace));
    // Copiar copia el mismo enlace.
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.text('Copiar el mensaje'));
    await tester.pumpAndSettle();
    expect(copiado, texto);
    expect(copiado, contains('San de prueba'));
    expect(copiado, endsWith(enlace));
    expect(find.text('Copiamos el mensaje con el enlace.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('si falla encender: no se ve el enlace, sale «Reintentar» y funciona al reintentar', (tester) async {
    final ServidorFalso f = await abrir(tester, '/llenar');
    f.alLlamar = (String fn, Map<String, Object?> _) {
      if (fn == 'cambiar_entran_solos') throw ErrorDeServidor('No se pudo encender.');
    };
    await tester.tap(find.text('Enlace general del san'));
    await tester.pumpAndSettle();
    expect(find.text(codigoBonito(enlaceDelSan('s-9'))), findsNothing);
    expect(find.text('Enviar por WhatsApp'), findsNothing);
    expect(find.text('No se pudo encender.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    f.alLlamar = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text(codigoBonito(enlaceDelSan('s-9'))), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Ir al san» y «Atrás» llevan a la pantalla del san', (tester) async {
    await abrir(tester, '/llenar');
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(rutaVisible.value, '/san/s-9');
    await cerrar(tester);
    await abrir(tester, '/invita-enlace');
    await tester.tap(find.text('Ir al san'));
    await tester.pumpAndSettle();
    expect(rutaVisible.value, '/san/s-9');
    await cerrar(tester);
  });

  testWidgets('en Armar hay «Enlace general del san»; «Agregar personas yo» vuelve a Armar', (tester) async {
    await abrir(tester, '/san/s-9');
    final Finder ir = find.text('Agregar personas').evaluate().isNotEmpty
        ? find.text('Agregar personas')
        : find.text('Personas y fechas');
    await tester.ensureVisible(ir.first);
    await tester.pumpAndSettle();
    await tester.tap(ir.first);
    await tester.pumpAndSettle();
    expect(find.text('Armar el san'), findsOneWidget);
    await tester.tap(find.text('Enlace general del san'));
    await tester.pumpAndSettle();
    expect(find.text('Invita con el enlace'), findsOneWidget);
    await tester.tap(find.text('Agregar personas yo'));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaArmar), findsOneWidget);
    expect(find.text('Invita con el enlace'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('la hoja «Invitar a <san>» también trae «Enviar por WhatsApp»', (tester) async {
    await abrir(tester, '/san/s-9');
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar por WhatsApp'));
    await tester.pumpAndSettle();
    expect(enlacesAbiertos, isEmpty); // enciende la entrada; abrir va en el toque siguiente
    await tester.tap(find.text('Enviar por WhatsApp'));
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.single, startsWith('https://wa.me/?text='));
    expect(Uri.parse(enlacesAbiertos.single).queryParameters['text'], contains(enlaceDelSan('s-9')));
    await cerrar(tester);
  });

  testWidgets('al reabrir un san en formación no vuelve a salir la pantalla de elegir', (tester) async {
    await abrir(tester, '/san/s-9');
    expect(find.text('¿Cómo vas a llenar tu san?'), findsNothing);
    await cerrar(tester);
  });
}
