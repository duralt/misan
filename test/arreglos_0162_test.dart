import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';
import 'package:misan/salidas.dart';
import 'package:misan/sin_terminar.dart';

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

    test('después de «La cubro yo» y «Ya me la pagó», lo pagado no suma dos veces: RD\$5,000', () {
      final San san = sanPorId('demo-deuda')!;
      expect(de(cuadreDe(san), Gente.ramon).pagado, 4000);
      final DeudaDeCuota d = de(cuadreDe(san), Gente.ramon).deudas.first;
      final Cubierta c = estado.cubrirCuota(san, d.entrega, Gente.ramon)!;
      // No se puede cubrir dos veces la misma cuota.
      expect(estado.cubrirCuota(sanPorId('demo-deuda')!, d.entrega, Gente.ramon), isNull);
      expect(estado.cubiertaPagada(c.id), isTrue);
      final Cuadre despues = cuadreDe(sanPorId('demo-deuda')!);
      expect(de(despues, Gente.ramon).pagado, 5000);
      expect(de(despues, Gente.ramon).saldo, 1000);
      expect(despues.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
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
      expect(estado.aceptarSalida(s.id, tomador: Gente.rafael), isTrue);
      expect(estado.salidaPorId(s.id)!.monto, cuenta.pagado);
      // Hasta que quien sale confirme, sigue en el san.
      // Sin comprobante no se puede marcar pagado.
      expect(estado.salidaPagada(s.id, comoQuienPaga: true), isFalse);
      expect(estado.adjuntarComprobanteSalida(s.id, comoQuienPaga: true), isTrue);
      expect(estado.salidaPagada(s.id, comoQuienPaga: true), isTrue);
      expect(sanPorId('oficina')!.numerosDe(sale), greaterThan(0));
      expect(estado.confirmarSalida(s.id, comoQuienSale: true), isTrue);
      final Cuadre c = cuadreDe(sanPorId('oficina')!);
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(de(c, sale).textoSaldo, 'Al día');
      expect(de(c, sale).nota, startsWith('Salió el '));
      for (final FilaCuadre f in c.filas) {
        if (f.miembro == sale || f.miembro == Gente.yokasta || f.miembro == Gente.rafael) continue;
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

    test('vale desde la primera fecha posterior a la confirmación; lo que vence en medio sigue siendo de quien sale', () {
      final Miembro sale = quienPuedeSalir()!;
      // Quien sale no ha pagado la del 15 dic (entrega 5): su pago de esa fecha no llegó.
      estado.sellarParaPrueba('oficina', 5, sale, EstadoMovimiento.noLlego, DateTime(2026, 12, 3));
      final SalidaDeSan s = estado.pedirSalir(oficinaViva(), sale)!;
      estado.aceptarSalida(s.id, tomador: Gente.rafael);
      // Al aceptar, la primera fecha que no pagó es la 5; pero no vale desde ahí.
      expect(estado.salidaPorId(s.id)!.desdeEntrega, lessThanOrEqualTo(5));
      estado.adjuntarComprobanteSalida(s.id, comoQuienPaga: true);
      // Pasan 23 días: la fecha del 15 dic (entrega 5) vence antes de que quien sale confirme.
      sinTerminar.pasarDias(23);
      addTearDown(sinTerminar.reiniciar);
      expect(estado.salidaPagada(s.id, comoQuienPaga: true), isTrue);
      expect(estado.confirmarSalida(s.id, comoQuienSale: true), isTrue);
      // Hoy es 26 dic: la primera fecha posterior es la entrega 6 (30 dic).
      expect(estado.salidaPorId(s.id)!.desdeEntrega, 6);
      final San san = sanPorId('oficina')!;
      expect(unidadesEn(san, 5, estado.traspasosDe(san))[sale], greaterThan(0));
      expect(unidadesEn(san, 6, estado.traspasosDe(san))[sale], isNull);
      // La del 15 dic no la pagó: queda atrasada a su nombre.
      expect(de(cuadreDe(san), sale).deudas.any((DeudaDeCuota d) => d.entrega == 5), isTrue);
    });

    test('quien paga marca enviado y solo ella; quien no es dueña no cancela', () {
      final Miembro sale = quienPuedeSalir()!;
      final SalidaDeSan s = estado.pedirSalir(oficinaViva(), sale)!;
      estado.aceptarSalida(s.id, tomador: Gente.rafael);
      expect(estado.adjuntarComprobanteSalida(s.id), isFalse);
      expect(estado.adjuntarComprobanteSalida(s.id, comoQuienPaga: true), isTrue);
      expect(estado.salidaPagada(s.id), isFalse);
      expect(estado.salidaPagada(s.id, comoQuienPaga: true), isTrue);
    });

    test('«Lo tomo yo»: quien organiza puede aunque ya cobre en otra fecha; otra persona, no', () {
      final San san = oficinaViva();
      final Miembro sale = quienPuedeSalir()!;
      // Yokasta cobra el 15 dic y quien sale en otra fecha: aun así puede (es quien organiza).
      expect(noPuedeTomarElNumero(san, Gente.yokasta, sale), isNull);
      // Otra persona que ya cobra en otra fecha sigue sin poder.
      final Miembro otra = sale == Gente.ana ? Gente.ramon : Gente.ana;
      expect(noPuedeTomarElNumero(san, otra, sale),
          'Ya cobras en otra fecha de este san: busca a otra persona.');
      final SalidaDeSan s = estado.pedirSalir(san, sale)!;
      expect(estado.aceptarSalida(s.id, tomador: otra), isFalse);
      expect(estado.aceptarSalida(s.id, tomador: Gente.yokasta), isTrue);
      // Quien no lleva números en el san puede tomarlo.
      final Miembro nueva = Gente.rafael;
      expect(san.numerosDe(nueva), 0);
      expect(noPuedeTomarElNumero(san, nueva, sale), isNull);
    });

    test('quien organiza toma el número: aviso, RD\$ ya pagados, dos fechas, dos cuotas y saldos en cero', () {
      final San san = oficinaViva();
      final Miembro sale = quienPuedeSalir()!;
      // El aviso solo aparece en este caso (quien organiza, en dos fechas).
      final String? aviso = avisoDeDosFechas(san, Gente.yokasta, sale);
      expect(aviso, startsWith('Vas a cobrar en dos fechas: la tuya (15 dic) y la de ${sale.corto} ('));
      expect(aviso, endsWith('También te toca pagar las dos cuotas en cada fecha.'));
      expect(avisoDeDosFechas(san, Gente.rafael, sale), isNull);
      final CuentaDeSalida cuenta = cuentaDeSalida(san, sale);
      // Las 5 fechas vencidas (hasta el 30 nov) a RD$2,000: 10,000, menos las que no pagó.
      expect(cuenta.pagado, cuenta.cuotas * 2000);
      final SalidaDeSan s = estado.pedirSalir(san, sale)!;
      expect(estado.aceptarSalida(s.id, tomador: Gente.yokasta), isTrue);
      expect(estado.salidaPorId(s.id)!.monto, cuenta.pagado);
      expect(estado.adjuntarComprobanteSalida(s.id), isTrue);
      expect(estado.salidaPagada(s.id), isTrue);
      expect(estado.confirmarSalida(s.id, comoQuienSale: true), isTrue);
      final San despues = sanPorId('oficina')!;
      expect(despues.numerosDe(Gente.yokasta), 2);
      expect(despues.numerosDe(sale), 0);
      expect(despues.cuotaDe(Gente.yokasta), 4000);
      final List<EntregaDelSan> es = entregasDe(despues);
      final List<int> suyas = <int>[
        for (final EntregaDelSan e in es)
          if (e.cobran.any(((Miembro, int) c) => c.$1 == Gente.yokasta)) e.indice,
      ];
      expect(suyas.length, 2);
      // Desde la confirmación paga las dos cuotas en cada fecha; antes, una.
      final int desde = estado.salidaPorId(s.id)!.desdeEntrega;
      final List<Traspaso> t = estado.traspasosDe(despues);
      expect(despues.cuotaDeUnidades(unidadesEn(despues, desde, t)[Gente.yokasta]!), 4000);
      expect(despues.cuotaDeUnidades(unidadesEn(despues, 0, t)[Gente.yokasta]!), 2000);
      // Más adelante, con esas fechas vencidas y pagadas: saldos en cero y dos cobros en el archivo.
      sinTerminar.pasarDias(60);
      addTearDown(sinTerminar.reiniciar);
      for (final EntregaDelSan e in es) {
        if (e.indice < desde) continue;
        for (final (Miembro, Miembro, int) x in transferenciasDeEntrega(despues, e, t)) {
          estado.sellarParaPrueba('oficina', e.indice, x.$1, EstadoMovimiento.confirmado, e.fecha);
        }
      }
      final Cuadre c = cuadreDe(sanPorId('oficina')!);
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(de(c, sale).textoSaldo, 'Al día');
      expect(c.filas.where((FilaCuadre f) => f.miembro == Gente.yokasta).length, 1);
      final List<List<String>> mov = filasDeMovimientos(c);
      final int cobros = mov
          .where((List<String> x) => x[2] == 'Cobra ${Gente.yokasta.nombre}' && x[3] == 'Cobro')
          .length;
      expect(cobros, 2);
    });

    test('una sola solicitud abierta por persona; cancelar la libera', () {
      final Miembro sale = quienPuedeSalir()!;
      final SalidaDeSan s = estado.pedirSalir(oficinaViva(), sale)!;
      expect(estado.pedirSalir(oficinaViva(), sale), isNull);
      // Solo cancela quien la pidió.
      expect(estado.cancelarSalida(s.id, como: Gente.yokasta), isFalse);
      expect(estado.cancelarSalida(s.id, como: sale), isTrue);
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

  group('san que se rifa (0.16.3)', () {
    test('quien ya ganó no sale: queda debiendo; quien no ganó sale pasando su puesto', () {
      final San san = sanPorId('barrio')!;
      expect(san.seRifa, isTrue);
      final Set<Miembro> ganaron = <Miembro>{
        for (final Rifa r in estado.rifasDe(san))
          for (final Boleto b in r.salieron) b.miembro,
      };
      expect(ganaron, isNotEmpty);
      final Miembro gano = ganaron.first;
      expect(cuentaDeSalida(san, gano).yaCobro, isTrue);
      expect(cuentaDeSalida(san, gano).puedeSalir, isFalse);
      expect(estado.pedirSalir(san, gano), isNull);

      Miembro? sale;
      for (final Participacion p in san.participaciones) {
        if (p.numeros <= 0 || ganaron.contains(p.miembro) || p.miembro == Gente.yokasta) continue;
        if (cuentaDeSalida(san, p.miembro).puedeSalir) {
          sale = p.miembro;
          break;
        }
      }
      expect(sale, isNotNull);
      final int numeros = san.numerosDe(sale!);
      final SalidaDeSan s = estado.pedirSalir(san, sale)!;
      expect(estado.aceptarSalida(s.id, tomador: Gente.rafael), isTrue);
      estado.adjuntarComprobanteSalida(s.id, comoQuienPaga: true);
      expect(estado.salidaPagada(s.id, comoQuienPaga: true), isTrue);
      expect(estado.confirmarSalida(s.id, comoQuienSale: true), isTrue);
      final San despues = sanPorId('barrio')!;
      expect(despues.numerosDe(Gente.rafael), numeros);
      expect(despues.numerosDe(sale), 0);
      final Cuadre c = cuadreDe(despues);
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(de(c, sale).textoSaldo, 'Al día');
    });
  });

  group('una sola fuente (0.16.3)', () {
    test('confirmar un pago en Cuotas se ve igual en el libro y en el cuadre', () {
      final San san = sanPorId('oficina')!;
      final int k = fechaActualDe(san);
      Movimiento? deWanda() {
        for (final Movimiento x in movimientosDe(sanPorId('oficina')!)) {
          if (x.tipo == TipoMovimiento.cuota && x.de == Gente.wanda && x.fecha == k && x.para != Gente.wanda) {
            return x;
          }
        }
        return null;
      }

      estado.confirmarPago(Gente.wanda);
      expect(estado.cuotasOficina.firstWhere((CuotaMiembro q) => q.miembro == Gente.wanda).estado,
          EstadoCuota.confirmado);
      final Movimiento? m = deWanda();
      if (m != null) expect(m.estado, EstadoMovimiento.confirmado);
      // Confirmar otra vez no añade nada.
      final int antes = movimientosDe(sanPorId('oficina')!).length;
      estado.confirmarPago(Gente.wanda);
      expect(movimientosDe(sanPorId('oficina')!).length, antes);
    });
  });
}
