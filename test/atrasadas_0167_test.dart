import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';
import 'package:misan/pantallas/validar.dart';
import 'package:misan/salidas.dart';
import 'package:misan/tema.dart';

/// 0.16.7: pagar y confirmar una cuota atrasada desde las pantallas. Cifras a mano.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.limpiarDivisiones();
    estado.usarAlmacen(AlmacenEnMemoria());
  });

  tearDown(() {
    rolesDePrueba = null;
    estado.limpiarDivisiones();
    estado.usarAlmacen(AlmacenEnMemoria());
  });

  // Siete personas, RD$2,000. La en curso es la del 15 dic (entrega 5). Pedro A. no pagó la del
  // 15 nov (entrega 3). [cobraLa3] cobra esa fecha.
  San atrasos(Miembro cobraLa3) => San(
        id: 'atrasos-ui',
        nombre: 'San de los atrasos',
        rol: Rol.administras,
        cuota: 2000,
        frecuencia: 'quincenal',
        numeros: 7,
        ganancia: 0,
        entrega: 14000,
        fechaCuota: '15 dic',
        proximo: 6,
        tuNumero: 4,
        administradora: 'Yokasta R.',
        gracia: 2,
        orden: OrdenSan.papelitos,
        ordenFecha: '1 ago',
        ordenPor: 'Yokasta R.',
        turnos: <Turno>[
          const Turno(1, Gente.ana, '15 ago'),
          const Turno(2, Gente.ramon, '15 sep'),
          const Turno(3, Gente.massiel, '15 oct'),
          Turno(4, cobraLa3, '15 nov'),
          const Turno(5, Gente.wanda, '30 nov'),
          const Turno(6, Gente.junior, '15 dic'),
          Turno(7, cobraLa3 == Gente.pedro ? Gente.yokasta : Gente.pedro, '15 ene'),
        ],
        cuotas: const <CuotaMiembro>[],
      );

  void sellar(San san, Miembro noPaga) {
    final List<EntregaDelSan> es = entregasDe(san);
    for (int k = 0; k <= 4; k++) {
      for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[k], const <Traspaso>[])) {
        if (k == 3 && t.$1 == noPaga) continue;
        estado.sellarParaPrueba(san.id, k, t.$1, EstadoMovimiento.confirmado, es[k].fecha);
      }
    }
  }

  group('quien debe', () {
    test('la fila «Atrasada» lleva a esa entrega: Cuota del 15 nov, RD\$2,000 a Pedro A.', () {
      final San san = atrasos(Gente.pedro);
      sellar(san, Gente.yokasta);
      final List<CuotaAtrasadaYo> v = estado.cuotasAtrasadasDeYokasta(sanes: <San>[san]);
      expect(v.length, 1);
      expect(v.single.titulo, 'Cuota del 15 nov · atrasada');
      expect(v.single.monto, 2000);
      expect(v.single.para, Gente.pedro);
      expect(v.single.enviada, isFalse);
      final int antes = estado.libroEscrito.length;
      expect(estado.pagarCuotaAtrasada(san, v.single.entrega), isTrue);
      // Un solo registro nuevo, en la entrega 3, enviado; nada en la 5.
      expect(estado.libroEscrito.length, antes + 1);
      final RegistroPago r = estado.libroEscrito.last;
      expect(r.entrega, 3);
      expect(r.estado, EstadoMovimiento.enviado);
      expect(estado.libroEscrito.any((RegistroPago x) => x.entrega == 5), isFalse);
      // La fila pasa a «Enviada»: deja de estar atrasada.
      final CuotaAtrasadaYo despues = estado.cuotasAtrasadasDeYokasta(sanes: <San>[san]).single;
      expect(despues.enviada, isTrue);
      expect(deudasDe(san, Gente.yokasta), isEmpty);
    });
  });

  group('quien cobró esa fecha', () {
    test('la ve en «De fechas pasadas», confirma y la deuda se va; «No llegó» la devuelve a atrasada', () {
      final San san = atrasos(Gente.yokasta);
      sellar(san, Gente.pedro);
      expect(estado.pagarCuotaAtrasada(san, 3, de: Gente.pedro, comoQuienPaga: true), isTrue);
      expect(estado.pagosAtrasadosParaRevisar(san).single.etiqueta, 'Cuota del 15 nov · atrasada');
      // No llegó: vuelve a ser una deuda.
      estado.confirmarRevision(san,
          llegaron: const <Miembro>[], noLlegaron: <Miembro>[Gente.pedro], entrega: 3);
      expect(deudasDe(san, Gente.pedro).single.monto, 2000);
      // Paga de nuevo y ahora sí llega.
      expect(estado.pagarCuotaAtrasada(san, 3, de: Gente.pedro, comoQuienPaga: true), isTrue);
      estado.confirmarRevision(san,
          llegaron: <Miembro>[Gente.pedro], noLlegaron: const <Miembro>[], entrega: 3);
      expect(deudasDe(san, Gente.pedro), isEmpty);
    });

    test('quien no cobró esa fecha no ve el grupo', () {
      final San san = atrasos(Gente.pedro);
      sellar(san, Gente.ramon);
      expect(estado.pagarCuotaAtrasada(san, 3, de: Gente.ramon, comoQuienPaga: true), isTrue);
      expect(estado.pagosAtrasadosParaRevisar(san), isEmpty);
    });

    testWidgets('Confirmar pagos muestra el grupo «De fechas pasadas» con Confirmar y No llegó',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final San san = atrasos(Gente.yokasta);
      sellar(san, Gente.pedro);
      estado.pagarCuotaAtrasada(san, 3, de: Gente.pedro, comoQuienPaga: true);
      await tester.pumpWidget(MaterialApp(
        theme: construirTema(paletaMarca, Brightness.light),
        home: PantallaValidar(san: san),
      ));
      await tester.pump();
      expect(find.text('De fechas pasadas'), findsOneWidget);
      expect(find.text('Cuota del 15 nov · atrasada · RD\$2,000'), findsOneWidget);
      expect(find.text('Confirmar'), findsOneWidget);
      expect(find.text('No me llegó'), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await tester.pump();
      expect(deudasDe(san, Gente.pedro), isEmpty);
      expect(find.text('De fechas pasadas'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
