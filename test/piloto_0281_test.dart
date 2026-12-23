import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/pantallas/numeros.dart' show claveCorta;
import 'package:misan/pantallas/real/llenar_san_real.dart' show codigoBonito;
import 'package:misan/real/detalle_cobro.dart';
import 'package:misan/real/personas_san.dart';

/// 0.28.1: pulido de diseño 2 (A: lo que quedó del pulido 1; B: los P2 de la crítica).
void main() {
  group('F85 · singular con uno', () {
    test('«Van … personas» / «Va 1 …»', () {
      expect(textoVanEnInvitacion(1, 8), 'Va 1 de 8 personas');
      expect(textoVanEnInvitacion(2, 8), 'Van 2 de 8 personas');
      expect(textoVanEnInvitacion(1, null), 'Va 1 persona');
      expect(textoVanEnInvitacion(3, null), 'Van 3 personas');
      expect(textoVanEnInvitacion(null, 8), isNull);
    });

    test('contar: 1 persona / 2 personas, 1 número / 2 números, 1 fecha / 2 fechas, 1 cuota / 2 cuotas', () {
      expect(contar(1, 'persona', 'personas'), '1 persona');
      expect(contar(2, 'persona', 'personas'), '2 personas');
      expect(contar(1, 'número', 'números'), '1 número');
      expect(contar(2, 'número', 'números'), '2 números');
      expect(contar(1, 'fecha', 'fechas'), '1 fecha');
      expect(contar(2, 'fecha', 'fechas'), '2 fechas');
      expect(contar(1, 'cuota', 'cuotas'), '1 cuota');
      expect(contar(2, 'cuota', 'cuotas'), '2 cuotas');
    });

    test('días de atraso: 1 día / 7 días', () {
      expect(contarDias(1), '1 día');
      expect(contarDias(7), '7 días');
      expect(textoAtraso(DateTime(2030, 1, 3), DateTime(2030, 1, 10)), 'Atrasada 7 días');
      expect(textoAtraso(DateTime(2030, 1, 9), DateTime(2030, 1, 10)), 'Atrasada 1 día');
      expect(textoAtraso(DateTime(2030, 1, 10), DateTime(2030, 1, 10)), '');
    });
  });

  group('textos nuevos', () {
    test('F32: el código del enlace va en grupos de cuatro', () {
      expect(codigoBonito('https://duralt.github.io/misan/beta/#/u/B78C657R7YFS'), 'B78C 657R 7YFS');
    });

    test('F56: la clave del sorteo se enseña corta', () {
      expect(claveCorta('7e1d3bb70cf2dd2db2ce3f6c7f9d00b2'), '7e1d 3bb7…');
      expect(claveCorta('BARRIO-Q7KM'), 'BARRIO-Q7KM');
    });

    test('F38: el tope por fecha de uno se lee sin género ni rodeos', () {
      expect(textoTopePorFecha(1, 1), 'En este san cada persona lleva 1 número.');
      expect(textoTopePorFecha(10, 1),
          'Una persona no puede llevar más números de los que se cobran en una fecha (10).');
    });

    test('F65: «Confirmado el 10 dic, 2:46 a. m.» con la hora cuando se sabe', () {
      final FilaDetalleCobro f = FilaDetalleCobro(
          nombre: 'Wilkin D.', monto: 1000, estado: EstadoDeAporte.confirmado, cuando: DateTime(2030, 12, 10, 2, 46));
      expect(f.texto(), 'Confirmado el 10 dic, 2:46 a. m.');
    });

    test('F70: «0 de 5 confirmados · 1 por confirmar»', () {
      FilaDetalleCobro f(EstadoDeAporte e) => FilaDetalleCobro(nombre: 'A', monto: 1, estado: e);
      final String? t = textoPersonasQuePagaron(
        fecha: DateTime(2020, 1, 1),
        hoy: DateTime(2030, 1, 1),
        filas: <FilaDetalleCobro>[
          f(EstadoDeAporte.porConfirmar),
          for (int i = 0; i < 4; i++) f(EstadoDeAporte.falta),
        ], moneda: Moneda.dop
      );
      expect(t, '0 de 5 confirmados · 1 por confirmar');
    });
  });
}
