import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show nombreCortoDe, inicialesDe;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/avisos_real.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal, textoConfirmadoPor, textoNoLlego;
import 'package:misan/real/admin_real.dart' show abrirPanelDeAdministracion;
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/real/detalle_cobro.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.22.3: mi cobro se entiende solo y cada aviso lleva a su pantalla.
void main() {
  detalleTests();
  arreglos0224();
  AvisoReal aviso(String tipo, {String? san = 's-1', String? fecha, String? pago}) => AvisoReal(
        id: 'a', tipo: tipo, texto: 'x', sanId: san, leida: false, creada: DateTime(2030), fechaId: fecha, pagoId: pago);

  group('a dónde lleva cada aviso', () {
    test('pago_revisado con fecha: Pagar mi cuota de esa fecha', () {
      final DestinoDeAviso d = destinoDeAviso(aviso('pago_revisado', fecha: 'f-2', pago: 'g-1'), sanEsMio: true)!;
      expect(d.ruta, '/pagar');
      final ArgumentosPagarReal a = d.argumentos! as ArgumentosPagarReal;
      expect(a.sanId, 's-1');
      expect(a.fechaId, 'f-2');
    });
    test('pago_revisado viejo, sin fecha: el san', () {
      expect(destinoDeAviso(aviso('pago_revisado'), sanEsMio: true)!.ruta, '/san/s-1');
    });
    test('pago_enviado: Confirmar pagos', () {
      expect(destinoDeAviso(aviso('pago_enviado'), sanEsMio: true)!.ruta, '/validar');
    });
    test('los demás tipos del san: el san', () {
      for (final String t in <String>[
        'se_unio', 'miembro_salio', 'quitado_del_san', 'cuota_cambiada', 'invitacion', 'invitacion_respondida',
        'salida_pedida', 'salida_aprobada',
      ]) {
        expect(destinoDeAviso(aviso(t), sanEsMio: true)!.ruta, '/san/s-1', reason: t);
      }
    });
    test('san_borrado no lleva a ningún lado; reporte abre el panel completo; un san que no es mío no se abre', () {
      expect(destinoDeAviso(aviso('san_borrado'), sanEsMio: true), isNull);
      expect(destinoDeAviso(aviso('reporte', san: null), sanEsMio: false)!.abrir, abrirPanelDeAdministracion);
      expect(destinoDeAviso(aviso('se_unio'), sanEsMio: false), isNull);
    });
  });

  test('título y segunda línea del aviso', () {
    expect(partesDelAviso('Ana R. confirmó tu pago de RD\$1,000 · cuota del 6 dic en Robots · organiza Ana'),
        ('Ana R. confirmó tu pago de RD\$1,000', 'cuota del 6 dic en Robots · organiza Ana'));
    expect(partesDelAviso('Berta Luna confirmó tu pago'), ('Berta Luna confirmó tu pago', null));
  });

  test('la tarjeta de Pagar mi cuota dice quién y cuándo', () {
    expect(textoConfirmadoPor('Ana R.', DateTime(2030, 12, 6)), 'Confirmado por Ana R. · 6 dic');
    expect(textoConfirmadoPor('Ana R.', null), 'Confirmado por Ana R.');
    expect(textoNoLlego('Ana R.'), 'Ana R. dice que no le llegó: revisa y vuelve a enviarlo');
  });

  testWidgets('tocar «confirmó tu pago» abre Pagar mi cuota de esa fecha', (tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_avisos'] = <Object?>[
      <String, Object?>{
        'id': 'a-1',
        'tipo': 'pago_revisado',
        'texto': 'Ana R. confirmó tu pago de RD\$1,000 · cuota del 6 dic en San de ejemplo',
        'datos': <String, Object?>{'san_id': 's-1', 'fecha_id': 'f-2', 'pago_id': 'g-1'},
        'leida': true,
        'creada': DateTime.now().toUtc().toIso8601String(),
      },
    ];
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pushNamed('/avisos');
    await tester.pumpAndSettle();
    expect(find.text('Ana R. confirmó tu pago de RD\$1,000'), findsOneWidget);
    expect(find.textContaining('cuota del 6 dic en San de ejemplo'), findsOneWidget);
    await tester.tap(find.text('Ana R. confirmó tu pago de RD\$1,000'));
    await tester.pumpAndSettle();
    expect(find.text('Pagar mi cuota'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}

/// Hoja «Detalle de tu cobro».
void detalleTests() {
  FilaDetalleCobro fila(String n, int m, EstadoDeAporte e, {DateTime? cuando, bool sinApp = false}) =>
      FilaDetalleCobro(nombre: n, monto: m, estado: e, cuando: cuando, sinApp: sinApp);

  test('la cuenta siempre suma el total y el orden es faltan, por confirmar, confirmados', () {
    final List<FilaDetalleCobro> filas = <FilaDetalleCobro>[
      fila('Alex D.', 1000, EstadoDeAporte.confirmado, cuando: DateTime(2030, 12, 6)),
      fila('Ana R.', 1000, EstadoDeAporte.porConfirmar),
      fila('Beto R.', 1000, EstadoDeAporte.falta),
      fila('Luz M.', 500, EstadoDeAporte.noLlego),
    ];
    final CuentaDeCobro c = CuentaDeCobro.deFilas(filas);
    expect((c.llego, c.porConfirmar, c.falta, c.total), (1000, 1000, 1500, 3500));
    expect(c.llego + c.porConfirmar + c.falta, c.total);
    expect(ordenarDetalleCobro(filas).map((FilaDetalleCobro f) => f.nombre).toList(),
        <String>['Beto R.', 'Luz M.', 'Ana R.', 'Alex D.']);
    final CuentaDeCobro t = CuentaDeCobro.deTotales(neto: 4000, recibido: 2000, porConfirmar: 500);
    expect((t.llego, t.porConfirmar, t.falta, t.total), (2000, 500, 1500, 4000));
    expect(CuentaDeCobro.deFilas(<FilaDetalleCobro>[fila('A', 100, EstadoDeAporte.confirmado)]).todoLlego, isTrue);
  });

  test('el texto de cada estado', () {
    expect(fila('B', 1, EstadoDeAporte.falta).texto(), 'Falta');
    expect(fila('B', 1, EstadoDeAporte.noLlego).texto(), 'No llegó');
    expect(fila('B', 1, EstadoDeAporte.porConfirmar).texto(), 'Te lo envió · falta que lo confirmes');
    expect(fila('B', 1, EstadoDeAporte.confirmado, cuando: DateTime(2030, 12, 6)).texto(), 'Confirmado el 6 dic');
    expect(fila('B', 1, EstadoDeAporte.confirmado).texto(), 'Confirmado');
    // El estado del pago va siempre en la primera línea; lo de «sin la app» va debajo.
    expect(fila('D', 1, EstadoDeAporte.falta, sinApp: true).texto(), 'Falta');
    expect(fila('D', 1, EstadoDeAporte.falta, sinApp: true).notaSinApp(yoOrganizo: true, organiza: 'Carmen L.'),
        'Sin la app: lo anotas tú');
    expect(fila('D', 1, EstadoDeAporte.falta, sinApp: true).notaSinApp(yoOrganizo: false, organiza: 'Carmen L.'),
        'Sin la app: lo anota Carmen L.');
    expect(fila('B', 1, EstadoDeAporte.falta).notaSinApp(yoOrganizo: false, organiza: 'Carmen L.'), isNull);
    expect(fila('D', 1, EstadoDeAporte.confirmado, cuando: DateTime(2030, 12, 6), sinApp: true).texto(),
        'Anotado el 6 dic');
  });

  Future<ServidorFalso> abrirCobros(WidgetTester tester, {bool conDetalle = true}) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['lo_que_te_llega'] = <Object?>[
      <String, Object?>{
        'bruto': 3000, 'cuota_propia': 1000, 'ganancia': 0, 'neto': 2000, 'n': 2, 'fecha': '2030-02-15',
        'nombre': 'Ana Pérez', 'via': 'directo', 'recibido': 1000, 'por_confirmar': 500,
      },
    ];
    if (conDetalle) {
      f.respuestasRpc['detalle_de_cobro'] = <Object?>[
        <String, Object?>{'de_miembro_id': 'm-4', 'de_nombre': 'Beto R.', 'monto': 500, 'estado': 'falta', 'cuando': null, 'sin_app': false},
        <String, Object?>{'de_miembro_id': 'm-3', 'de_nombre': 'Luz M.', 'monto': 500, 'estado': 'por_confirmar', 'cuando': null, 'sin_app': false},
        <String, Object?>{'de_miembro_id': 'm-1', 'de_nombre': 'Berta L.', 'monto': 1000, 'estado': 'confirmado', 'cuando': '2030-02-10T10:00:00Z', 'sin_app': false},
      ];
    } else {
      f.alLlamar = (String funcion, Map<String, Object?> _) {
        if (funcion == 'detalle_de_cobro') throw ErrorDeServidor('no existe', funcionNoExiste: true);
      };
    }
    prepararReal(f);
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-1'));
    await tester.pumpAndSettle();
    return f;
  }

  testWidgets('la fila de mi cobro: «Ver el detalle ›» y se abre la hoja con la cuenta que suma', (tester) async {
    await abrirCobros(tester);
    expect(find.text('Ver el detalle ›'), findsOneWidget);
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tu cobro del'), findsOneWidget);
    expect(find.text('Beto R.'), findsOneWidget);
    expect(find.text('Falta'), findsWidgets);
    expect(find.text('Te lo envió · falta que lo confirmes'), findsOneWidget);
    expect(find.text('Ya te llegó'), findsOneWidget);
    expect(find.text('Esperan que confirmes'), findsOneWidget);
    expect(find.text('Total que te toca'), findsOneWidget);
    expect(find.text('RD\$2,000'), findsWidgets);
    expect(find.text('Tu propia cuota no te la pagas a ti.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('sin detalle_de_cobro en el servidor: totales de lo_que_te_llega y aviso de la lista', (tester) async {
    await abrirCobros(tester, conDetalle: false);
    await tester.tap(find.text('Ver el detalle ›'));
    await tester.pumpAndSettle();
    expect(find.text('La lista de quién ha pagado llega en un momento.'), findsOneWidget);
    expect(find.text('Total que te toca'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });
}

/// 0.22.4
void arreglos0224() {
  test('nombre corto con tratamiento', () {
    expect(nombreCortoDe('Doña Tita'), 'Doña Tita');
    expect(nombreCortoDe('Doña Tita Pérez'), 'Doña Tita P.');
    expect(nombreCortoDe('Tía Prueba'), 'Tía Prueba');
    expect(nombreCortoDe('tio. Beto Ruiz'), 'tio. Beto R.');
    expect(nombreCortoDe('Dra Ana Lugo'), 'Dra Ana L.');
    expect(nombreCortoDe('Alex Duran Alberto'), 'Alex D.');
    expect(nombreCortoDe('Ana'), 'Ana');
  });
  test('iniciales con tratamiento', () {
    expect(inicialesDe('Doña Tita Pérez'), 'TP');
    expect(inicialesDe('Doña Tita'), 'DT');
    expect(inicialesDe('Alex Duran Alberto'), 'AD');
  });
  test('detalle_de_cobro manda p_cobra y no p_miembro', () async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    f.respuestasRpc['detalle_de_cobro'] = <Object?>[];
    await detalleDeCobroReal('f-2', miembroId: 'm-9');
    final Map<String, Object?> d = f.datosRpc.last.$2;
    expect(d, <String, Object?>{'p_fecha': 'f-2', 'p_cobra': 'm-9'});
  });
}
