import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/paises.dart' show celularBonito;
import 'package:misan/pantallas/real/avisos_real.dart' show destinoDeAviso;
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/pantallas/real/division_real.dart' show textoDeInvitacionDivision;
import 'package:misan/real/divisiones_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/version/version.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.26.0: «Dividir mi número» en modo real, con el servidor falso (contrato DB33 + DB34).
/// En el san de ejemplo: Berta Luna (organiza), Ana (la sesión, 1 número, m-2), Carlos y Dora (½ cada uno).
void main() {
  const String clave = 'ABCD-EFGH-JKLM';
  const String enlace = 'https://duralt.github.io/misan/beta/#/d/ABCDEFGHJKLM';

  Map<String, Object?> division({
    String estado = 'esperando',
    String papel = 'divido',
    bool responder = false,
    bool aprobar = false,
    bool cancelar = true,
    bool pagar = false,
    bool empezado = false,
    int? monto,
    int? devuelto,
    int? falta,
    bool conClave = true,
  }) =>
      <String, Object?>{
        'id': 'd-1',
        'san_id': 's-1',
        'san_nombre': 'San de ejemplo',
        'san_empezado': empezado,
        'estado': estado,
        'de_miembro_id': 'm-2',
        'de_nombre': 'Ana',
        'para_nombre': papel == 'me_invitan' ? null : 'Elsa Mota',
        'para_telefono': papel == 'me_invitan' ? null : '+18095550123',
        'numeros': 0.5,
        'numeros_quedan': 0.5,
        'cuota_a': 500,
        'cuota_b': 500,
        'llega_a': 1000,
        'llega_b': 1000,
        'fecha_cobro': '2030-02-15',
        'monto': monto,
        'devuelto': devuelto,
        'falta': falta,
        'acepta_persona': null,
        'acepta_organiza': null,
        'mi_papel': papel,
        'puedo_responder': responder,
        'puedo_aprobar': aprobar,
        'puedo_cancelar': cancelar,
        'puedo_pagar': pagar,
        'creada': '2026-12-09T10:00:00Z',
        'resuelta': null,
        'clave': conClave ? clave : null,
      };

  ServidorFalso conDivisiones(List<Map<String, Object?>> filas) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_divisiones'] = filas;
    return f;
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    enlacesAbiertos.clear();
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed(ruta);
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  List<Map<String, Object?>> llamadas(ServidorFalso f, String fn) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == fn) d.$2,
      ];

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Dos toques seguidos al mismo botón: la acción tiene que salir una sola vez.
  Future<void> dobleToque(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    final Widget w = tester.widget(f);
    final VoidCallback? alPulsar = w is FilledButton
        ? w.onPressed
        : w is TextButton
            ? w.onPressed
            : w is OutlinedButton
                ? w.onPressed
                : null;
    alPulsar!();
    alPulsar();
    await tester.pumpAndSettle();
    // El servidor falso demora: se espera su respuesta y lo que sigue.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  testWidgets('la versión es la 0.26.0', (tester) async {
    expect(versionCompilada, '0.27.0+104');
  });

  test('el enlace de la división y el mensaje de WhatsApp', () {
    expect(enlaceDeDivision('abcd-efgh-jklm'), enlace);
    expect(rutaDelEnlace('/d/ABCDEFGHJKLM'), '/d/ABCDEFGHJKLM');
    final DivisionReal d = DivisionReal.deFila(division());
    expect(textoDeInvitacionDivision(d, enlace),
        'Ana te invita a llevar la mitad de su número en el san “San de ejemplo” de MiSan. '
        'Entra con este enlace para ver y responder: $enlace');
  });

  test('los avisos de división abren la división', () {
    AvisoReal aviso(String tipo, {String? division}) => AvisoReal.deFila(<String, Object?>{
          'id': 'a-1',
          'tipo': tipo,
          'texto': 'Algo',
          'datos': <String, Object?>{'san_id': 's-1', if (division != null) 'division_id': division},
          'leida': false,
          'creada': '2026-12-09T10:00:00Z',
        })!;
    expect(destinoDeAviso(aviso('division_pedida', division: 'd-1'), sanEsMio: false)?.ruta, '/division/d-1');
    expect(destinoDeAviso(aviso('division_aceptada', division: 'd-1'), sanEsMio: true)?.ruta, '/division/d-1');
    expect(destinoDeAviso(aviso('pago_enviado', division: 'd-1'), sanEsMio: true)?.ruta, '/division/d-1');
    expect(destinoDeAviso(aviso('pago_enviado'), sanEsMio: true)?.ruta, '/validar');
  });

  testWidgets('pedir: una llamada con nombre, celular E.164 y números; luego el enlace por WhatsApp', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[]);
    f.respuestasRpc['pedir_division'] = 'd-1';
    f.demora = const Duration(milliseconds: 100);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'pedir_division') f.respuestasRpc['mis_divisiones'] = <Map<String, Object?>>[division()];
    };
    await abrir(tester, f, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dividir mi número'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre de la otra persona'), 'Elsa Mota');
    await tester.enterText(find.widgetWithText(TextField, 'Celular'), '8095550123');
    await tester.pumpAndSettle();
    await dobleToque(tester, find.widgetWithText(FilledButton, 'Pedir la división'));
    expect(llamadas(f, 'pedir_division'), <Map<String, Object?>>[
      <String, Object?>{'p_san': 's-1', 'p_nombre': 'Elsa Mota', 'p_telefono': '+18095550123', 'p_numeros': 0.5},
    ]);
    // La pantalla de la división, con el enlace.
    expect(find.text('Enviarle el enlace por WhatsApp'), findsOneWidget);
    expect(find.text('Copiar el enlace'), findsOneWidget);
    expect(
        find.text('Elsa tiene que abrir este enlace con su cuenta de MiSan para aceptar. '
            'Después lo aprueba quien organiza (Berta).'),
        findsOneWidget);
    await tocar(tester, find.text('Enviarle el enlace por WhatsApp'));
    expect(enlacesAbiertos.length, 1);
    final Uri u = Uri.parse(enlacesAbiertos.single);
    expect(u.host, 'wa.me');
    expect(u.path, '/18095550123');
    expect(u.queryParameters['text'],
        'Ana te invita a llevar la mitad de su número en el san “San de ejemplo” de MiSan. '
        'Entra con este enlace para ver y responder: $enlace');
    await cerrar(tester);
  });

  testWidgets('con una división abierta el menú dice «División en espera» y la abre', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[division()]);
    await abrir(tester, f, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Dividir mi número'), findsNothing);
    await tester.tap(find.text('División en espera'));
    await tester.pumpAndSettle();
    expect(find.text('Esperando que Elsa abra el enlace y acepte.'), findsWidgets);
    expect(find.text('Enviarle el enlace por WhatsApp'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('abrir /d/<clave> con sesión: ver_division y «Aceptar» una sola vez', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[]);
    f.respuestasRpc['ver_division'] = <Map<String, Object?>>[division(papel: 'me_invitan', responder: true, cancelar: false)];
    f.respuestasRpc['responder_division_con_clave'] = 'aceptada_por_persona';
    f.demora = const Duration(milliseconds: 100);
    await abrir(tester, f, '/d/ABCDEFGHJKLM');
    expect(llamadas(f, 'ver_division'), <Map<String, Object?>>[
      <String, Object?>{'p_clave': 'ABCDEFGHJKLM'},
    ]);
    expect(find.text('Ana te invita a llevar la mitad de su número.'), findsOneWidget);
    expect(find.text('Aceptar'), findsOneWidget);
    expect(find.text('No aceptar'), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(FilledButton, 'Aceptar'));
    expect(llamadas(f, 'responder_division_con_clave'), <Map<String, Object?>>[
      <String, Object?>{'p_clave': 'ABCDEFGHJKLM', 'p_acepta': true},
    ]);
    expect(find.text('Listo: aceptaste. Falta que quien organiza lo apruebe.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«No aceptar» llama con false', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[]);
    f.respuestasRpc['ver_division'] = <Map<String, Object?>>[division(papel: 'me_invitan', responder: true, cancelar: false)];
    f.respuestasRpc['responder_division_con_clave'] = 'no_aceptada';
    await abrir(tester, f, '/d/ABCDEFGHJKLM');
    await tocar(tester, find.widgetWithText(OutlinedButton, 'No aceptar'));
    expect(llamadas(f, 'responder_division_con_clave'), <Map<String, Object?>>[
      <String, Object?>{'p_clave': 'ABCDEFGHJKLM', 'p_acepta': false},
    ]);
    await cerrar(tester);
  });

  testWidgets('clave mala: el texto fijo y sin botones', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[]);
    f.respuestasRpc['ver_division'] = <Map<String, Object?>>[];
    await abrir(tester, f, '/d/XXXXXXXXXXXX');
    expect(find.text('Ese enlace de división no existe o ya no sirve.'), findsOneWidget);
    expect(find.text('Aceptar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('un error al aceptar se ve tal cual y se puede volver a intentar', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[]);
    f.respuestasRpc['ver_division'] = <Map<String, Object?>>[division(papel: 'me_invitan', responder: true, cancelar: false)];
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'responder_division_con_clave') throw ErrorDeServidor('Esa persona ya está en este san.');
    };
    await abrir(tester, f, '/d/ABCDEFGHJKLM');
    await tocar(tester, find.widgetWithText(FilledButton, 'Aceptar'));
    expect(find.text('Esa persona ya está en este san.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Aceptar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin sesión: el enlace queda pendiente y se pide entrar', (tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    divisionPendiente = null;
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/d/ABCDEFGHJKLM'));
    await tester.pumpAndSettle();
    expect(divisionPendiente, 'ABCDEFGHJKLM');
    expect(find.text('Entra con tu cuenta de MiSan para ver esta división y responder.'), findsOneWidget);
    expect(llamadas(f, 'ver_division'), isEmpty);
    divisionPendiente = null;
    await cerrar(tester);
  });

  testWidgets('con un enlace pendiente, al entrar a Inicio se abre la división', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[]);
    f.respuestasRpc['ver_division'] = <Map<String, Object?>>[division(papel: 'me_invitan', responder: true, cancelar: false)];
    divisionPendiente = 'ABCDEFGHJKLM';
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(divisionPendiente, isNull);
    expect(llamadas(f, 'ver_division'), <Map<String, Object?>>[
      <String, Object?>{'p_clave': 'ABCDEFGHJKLM'},
    ]);
    expect(find.text('Ana te invita a llevar la mitad de su número.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('organizo: la tarjeta con el celular, Aprobar y No aprobar (doble toque = una llamada)', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'aceptada_por_persona', papel: 'organizo', aprobar: true, cancelar: false),
    ]);
    f.demora = const Duration(milliseconds: 100);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Divisiones'), findsOneWidget);
    expect(find.textContaining(celularBonito('+18095550123')), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(FilledButton, 'Aprobar'));
    expect(llamadas(f, 'responder_division'), <Map<String, Object?>>[
      <String, Object?>{'p_division': 'd-1', 'p_acepta': true},
    ]);
    await dobleToque(tester, find.widgetWithText(TextButton, 'No aprobar'));
    expect(llamadas(f, 'responder_division').last, <String, Object?>{'p_division': 'd-1', 'p_acepta': false});
    expect(llamadas(f, 'responder_division').length, 2);
    await cerrar(tester);
  });

  testWidgets('quien divide: «Cancelar la división» llama una vez a cancelar_division', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[division()]);
    f.demora = const Duration(milliseconds: 100);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Esperando que Elsa abra el enlace y acepte.'), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(TextButton, 'Cancelar la división'));
    expect(llamadas(f, 'cancelar_division'), <Map<String, Object?>>[
      <String, Object?>{'p_division': 'd-1'},
    ]);
    await cerrar(tester);
  });

  testWidgets('un error del servidor se ve tal cual, la división sigue y se relee', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'aceptada_por_persona', papel: 'organizo', aprobar: true, cancelar: false),
    ]);
    await abrir(tester, f, '/san/s-1');
    final int antes = llamadas(f, 'mis_divisiones').length;
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'responder_division') throw ErrorDeServidor('No se pudo aplicar: el san ya no tiene lugar');
    };
    await tocar(tester, find.widgetWithText(FilledButton, 'Aprobar'));
    expect(find.text('No se pudo aplicar: el san ya no tiene lugar'), findsOneWidget);
    expect(llamadas(f, 'mis_divisiones').length, greaterThan(antes));
    expect(find.widgetWithText(FilledButton, 'Aprobar'), findsOneWidget);
    expect(find.text('No aprobar'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('resuelta: sin botones', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'cancelada', cancelar: false),
    ]);
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Se canceló la división.'), findsOneWidget);
    expect(find.text('Cancelar la división'), findsNothing);
    expect(find.text('Aprobar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('san empezado: quien entra paga lo que falta con «Ya pagué» (una llamada)', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'por_devolver', papel: 'me_invitan', cancelar: false, pagar: true, empezado: true,
          monto: 1000, devuelto: 0, falta: 500),
    ]);
    f.demora = const Duration(milliseconds: 100);
    await abrir(tester, f, '/division/d-1');
    expect(find.text('Le mandas RD\$500'), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(FilledButton, 'Ya pagué'));
    expect(llamadas(f, 'pagar_devolucion_division'), <Map<String, Object?>>[
      <String, Object?>{'p_division': 'd-1', 'p_monto': 500, 'p_captura_path': null},
    ]);
    await cerrar(tester);
  });

  testWidgets('quien divide confirma el pago con «Me llegó» (revisar_pago)', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'por_devolver', empezado: true, monto: 1000, devuelto: 0, falta: 500),
    ]);
    f.tablas['pagos'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'g-1',
        'fecha_id': 'f-2',
        'de_miembro_id': 'm-4',
        'para_miembro_id': 'm-2',
        'tipo': 'devolucion',
        'monto': 500,
        'estado': 'enviado',
        'captura_path': null,
        'enviado': '2030-02-10T10:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
        'division_id': 'd-1',
        'anotado_por': null,
        'revisado': null,
      },
    ];
    f.demora = const Duration(milliseconds: 100);
    await abrir(tester, f, '/division/d-1');
    expect(find.text('Dora dice que pagó RD\$500.'), findsOneWidget);
    await dobleToque(tester, find.widgetWithText(FilledButton, 'Me llegó'));
    expect(llamadas(f, 'revisar_pago').length, 1);
    expect(llamadas(f, 'revisar_pago').single['p_pago'], 'g-1');
    expect(llamadas(f, 'revisar_pago').single['p_estado'], 'confirmado');
    await cerrar(tester);
  });

  testWidgets('montos nulos: el texto de la cuenta y nada de pagar', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'por_devolver', papel: 'me_invitan', cancelar: false, pagar: true, empezado: true),
    ]);
    await abrir(tester, f, '/division/d-1');
    expect(
        find.text('La cuenta de lo que hay que devolver no da pesos enteros; pídele a quien organiza que lo revise.'),
        findsOneWidget);
    expect(find.text('Ya pagué'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('Inicio: «Te toca» tiene una fila por división que espera mi respuesta', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[
      division(estado: 'aceptada_por_persona', papel: 'organizo', aprobar: true, cancelar: false),
    ]);
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(find.text('División de número en San de ejemplo: falta tu respuesta'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('si el servidor no tiene mis_divisiones no hay nada visible', (tester) async {
    final ServidorFalso f = conDivisiones(<Map<String, Object?>>[division()]);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'mis_divisiones') throw ErrorDeServidor('no existe', funcionNoExiste: true);
    };
    await abrir(tester, f, '/san/s-1');
    expect(find.text('Divisiones'), findsNothing);
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Dividir mi número'), findsNothing);
    expect(find.text('División en espera'), findsNothing);
    await cerrar(tester);
  });
}
