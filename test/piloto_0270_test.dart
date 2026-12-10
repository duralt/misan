import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/calculadora.dart' show DatosCalculadora;
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/caja_negra.dart';
import 'package:misan/real/celular_propio.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/version/version.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.27.0: arreglos del enjambre (A–D), registro con celular, «¿Cómo vas a cobrar?» y pagar según la forma.
void main() {
  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  void telefono(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('la versión es la 0.27.0', (tester) async {
    expect(versionCompilada, '0.27.0+104');
  });

  // ---------- A. un enlace externo se abre una sola vez ----------

  testWidgets('A: «Enviar por WhatsApp» de «Invita con el enlace» con doble toque abre una sola ventana', (tester) async {
    enlacesAbiertos.clear();
    telefono(tester);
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
    claveNavegador.currentState!.pushNamed('/llenar', arguments: sanPorId('s-9'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Con un enlace'));
    await tester.pumpAndSettle();
    final VoidCallback alTocar =
        tester.widget<InkWell>(find.ancestor(of: find.text('Enviar por WhatsApp'), matching: find.byType(InkWell)).first).onTap!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.length, 1);
    await cerrar(tester);
  });

  // ---------- B. «Nuevo san» desde la calculadora se guarda de una vez ----------

  testWidgets('B: abrir «Nuevo san» con 10 y RD\$1,000 de la calculadora y recargar los conserva', (tester) async {
    telefono(tester);
    prepararReal(servidorConSesion());
    final AlmacenEnMemoria alm = AlmacenEnMemoria();
    cajaNegra.almacen = alm;
    addTearDown(() => cajaNegra.almacen = const AlmacenNulo());
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/nuevo',
        arguments: DatosCalculadora(
            numeros: 10, cuota: 1000, frecuencia: Frecuencia.mensual, primerCobro: DateTime(2030, 3, 15), comision: 0));
    await tester.pumpAndSettle();
    // Sin tocar nada, ya quedó guardado.
    final String guardado = alm.leer(claveBorradorNuevo) ?? '';
    expect(guardado, isNotEmpty);
    final Map<String, Object?> campos = (jsonDecode(guardado) as Map<String, Object?>)['campos'] as Map<String, Object?>;
    expect(campos['cuota'], '1000');
    expect(campos['participantes'], 10);
    // «Recargar»: la página se va sin cerrar nada a propósito.
    await cerrar(tester);
    alm.guardar(claveBorradorNuevo, guardado);
    prepararReal(servidorConSesion());
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/nuevo', arguments: restaurarNuevoSan);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((Widget w) => w is TextField && w.controller?.text == '1000'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- C. «Ya pagados» ----------

  Map<String, Object?> pago(String id, String estado, {String? revisado, String fecha = 'f-1'}) => <String, Object?>{
        'id': id,
        'fecha_id': fecha,
        'de_miembro_id': 'm-2',
        'para_miembro_id': 'm-1',
        'tipo': 'cuota',
        'monto': 1000,
        'estado': estado,
        'captura_path': null,
        'enviado': '2030-01-10T09:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
        'revisado': revisado,
        'anotado_por': null,
      };

  testWidgets('C: mi pago confirmado sale en «Ya pagados» y abre el recibo; el enviado no sale', (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['pagos'] = <Map<String, Object?>>[
      pago('ab12cd34-0000-4000-8000-000000000001', 'confirmado',
          revisado: DateTime(2030, 1, 10, 15, 5).toUtc().toIso8601String()),
      pago('ef56ab78-0000-4000-8000-000000000002', 'enviado', fecha: 'f-2'),
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/pagos'));
    await tester.pumpAndSettle();
    expect(find.text('Ya pagados'), findsOneWidget);
    expect(
        find.text('San de ejemplo · Cuota del ${fechaCorta(DateTime(2030, 1, 15))}: RD\$1,000 · '
            'Confirmado el ${fechaCorta(DateTime(2030, 1, 10))}'),
        findsOneWidget);
    expect(find.textContaining('Cuota del ${fechaCorta(DateTime(2030, 2, 15))}'), findsNothing);
    await tester.tap(find.text('Ver recibo'));
    await tester.pumpAndSettle();
    expect(find.text('Recibo N.º AB12CD34'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('C: sin pagos confirmados no hay sección «Ya pagados»', (tester) async {
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'enviado')];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/pagos'));
    await tester.pumpAndSettle();
    expect(find.text('Ya pagados'), findsNothing);
    await cerrar(tester);
  });

  // ---------- D. san lleno: el rechazo se ve ----------

  testWidgets('D: el rechazo por san lleno se ve arriba, como texto accesible, con «Volver a Inicio»', (tester) async {
    final SemanticsHandle semantica = tester.ensureSemantics();
    telefono(tester);
    const String mensaje = 'Este san es de 3 personas y ya están completas';
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'igual',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 3,
        'organizadora': 'Berta Luna',
        'lugares_libres': 1,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      },
    ];
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'unirse_con_clave') throw ErrorDeServidor(mensaje);
    };
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(find.text(mensaje), findsOneWidget);
    expect(tester.getSemantics(find.text(mensaje)).label, contains(mensaje));
    expect(find.text('Volver a Inicio'), findsOneWidget);
    // Sigue en la invitación.
    expect(find.text('Invitación'), findsOneWidget);
    await tester.tap(find.text('Volver a Inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Invitación'), findsNothing);
    semantica.dispose();
    await cerrar(tester);
  });

  // ---------- 1. registro con celular obligatorio ----------

  Map<String, Object?> invitacionGeneral() => <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'igual',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta Luna',
        'lugares_libres': 3,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      };

  List<Map<String, Object?>> llamadas(ServidorFalso f, String fn) => <Map<String, Object?>>[
        for (final (String, Map<String, Object?>) d in f.datosRpc)
          if (d.$1 == fn) d.$2,
      ];

  testWidgets('registro: «Tus datos» pide el celular y no deja seguir sin él', (tester) async {
    celularPropio.limpiar();
    telefono(tester);
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    f.respuestasRpc['mi_celular'] = <Object?>[];
    f.respuestasRpc['guardar_mi_telefono'] = '+18095550123';
    f.demora = const Duration(milliseconds: 50);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana');
    await tester.enterText(find.widgetWithText(TextField, 'Apellido'), 'Pérez');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Tu celular personal'), findsOneWidget);
    // Sin celular el botón no hace nada.
    await tester.tap(find.text('Continuar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(f.llamadas.where((String l) => l.startsWith('cambiar')), isEmpty);
    expect(llamadas(f, 'guardar_mi_telefono'), isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Tu celular personal'), '8095550123');
    await tester.pump();
    final VoidCallback alPulsar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Continuar')).onPressed!;
    alPulsar();
    alPulsar();
    await tester.pumpAndSettle();
    expect(llamadas(f, 'guardar_mi_telefono'), <Map<String, Object?>>[
      <String, Object?>{'p_telefono': '+18095550123'},
    ]);
    expect(f.tablas['personas']!.first['nombre'], 'Ana');
    await cerrar(tester);
  });

  testWidgets('registro: quien ya tiene celular no lo ve', (tester) async {
    celularPropio.limpiar();
    telefono(tester);
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    f.respuestasRpc['mi_celular'] = <Object?>[
      <String, Object?>{'telefono': '+18095550123', 'validado': false},
    ];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Tu celular personal'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('aceptar una invitación sin celular: lo pide primero y es obligatorio', (tester) async {
    celularPropio.limpiar();
    telefono(tester);
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['mi_celular'] = <Object?>[];
    f.respuestasRpc['guardar_mi_telefono'] = '+18095550123';
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionGeneral()];
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/u/ABCDEFGH'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Antes de seguir, tu celular'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar y seguir')).onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Tu celular personal'), '8095550123');
    await tester.pump();
    await tester.tap(find.text('Guardar y seguir'));
    await tester.pumpAndSettle();
    expect(llamadas(f, 'guardar_mi_telefono'), <Map<String, Object?>>[
      <String, Object?>{'p_telefono': '+18095550123'},
    ]);
    // Ya con celular, sigue la confirmación de siempre.
    expect(find.text('Sí, entrar'), findsOneWidget);
    await cerrar(tester);
  });
}
