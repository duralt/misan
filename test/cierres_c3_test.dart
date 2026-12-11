import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show montoPegado;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/pagos_real.dart' show ArgumentosPagarReal;
import 'package:misan/real/pagos_reales.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.19.3: cierres de la revisión de C3 (cifras del servidor, «Enviar otra vez», `p_visto`,
/// recarga que falla, vacíos falsos y montos enteros).
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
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

  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
          {int enviado = 0, int confirmado = 0, int bruto = 0, int propia = 0, int neto = 0, int ganancia = 0}) =>
      <String, Object?>{
        'san_id': 's-1',
        'fecha_id': fechaId,
        'n': n,
        'fecha': fecha,
        'miembro_id': miembro,
        'nombre': nombre,
        'debe': debe,
        'enviado': enviado,
        'confirmado': confirmado,
        'al_dia': confirmado >= debe,
        'bruto': bruto,
        'cuota_propia': propia,
        'ganancia': ganancia,
        'neto': neto,
        'cubierto': 0,
        'debe_a_quien_cubrio': 0,
      };

  Map<String, Object?> pago(String id, String estado,
          {String de = 'm-2', String para = 'm-1', String fecha = 'f-1', int monto = 1000}) =>
      <String, Object?>{
        'id': id,
        'fecha_id': fecha,
        'de_miembro_id': de,
        'para_miembro_id': para,
        'tipo': 'cuota',
        'monto': monto,
        'estado': estado,
        'captura_path': null,
        'enviado': '2030-01-10T09:00:00Z',
        'cubierta_id': null,
        'salida_id': null,
      };

  Map<String, Object?> aBerta(String estado) => <String, Object?>{
        'para_miembro_id': 'm-1',
        'para_nombre': 'Berta Luna',
        'monto': 1000,
        'estado': estado,
        'via': 'directo',
        'cubierta_por': null,
      };

  /// Ana debe RD$1,000 en enero (cobra Berta).
  ServidorFalso conCuota({String estadoDelPago = 'pendiente'}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[aBerta(estadoDelPago)];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000),
    ];
    return f;
  }

  Future<void> irAPagar(WidgetTester tester) async {
    await abrir(tester, '/pagos');
    await tester.tap(find.text('San de ejemplo'));
    await tester.pumpAndSettle();
  }

  test('rechazado y pendiente se leen y no salen por confirmar', () async {
    final ServidorFalso f = conCuota();
    f.tablas['pagos'] = <Map<String, Object?>>[
      pago('g-1', 'rechazado'),
      pago('g-2', 'pendiente', de: 'm-4', para: 'm-2', fecha: 'f-2', monto: 500),
    ];
    prepararReal(f);
    await sanesReales.cargar();
    final LibroReal l = sanesReales.libro;
    expect(l.pagos.map((PagoReal p) => '${p.id}:${p.estado}').toList(), <String>['g-1:rechazado', 'g-2:pendiente']);
    expect(textoEstadoPago('rechazado'), 'Rechazado');
    expect(textoEstadoPago('pendiente'), 'Pendiente');
    expect(l.porConfirmar(), isEmpty);
    expect(l.misPorPagar((String _) => true).map((CuotaReal c) => c.fechaId).toList(), <String>['f-1']);
  });

  testWidgets('Cobros y Miembros enseñan las cifras del servidor, y «—» si falta una', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    // En febrero cobran Ana (RD$1,000; le llegan RD$750), Carlos (sin fila) y Dora (RD$500).
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-1', 'Berta Luna', 0, bruto: 2000, propia: 2000),
      cuota('2030-02-15', 'f-2', 2, 'm-2', 'Ana Pérez', 0, bruto: 1000, propia: 1000, neto: 750, ganancia: 250),
      cuota('2030-02-15', 'f-2', 2, 'm-4', 'Dora Sosa', 0, bruto: 500, propia: 500),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    // Enero: la línea de Berta y el total, los dos del servidor.
    expect(find.text('RD\$2,000'), findsNWidgets(2));
    expect(find.text('Te llegan RD\$750'), findsOneWidget);
    expect(find.text('Ver el detalle ›'), findsWidgets);
    expect(find.textContaining('− tu cuota'), findsNothing);
    // Febrero: falta la cifra de Carlos, así que su línea y el total dicen «—».
    expect(find.text('—'), findsNWidgets(2));
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    expect(find.textContaining('RD\$1,000 por fecha'), findsOneWidget);
    expect(find.textContaining('RD\$500 por fecha'), findsOneWidget);
    // Sin la cifra del servidor ya no sale un guion: solo los números.
    expect(find.textContaining('— por fecha'), findsNothing);
    expect(find.textContaining('por fecha'), findsNWidgets(3));
    await cerrar(tester);
  });

  testWidgets('H1: en mi cobro la tarjeta dice lo que cobro, lo que me llega y que mi cuota se descuenta',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-1', 'Berta Luna', 0, bruto: 2000, propia: 2000),
      cuota('2030-02-15', 'f-2', 2, 'm-2', 'Ana Pérez', 0, bruto: 7000, propia: 2000, neto: 5000),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    expect(find.text('Cobras RD\$7,000 · te llegan RD\$5,000'), findsOneWidget);
    expect(find.text('Tu cuota de RD\$2,000 de ese día se descuenta: no la mandas.'), findsOneWidget);
    expect(find.textContaining('− tu cuota'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con el pago enviado no se ofrece «Enviar otra vez»; con «no llegó», sí', (WidgetTester tester) async {
    final ServidorFalso f = conCuota(estadoDelPago: 'enviado');
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000, enviado: 1000),
    ];
    f.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'enviado')];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.pushNamed('/pagar', arguments: const ArgumentosPagarReal('s-1', 'f-1'));
    await tester.pumpAndSettle();
    expect(find.text('RD\$1,000 · Enviado · falta que Berta Luna confirme'), findsOneWidget);
    expect(find.text('Enviar otra vez'), findsNothing);
    expect(find.text('Ya pagué'), findsNothing);
    await cerrar(tester);

    final ServidorFalso g = conCuota(estadoDelPago: 'no_llego');
    g.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'no_llego')];
    prepararReal(g);
    await irAPagar(tester);
    expect(find.text('Enviar otra vez'), findsOneWidget);
    await cerrar(tester);
  });

  test('los montos escritos a mano solo valen en pesos enteros', () {
    expect(montoEnPesos(' 1000 '), 1000);
    expect(montoEnPesos('1000.00'), isNull);
    expect(montoEnPesos('1,000'), isNull);
    expect(montoEnPesos(''), isNull);
  });

  ServidorFalso porConfirmar() {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['pagos'] = <Map<String, Object?>>[pago('g-1', 'enviado', de: 'm-4', para: 'm-2', fecha: 'f-2', monto: 500)];
    return f;
  }

  testWidgets('«Ese pago cambió»: se vuelve a leer y se enseña el mensaje', (WidgetTester tester) async {
    final ServidorFalso f = porConfirmar();
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/validar');
    final int antes = f.llamadas.where((String l) => l == 'leer:pagos').length;
    f.fallarCon(ErrorDeServidor('Ese pago cambió: míralo otra vez.'));
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text('Ese pago cambió: míralo otra vez.'), findsOneWidget);
    // No se reintenta.
    expect(veces(f, 'revisar_pago'), 1);
    expect(f.llamadas.where((String l) => l == 'leer:pagos').length, antes + 1);
    await cerrar(tester);
  });

  testWidgets('si se guardó pero la recarga falla, se dice y se puede reintentar', (WidgetTester tester) async {
    final ServidorFalso f = porConfirmar();
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion == 'revisar_pago') f.fallarCon(ErrorDeServidor('Sin conexión. Inténtalo otra vez.', sinRed: true));
    };
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/validar');
    await tester.tap(find.text('Me llegó'));
    await tester.pumpAndSettle();
    expect(find.text(textoNoSeActualizo), findsOneWidget);
    // La pantalla no queda vacía: sigue lo que se leyó antes.
    expect(find.text('Dora Sosa · RD\$500'), findsOneWidget);
    final int antes = f.llamadas.where((String l) => l == 'leer:pagos').length;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(f.llamadas.where((String l) => l == 'leer:pagos').length, antes + 1);
    await cerrar(tester);
  });

  testWidgets('mientras se leen los sanes no se dice «no hay pagos»', (WidgetTester tester) async {
    final ServidorFalso f = porConfirmar();
    f.demora = const Duration(milliseconds: 300);
    prepararReal(f);
    telefonoReal(tester);
    await tester.pumpWidget(MisanApp(rutaInicial: '/validar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('No tienes pagos por confirmar'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('Dora Sosa · RD\$500'), findsOneWidget);
    await cerrar(tester);
  });
}
