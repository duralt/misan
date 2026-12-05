import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';
import 'package:misan/salidas.dart';

/// 0.16.2: salir de un san andando, quien ya cobró queda debiendo, «La cubro yo» y dividir con el
/// san andando. Las cifras están hechas a mano.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.usarAlmacen(AlmacenEnMemoria());
    estado.limpiarEnMemoria();
  });

  tearDown(() {
    rolesDePrueba = null;
    estado.limpiarEnMemoria();
  });

  FilaCuadre de(Cuadre c, Miembro m) => c.filas.firstWhere((FilaCuadre f) => f.miembro == m);

  group('quien ya cobró queda debiendo', () {
    // San de 7 personas, RD$1,000 por entrega: Ramón cobró el 30 sep (7,000) y no pagó dos
    // fechas de las seis vencidas. Pagó 4,000; debía 6,000; cobró 7,000 y le tocaba cobrar 7,000.
    // saldo = (7,000 - 4,000) - (7,000 - 6,000) = 2,000.
    test('Ramón: debe RD\$2,000; Wanda y Junior, a quienes no pagó, se les debe RD\$1,000 cada uno', () {
      final San san = sanPorId('demo-deuda')!;
      final Cuadre c = cuadreDe(san);
      expect(de(c, Gente.ramon).textoSaldo, 'Debe RD\$2,000');
      expect(de(c, Gente.wanda).textoSaldo, 'Se le debe RD\$1,000');
      expect(de(c, Gente.junior).textoSaldo, 'Se le debe RD\$1,000');
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(de(c, Gente.ramon).deudas.length, 2);
      expect(de(c, Gente.ramon).deudas.first.texto, 'Debe RD\$1,000 a Wanda E. · 15 nov');
    });

    test('quien ya cobró no puede salir y se le dice cuánto debe', () {
      final San san = sanPorId('demo-deuda')!;
      final CuentaDeSalida cuenta = cuentaDeSalida(san, Gente.ramon);
      expect(cuenta.yaCobro, isTrue);
      expect(cuenta.puedeSalir, isFalse);
      expect(estado.pedirSalir(san, Gente.ramon), isNull);
      expect(cuenta.textoParaQuienOrganiza, startsWith('Ramón P. ya cobró.'));
      expect(cuenta.textoParaQuienOrganiza, endsWith('No se puede sacar: queda debiendo.'));
    });

    test('«La cubro yo»: quien cubre queda en cero y la deuda pasa a ser con quien cubrió', () {
      final San san = sanPorId('demo-deuda')!;
      final DeudaDeCuota d = de(cuadreDe(san), Gente.ramon).deudas.first;
      estado.cubrirCuota(san, d.entrega, Gente.ramon);
      final Cuadre c = cuadreDe(sanPorId('demo-deuda')!);
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(de(c, Gente.ramon).saldo, 2000);
      expect(de(c, Gente.yokasta).saldo, -1000);
      expect(de(c, Gente.wanda).saldo, 0);
      expect(de(c, Gente.ramon).deudas.any((DeudaDeCuota x) => x.texto.contains('cubrió')), isTrue);
    });
  });

  group('salir de un san que ya anda', () {
    San oficinaViva() => sanPorId('oficina')!;

    Miembro? quienPuedeSalir() {
      final San san = oficinaViva();
      for (final Participacion p in san.participaciones) {
        if (p.miembro == Gente.yokasta) continue;
        if (cuentaDeSalida(san, p.miembro).puedeSalir) return p.miembro;
      }
      return null;
    }

    test('el pedido lleva lo ya pagado y nadie más cambia al tomar el número', () {
      final Miembro? sale = quienPuedeSalir();
      expect(sale, isNotNull);
      final San san = oficinaViva();
      final CuentaDeSalida cuenta = cuentaDeSalida(san, sale!);
      // En la Oficina cada cuota es de RD$2,000.
      expect(cuenta.pagado, cuenta.cuotas * 2000);
      final Map<Miembro, int> antes = <Miembro, int>{
        for (final FilaCuadre f in cuadreDe(san).filas) f.miembro: f.saldo,
      };
      final SalidaDeSan s = estado.pedirSalir(san, sale)!;
      expect(estado.salidasPorOrganizar.map((SalidaDeSan x) => x.id), contains(s.id));
      expect(estado.aceptarSalida(s.id, tomador: Gente.yokasta), isTrue);
      expect(estado.salidaPorId(s.id)!.monto, cuenta.pagado);
      // Hasta que quien sale confirme, sigue en el san.
      expect(estado.salidaPagada(s.id), isTrue);
      expect(sanPorId('oficina')!.numerosDe(sale), greaterThan(0));
      expect(estado.confirmarSalida(s.id, comoQuienSale: true), isTrue);
      final Cuadre c = cuadreDe(sanPorId('oficina')!);
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(de(c, sale).textoSaldo, 'Al día');
      expect(de(c, sale).nota, startsWith('Salió el '));
      for (final FilaCuadre f in c.filas) {
        if (f.miembro == sale || f.miembro == Gente.yokasta) continue;
        expect(f.saldo, antes[f.miembro], reason: f.miembro.corto);
      }
    });

    test('quien solo participa no puede aceptar ni rechazar', () {
      final Miembro sale = quienPuedeSalir()!;
      final SalidaDeSan s = estado.pedirSalir(oficinaViva(), sale)!;
      rolesDePrueba = <String, Rol>{for (final San x in sanesTodos) x.id: Rol.participas};
      expect(estado.aceptarSalida(s.id, tomador: Gente.yokasta), isFalse);
      expect(estado.rechazarSalida(s.id), isFalse);
      expect(estado.salidaPorId(s.id)!.estado, EstadoSalida.pedida);
    });

    test('una sola solicitud abierta por persona; cancelar la libera', () {
      final Miembro sale = quienPuedeSalir()!;
      final SalidaDeSan s = estado.pedirSalir(oficinaViva(), sale)!;
      expect(estado.pedirSalir(oficinaViva(), sale), isNull);
      expect(estado.cancelarSalida(s.id), isTrue);
      expect(estado.pedirSalir(oficinaViva(), sale), isNotNull);
    });

    test('las salidas se guardan y vuelven al recargar', () {
      final AlmacenEnMemoria almacen = AlmacenEnMemoria();
      estado.usarAlmacen(almacen);
      estado.limpiarEnMemoria();
      final Miembro sale = quienPuedeSalir()!;
      final SalidaDeSan s = estado.pedirSalir(oficinaViva(), sale)!;
      estado.limpiarEnMemoria();
      expect(estado.salidas, isEmpty);
      estado.usarAlmacen(almacen);
      expect(estado.salidaPorId(s.id)?.quien, sale);
      expect(estado.salidaPorId(s.id)?.estado, EstadoSalida.pedida);
    });
  });
}
