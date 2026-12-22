import 'dart:convert';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'nuevo_ayuda.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/archivos/archivos.dart' show ArchivoElegido, elegirComprobante;
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/calculadora.dart' show DatosCalculadora;
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/caja_negra.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal, fechaDePago;
import 'package:misan/real/celular_propio.dart';
import 'package:misan/real/pagos_reales.dart' show elegirComprobanteReal;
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
    expect(versionCompilada, '0.42.2+154');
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
    await tester.tap(find.text('Enlace general del san'));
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
    // Vuelve a la misma pregunta (el nombre, lo único que faltaba) y trae lo que venía de la calculadora.
    expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
    await escribirCampo(tester, 'Nombre del san', 'San de la calculadora');
    await seguirPregunta(tester);
    expect(find.text('Así queda tu san'), findsOneWidget);
    expect(find.textContaining('1,000'), findsWidgets);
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
    expect(find.bySemanticsLabel('Ya pagados'), findsOneWidget);
    // F23: la fila de siempre: la fecha de título, el san y cómo va debajo, el monto a la derecha.
    expect(find.text(fechaDePago(DateTime(2030, 1, 15))), findsOneWidget);
    expect(find.text('San de ejemplo · Confirmado el ${fechaSinDia(DateTime(2030, 1, 10))}'), findsOneWidget);
    expect(find.text('RD\$1,000'), findsOneWidget);
    expect(find.text(fechaDePago(DateTime(2030, 2, 15))), findsNothing);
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
    expect(find.bySemanticsLabel('Ya pagados'), findsNothing);
    expect(find.text('YA PAGADOS'), findsNothing);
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

  // ---------- 2. «¿Cómo vas a cobrar?» ----------

  Map<String, Object?> forma({String? valor, bool cuenta = false, bool cambiar = true}) => <String, Object?>{
        'san_id': 's-1',
        'san_nombre': 'San de ejemplo',
        'miembro_id': 'm-2',
        'forma_de_cobro': valor,
        'cuenta_completa': cuenta,
        'proximo_cobro': '2030-02-15',
        'puedo_cambiar': cambiar,
      };

  ServidorFalso conFormas(List<Map<String, Object?>> filas) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_formas_de_cobro'] = filas;
    return f;
  }

  Future<void> abrirRuta(WidgetTester tester, ServidorFalso f, String ruta) async {
    telefono(tester);
    enlacesAbiertos.clear();
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed(ruta);
    await tester.pumpAndSettle();
  }

  VoidCallback alTocarTexto(WidgetTester tester, String texto) =>
      tester.widget<InkWell>(find.ancestor(of: find.text(texto), matching: find.byType(InkWell)).first).onTap!;

  const String textoPregunta = '¿Cómo vas a cobrar?';

  testWidgets('forma nula en un san que anda: pantalla obligatoria con sus textos y solo «Volver a Inicio»', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma()]);
    await abrirRuta(tester, f, '/san/s-1');
    expect(find.text(textoPregunta), findsOneWidget);
    expect(find.text('En San de ejemplo, tu turno es el ${fechaLarga(DateTime(2030, 2, 15))} de 2030. Los demás necesitan saber cómo pagarte.'),
        findsOneWidget);
    expect(find.text('Por transferencia o depósito'), findsOneWidget);
    expect(find.text('Te pagan a tu cuenta y te mandan el comprobante.'), findsOneWidget);
    expect(find.text('En efectivo'), findsOneWidget);
    expect(find.text('Te entregan el dinero en la mano.'), findsOneWidget);
    expect(find.byTooltip('Volver'), findsNothing);
    await tester.tap(find.text('Volver a Inicio'));
    await tester.pumpAndSettle();
    expect(find.text(textoPregunta), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con la forma ya elegida, o sin sanes que anden, no sale la pantalla', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma(valor: 'efectivo')]);
    await abrirRuta(tester, f, '/san/s-1');
    expect(find.text(textoPregunta), findsNothing);
    await cerrar(tester);
    final ServidorFalso g = conFormas(<Map<String, Object?>>[]);
    await abrirRuta(tester, g, '/san/s-1');
    expect(find.text(textoPregunta), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«En efectivo»: una sola llamada aunque se toque dos veces, y avisa', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma()]);
    f.demora = const Duration(milliseconds: 50);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'elegir_forma_de_cobro') f.respuestasRpc['mis_formas_de_cobro'] = <Object?>[forma(valor: 'efectivo')];
    };
    await abrirRuta(tester, f, '/san/s-1');
    final VoidCallback alTocar = alTocarTexto(tester, 'En efectivo');
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(llamadas(f, 'elegir_forma_de_cobro'), <Map<String, Object?>>[
      <String, Object?>{'p_san': 's-1', 'p_forma': 'efectivo'},
    ]);
    expect(find.text('Listo: los demás ya ven cómo pagarte.'), findsOneWidget);
    expect(find.text(textoPregunta), findsNothing);
    await cerrar(tester);
  });

  testWidgets('transferencia con la cuenta completa: una llamada', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma(cuenta: true)]);
    f.demora = const Duration(milliseconds: 50);
    await abrirRuta(tester, f, '/san/s-1');
    final VoidCallback alTocar = alTocarTexto(tester, 'Por transferencia o depósito');
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(llamadas(f, 'elegir_forma_de_cobro'), <Map<String, Object?>>[
      <String, Object?>{'p_san': 's-1', 'p_forma': 'transferencia'},
    ]);
    await cerrar(tester);
  });

  testWidgets('transferencia sin cuenta completa: pide la cuenta y no llama al servidor hasta tenerla', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma()]);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'elegir_forma_de_cobro') {
        f.respuestasRpc['mis_formas_de_cobro'] = <Object?>[forma(valor: 'transferencia', cuenta: true)];
      }
    };
    await abrirRuta(tester, f, '/san/s-1');
    await tester.tap(find.text('Por transferencia o depósito'));
    await tester.pumpAndSettle();
    expect(find.text('Cuenta de cobro'), findsWidgets);
    expect(find.widgetWithText(TextFormField, 'Número de cuenta'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Titular'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Cédula'), findsOneWidget);
    // Vacío no avanza.
    await tester.tap(find.text('Guardar cuenta'));
    await tester.pumpAndSettle();
    expect(llamadas(f, 'elegir_forma_de_cobro'), isEmpty);
    expect(f.llamadas, isNot(contains('guardarCuentaCobro')));
    await tester.enterText(find.widgetWithText(TextFormField, 'Número de cuenta'), '7700011122');
    await tester.enterText(find.widgetWithText(TextFormField, 'Cédula'), '00112345673');
    await tester.pump();
    await tester.tap(find.text('Guardar cuenta'));
    await tester.pumpAndSettle();
    expect(f.llamadas, contains('guardarCuentaCobro'));
    expect(llamadas(f, 'elegir_forma_de_cobro'), <Map<String, Object?>>[
      <String, Object?>{'p_san': 's-1', 'p_forma': 'transferencia'},
    ]);
    expect(find.text('Listo: los demás ya ven cómo pagarte.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el error del servidor se ve tal cual y la pantalla sigue', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma()]);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'elegir_forma_de_cobro') throw ErrorDeServidor('No eres miembro de este san');
    };
    await abrirRuta(tester, f, '/san/s-1');
    await tester.tap(find.text('En efectivo'));
    await tester.pumpAndSettle();
    expect(find.text('No eres miembro de este san'), findsOneWidget);
    expect(find.text(textoPregunta), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('cambiar la forma desde el menú del san mientras se pueda', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma(valor: 'efectivo', cuenta: true)]);
    await abrirRuta(tester, f, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('¿Cómo cobro en este san?'));
    await tester.pumpAndSettle();
    expect(find.text(textoPregunta), findsOneWidget);
    expect(find.textContaining('Elegido', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Por transferencia o depósito'));
    await tester.pumpAndSettle();
    expect(llamadas(f, 'elegir_forma_de_cobro'), <Map<String, Object?>>[
      <String, Object?>{'p_san': 's-1', 'p_forma': 'transferencia'},
    ]);
    await cerrar(tester);
  });

  testWidgets('sin puedo_cambiar no hay entrada de menú; con error al cambiar se ve el mensaje', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma(valor: 'efectivo', cambiar: false)]);
    await abrirRuta(tester, f, '/san/s-1');
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo cobro en este san?'), findsNothing);
    await cerrar(tester);
    final ServidorFalso g = conFormas(<Map<String, Object?>>[forma(valor: 'efectivo', cuenta: true)]);
    g.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'elegir_forma_de_cobro') {
        throw ErrorDeServidor('Ya te están pagando ese turno: no se puede cambiar cómo cobras');
      }
    };
    await abrirRuta(tester, g, '/forma-cobro/s-1');
    await tester.tap(find.text('Por transferencia o depósito'));
    await tester.pumpAndSettle();
    expect(find.text('Ya te están pagando ese turno: no se puede cambiar cómo cobras'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('Inicio: «Te toca» dice «Di cómo vas a cobrar en <san>»', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma()]);
    telefono(tester);
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Di cómo vas a cobrar en San de ejemplo'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('sin mis_formas_de_cobro en el servidor: nada de esto se ve', (tester) async {
    final ServidorFalso f = conFormas(<Map<String, Object?>>[forma()]);
    f.alLlamar = (String fn, Map<String, Object?> d) {
      if (fn == 'mis_formas_de_cobro') throw ErrorDeServidor('no existe', funcionNoExiste: true);
    };
    await abrirRuta(tester, f, '/san/s-1');
    expect(find.text(textoPregunta), findsNothing);
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cómo cobro en este san?'), findsNothing);
    await cerrar(tester);
  });

  // ---------- 3. pagar según cómo cobra la otra persona ----------

  ServidorFalso conCuota(Map<String, Object?> cuentaParaPagar) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      <String, Object?>{
        'san_id': 's-1', 'fecha_id': 'f-1', 'n': 1, 'fecha': '2030-01-15', 'miembro_id': 'm-2', 'nombre': 'Ana Pérez',
        'debe': 1000, 'enviado': 0, 'confirmado': 0, 'al_dia': false, 'bruto': 0, 'cuota_propia': 0, 'ganancia': 0,
        'neto': 0, 'cubierto': 0, 'debe_a_quien_cubrio': 0,
      },
    ];
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
      <String, Object?>{
        'para_miembro_id': 'm-1', 'para_nombre': 'Berta Luna', 'monto': 1000, 'estado': 'pendiente',
        'via': 'directo', 'cubierta_por': null,
      },
    ];
    f.respuestasRpc['cuenta_para_pagar'] = <Object?>[cuentaParaPagar];
    f.respuestasRpc['enviar_pago'] = 'g-9';
    return f;
  }

  Future<void> abrirPagar(WidgetTester tester, ServidorFalso f) async {
    elegirComprobanteReal = () async => ArchivoElegido('c.jpg', Uint8List.fromList(<int>[1, 2, 3]));
    addTearDown(() => elegirComprobanteReal = elegirComprobante);
    telefono(tester);
    enlacesAbiertos.clear();
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/pagar', arguments: const ArgumentosPagarReal('s-1', 'f-1'));
    await tester.pumpAndSettle();
  }

  testWidgets('pagar a quien cobra por transferencia: su cuenta y el comprobante es obligatorio', (tester) async {
    final ServidorFalso f = conCuota(<String, Object?>{
      'banco': 'Banco Uno', 'tipo': 'ahorro', 'numero': '7700011122', 'titular': 'Berta Luna',
      'documento': '•••-•••••••-8', 'forma_de_cobro': 'transferencia',
    });
    await abrirPagar(tester, f);
    expect(find.text('Cobra por transferencia'), findsOneWidget);
    expect(find.textContaining('7700011122'), findsOneWidget);
    // La acción va en la barra de abajo: apagada, con la razón encima, hasta que haya comprobante.
    expect(find.text('Sube el comprobante para enviar.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Ya pagué')).onPressed, isNull);
    // Barra fija: el botón queda debajo de todo el contenido de la lista.
    expect(tester.getTopLeft(find.text('Ya pagué')).dy, greaterThan(tester.getTopLeft(find.text('Para Berta Luna')).dy));
    await tester.tap(find.text('Adjuntar comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('Sube el comprobante para enviar.'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Ya pagué')).onPressed, isNotNull);
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    expect(find.text('¿Enviar sin comprobante?'), findsNothing);
    expect(llamadas(f, 'enviar_pago').length, 1);
    expect(llamadas(f, 'enviar_pago').single['p_captura_path'], isNotNull);
    await cerrar(tester);
  });

  testWidgets('pagar a quien cobra en efectivo: sin cuenta, sin comprobante y se avisa el pago', (tester) async {
    final ServidorFalso f = conCuota(<String, Object?>{
      'banco': null, 'tipo': null, 'numero': null, 'titular': null, 'documento': null, 'forma_de_cobro': 'efectivo',
    });
    await abrirPagar(tester, f);
    expect(find.text('Cobra en efectivo: entrégale el dinero y avísale aquí para que confirme.'), findsOneWidget);
    expect(find.text('Ver su cuenta'), findsNothing);
    expect(find.text('Adjuntar comprobante'), findsNothing);
    await tester.tap(find.text('Ya le entregué RD\$1,000 a Berta Luna'));
    await tester.pumpAndSettle();
    expect(find.text('¿Enviar sin comprobante?'), findsNothing);
    expect(llamadas(f, 'enviar_pago').length, 1);
    expect(llamadas(f, 'enviar_pago').single['p_captura_path'], isNull);
    await cerrar(tester);
  });

  testWidgets('pagar a quien todavía no dijo cómo cobra: el aviso, WhatsApp y se puede pagar sin comprobante',
      (tester) async {
    final ServidorFalso f = conCuota(<String, Object?>{
      'banco': null, 'tipo': null, 'numero': null, 'titular': null, 'documento': null, 'forma_de_cobro': null,
    });
    f.tablas['miembros_contacto'] = <Map<String, Object?>>[
      <String, Object?>{'miembro_id': 'm-1', 'telefono': '+18095550101'},
    ];
    await abrirPagar(tester, f);
    expect(find.text('Berta Luna todavía no ha dicho cómo va a cobrar.'), findsOneWidget);
    await tester.tap(find.text('Avisarle por WhatsApp'));
    await tester.pumpAndSettle();
    expect(enlacesAbiertos.length, 1);
    expect(Uri.parse(enlacesAbiertos.single).path, '/18095550101');
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    expect(find.text('¿Enviar sin comprobante?'), findsOneWidget);
    await tester.tap(find.text('Enviar así'));
    await tester.pumpAndSettle();
    expect(llamadas(f, 'enviar_pago').length, 1);
    await cerrar(tester);
  });
}
