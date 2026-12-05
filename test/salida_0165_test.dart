import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';
import 'package:misan/salidas.dart';

/// 0.16.5: al salir se devuelve exactamente lo ya pagado (cuotas confirmadas en el libro hasta
/// hoy). La propia cuota de una fecha que todavía no se cobra no es un pago. Cifras a mano.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.limpiarDivisiones();
    estado.usarAlmacen(AlmacenEnMemoria());
  });

  tearDown(() {
    estado.limpiarDivisiones();
    estado.usarAlmacen(AlmacenEnMemoria());
  });

  test('de turnos: Franklin T. pagó 5 cuotas de RD\$2,000 → se le devuelven RD\$10,000', () {
    final San ofi = sanPorId('oficina')!;
    final CuentaDeSalida c = cuentaDeSalida(ofi, Gente.franklin);
    expect(c.cuotas, 5);
    expect(c.pagado, 10000);
    expect(c.textoParaQuienOrganiza, 'Franklin T. ha pagado RD\$10,000 en 5 cuotas. No ha cobrado.');
    expect(cierreDeSalida(ofi, Gente.franklin, DateTime(2026, 12, 3)).monto, 10000);
    // Lo que se pide al salir es esa misma cifra.
    final SalidaDeSan s = estado.pedirSalir(ofi, Gente.franklin)!;
    expect(estado.aceptarSalida(s.id, tomador: Gente.kelvin), isTrue);
    expect(estado.salidaPorId(s.id)!.monto, 10000);
  });

  test('de turnos: una cuota cubierta por quien organiza no cuenta como pagada por quien la debía', () {
    // San de la oficina, RD$2,000: Darío S. pagó 4 de las 5 vencidas; la del 30 nov la cubre
    // quien organiza: se le devolverían 4 × 2,000 = RD$8,000.
    final San ofi = sanPorId('oficina')!;
    expect(estado.cubrirCuota(ofi, 4, Gente.dario), isNotNull);
    expect(cuentaDeSalida(ofi, Gente.dario).cuotas, 4);
    expect(cuentaDeSalida(ofi, Gente.dario).pagado, 8000);
  });

  test('por números: lo confirmado de la próxima fecha (27 dic) no cuenta todavía', () {
    final San conta = contabilidad;
    // Ramón P. lleva 2 números de RD$1,000 y pagó la fecha del 27 nov: RD$2,000.
    final CuentaDeSalida antes = cuentaDeSalida(conta, Gente.ramon);
    expect(antes.yaCobro, isFalse);
    expect(antes.cuotas, 1);
    expect(antes.pagado, 2000);
    estado.sellarParaPrueba(conta.id, 1, Gente.ramon, EstadoMovimiento.confirmado, DateTime(2026, 12, 3));
    expect(cuentaDeSalida(conta, Gente.ramon).pagado, 2000);
  });

  test('que se rifa: 3 entregas pagadas de RD\$1,000 → RD\$3,000; la del 5 dic todavía no vence', () {
    final Set<Miembro> salieron = <Miembro>{
      for (final Rifa r in estado.rifasDe(barrio))
        for (final Boleto b in r.salieron) b.miembro,
    };
    final Miembro quien = barrio.participaciones
        .map((Participacion p) => p.miembro)
        .firstWhere((Miembro m) => m != barrio.organizadora && !salieron.contains(m));
    final CuentaDeSalida c = cuentaDeSalida(barrio, quien);
    expect(c.cuotas, 3);
    expect(c.pagado, 3000);
  });

  test('la división con el san andando usa la misma base: la mitad de lo ya pagado', () {
    // Ramón P. pasa 1 de sus 2 números en Contabilidad: la persona nueva le paga RD$1,000.
    final ContextoDivision ctx = contextoDeSan(contabilidad, de: Gente.ramon)!;
    final DivisionDeNumero d = estado.crearDivision(ctx,
        nombre: 'Lucía Marte', celular: '+18095550177', mitadesPasa: ctx.mitades ~/ 2);
    estado.respondeLaOtra(d.id, acepta: true);
    expect(estado.respondeQuienOrganiza(d.id, acepta: true), isTrue);
    expect(estado.divisionPorId(d.id)!.pagoMonto, 1000);
  });
}
