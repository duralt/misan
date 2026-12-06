import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show miembroImportado;
import 'package:misan/libro.dart';
import 'package:misan/paises.dart';
import 'package:misan/salidas.dart';

/// 0.16.4: el libro de movimientos es la única fuente del estado de los pagos. Cuotas, Confirmar
/// pagos, Inicio, Pagos, el estado de cuenta y el cuadre son vistas del libro y dicen lo mismo.
/// Las cifras están hechas a mano.
void main() {
  late AlmacenEnMemoria almacen;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.limpiarDivisiones();
    almacen = AlmacenEnMemoria();
    estado.usarAlmacen(almacen);
  });

  tearDown(() {
    estado.limpiarDivisiones();
    estado.usarAlmacen(AlmacenEnMemoria());
  });

  /// Recargar la página: el estado se vuelve a armar desde lo guardado.
  void recargar() {
    estado.limpiarEnMemoria();
    estado.usarAlmacen(almacen);
  }

  FilaCuadre de(Cuadre c, Miembro m) => c.filas.firstWhere((FilaCuadre f) => f.miembro.clave == m.clave);
  CuotaMiembro cuota(Miembro m) =>
      estado.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro.clave == m.clave);
  List<Miembro> atrasadosEnInicio() => <Miembro>[
        for (final CuotaMiembro q in estado.cuotasOficina)
          if (q.estado == EstadoCuota.atrasado || q.estado == EstadoCuota.noLlego) q.miembro,
      ];

  group('«La cubro yo»', () {
    // San de la oficina: RD$2,000 por quincena. Darío S. no pagó la del 30 nov (la cobró Wanda E.).
    test('después de cubrir, Cuotas, Inicio y el cuadre dicen lo mismo; al pagar, todo queda al día', () {
      final San ofi = sanPorId('oficina')!;
      expect(cuota(Gente.dario).estado, EstadoCuota.atrasado);
      expect(cuota(Gente.dario).detalle, 'Debe la del 30 nov y la del 15 dic');
      Cuadre c = cuadreDe(ofi);
      expect(de(c, Gente.dario).textoSaldo, 'Debe RD\$2,000');
      expect(de(c, Gente.wanda).textoSaldo, 'Se le debe RD\$2,000');
      expect(de(c, Gente.yokasta).textoSaldo, 'Al día');

      final Cubierta? cubierta = estado.cubrirCuota(ofi, 4, Gente.dario);
      expect(cubierta, isNotNull);
      // Cuotas: sigue debiendo, ahora a quien organiza.
      expect(cuota(Gente.dario).estado, EstadoCuota.atrasado);
      expect(cuota(Gente.dario).detalle, 'Debe la del 30 nov (la cubrió Yokasta R.) y la del 15 dic');
      // Inicio: «Cobrar 3 cuotas» (Yudelka B., Franklin T. y Darío S.) y Darío S. atrasado.
      expect(estado.debenOficina, 3);
      expect(atrasadosEnInicio(), <Miembro>[Gente.dario]);
      expect(estado.atrasadosDe(ofi), 1);
      // Pagos: lo que te llega no cambia.
      expect(estado.llegadoOficina, 8000);
      expect(estado.porConfirmarOficina, 2);
      // El cuadre: Darío S. le debe RD$2,000 a Yokasta R.; a Wanda E. ya le llegó.
      c = cuadreDe(ofi);
      expect(de(c, Gente.dario).textoSaldo, 'Debe RD\$2,000');
      expect(de(c, Gente.dario).deudas.single.para, Gente.yokasta);
      expect(de(c, Gente.dario).deudas.single.texto,
          'Debe RD\$2,000 a Yokasta R., que cubrió su cuota del 30 nov');
      expect(de(c, Gente.wanda).textoSaldo, 'Al día');
      expect(de(c, Gente.yokasta).textoSaldo, 'Se le debe RD\$2,000');

      // Recargar no cambia nada.
      recargar();
      expect(cuota(Gente.dario).detalle, 'Debe la del 30 nov (la cubrió Yokasta R.) y la del 15 dic');
      expect(de(cuadreDe(ofi), Gente.yokasta).textoSaldo, 'Se le debe RD\$2,000');

      // Darío S. le paga a Yokasta R.: al día en todas partes.
      final String id = estado.cubiertasDe('oficina').single.id;
      expect(estado.cubiertaPagada(id), isTrue);
      expect(cuota(Gente.dario).estado, EstadoCuota.pendiente);
      expect(cuota(Gente.dario).detalle, 'Vence el 15 dic');
      expect(atrasadosEnInicio(), isEmpty);
      expect(estado.atrasadosDe(ofi), 0);
      expect(estado.debenOficina, 3);
      c = cuadreDe(ofi);
      expect(de(c, Gente.dario).textoSaldo, 'Al día');
      expect(de(c, Gente.dario).deudas, isEmpty);
      expect(de(c, Gente.yokasta).textoSaldo, 'Al día');
      expect(de(c, Gente.wanda).textoSaldo, 'Al día');
      expect(c.linea, 'Todo cuadra.');
      expect(estado.historialDe(sanPorId('oficina')!, Gente.dario)[1].estado, EstadoCuota.confirmado);
    });
  });

  group('salida y división aplicadas', () {
    test('quien salió ya no debe en Cuotas ni en Inicio; quien tomó el número sí, con su cuota', () {
      final Miembro nueva = miembroImportado('Lucía Marte', '+18095550177');
      final SalidaDeSan s = estado.pedirSalir(sanPorId('oficina')!, Gente.franklin)!;
      expect(estado.aceptarSalida(s.id, tomador: nueva), isTrue);
      expect(estado.adjuntarComprobanteSalida(s.id, comoQuienPaga: true), isTrue);
      expect(estado.salidaPagada(s.id, comoQuienPaga: true), isTrue);
      // El pago de la salida está en el libro, enviado, con comprobante.
      final RegistroPago p = estado.libroEscrito.firstWhere((RegistroPago r) => r.tramite == s.id);
      expect(p.estado, EstadoMovimiento.enviado);
      expect(p.comprobante, isTrue);
      expect(p.de, nueva.clave);
      expect(p.para, 'g-franklin');
      expect(estado.confirmarSalida(s.id, comoQuienSale: true), isTrue);

      void revisar() {
        final List<CuotaMiembro> cuotas = estado.cuotasOficina;
        expect(cuotas.any((CuotaMiembro c) => c.miembro.clave == Gente.franklin.clave), isFalse);
        final CuotaMiembro suya = cuotas.firstWhere((CuotaMiembro c) => c.miembro.clave == nueva.clave);
        expect(suya.estado, EstadoCuota.pendiente);
        expect(suya.detalle, 'Vence el 15 dic');
        // «Cobrar 3 cuotas»: Yudelka B., Darío S. y Lucía M.
        expect(estado.debenOficina, 3);
        expect(cuotas.length, 10);
        expect(sanPorId('oficina')!.cuotaDe(cuotas.firstWhere((CuotaMiembro c) => c.miembro.clave == nueva.clave).miembro),
            2000);
      }

      revisar();
      recargar();
      revisar();
    });

    test('una división con el san andando: el pago va al libro, solo lo marca quien paga y se guarda', () {
      final San conta = contabilidad;
      Participacion? elegida;
      for (final Participacion p in conta.participaciones) {
        if (p.miembro == Gente.yokasta || p.numeros < 2) continue;
        final ContextoDivision? c = contextoDeSan(conta, de: p.miembro);
        if (c == null || !c.puedeDividir || !c.parteValida(2)) continue;
        if (cuentaDeSalida(conta, p.miembro).yaCobro) continue;
        elegida = p;
        break;
      }
      expect(elegida, isNotNull);
      final Miembro quien = elegida!.miembro;
      final int antes = conta.cuotaDe(quien);
      final DivisionDeNumero d = estado.crearDivision(contextoDeSan(conta, de: quien)!,
          nombre: 'Lucía Marte', celular: '+18095550177', mitadesPasa: 2);
      estado.respondeLaOtra(d.id, acepta: true);
      expect(estado.respondeQuienOrganiza(d.id, acepta: true), isTrue);
      expect(estado.divisionPorId(d.id)!.pagoEstado, EstadoPagoDivision.esperando);
      // Solo quien paga adjunta y marca pagado (la demostración hace de esa persona).
      expect(estado.adjuntarComprobanteDivision(d.id), isFalse);
      expect(estado.adjuntarComprobanteDivision(d.id, comoQuienPaga: true), isTrue);
      expect(estado.divisionPagada(d.id), isFalse);
      expect(estado.divisionPagada(d.id, comoQuienPaga: true), isTrue);
      expect(estado.libroEscrito.firstWhere((RegistroPago r) => r.tramite == d.id).estado,
          EstadoMovimiento.enviado);
      expect(estado.confirmarPagoDivision(d.id, llego: true, comoQuienDivide: true), isTrue);
      expect(estado.libroEscrito.firstWhere((RegistroPago r) => r.tramite == d.id).estado,
          EstadoMovimiento.confirmado);

      void revisar() {
        final San ahora = sanPorId('contabilidad')!;
        final Miembro nueva = estado.miembroDeDivision(estado.divisionPorId(d.id)!);
        expect(ahora.cuotaDe(nueva), 1000);
        expect(ahora.cuotaDe(quien), antes - 1000);
        expect(cuadreDe(ahora).filas.any((FilaCuadre f) => f.miembro.clave == nueva.clave), isTrue);
      }

      revisar();
      expect(almacen.leer(EstadoApp.claveDivisiones), isNotNull);
      recargar();
      expect(estado.divisionPorId(d.id)!.fase, EstadoDivision.aceptada);
      revisar();
    });
  });

  group('identidad: por persona, no por nombre ni por celular', () {
    final Miembro a = Miembro(
        id: 'p-nena-1', 'Nena Rosario', 'Nena R.', 'NR', telefono: '+18095550166', cuenta: Gente.ana.cuenta);
    final Miembro b = Miembro(
        id: 'p-nena-2', 'Nena Rosario', 'Nena R.', 'NR', telefono: '+18295550188', cuenta: Gente.ana.cuenta);

    /// RD$1,000 por mes: cobra Nena (a) el 15 dic, Yokasta R. el 15 ene, Nena (b) el 15 feb y
    /// Pedro A. el 15 mar. La entrega en curso es la del 15 ene: le pagan a Yokasta R.
    San sanDeDos(Miembro primera) => San(
          id: 'dos-nenas',
          nombre: 'San de las dos Nenas',
          rol: Rol.administras,
          cuota: 1000,
          frecuencia: 'mensual',
          numeros: 4,
          ganancia: 0,
          entrega: 4000,
          fechaCuota: '15 ene',
          proximo: 2,
          tuNumero: 2,
          administradora: 'Yokasta R.',
          gracia: 2,
          orden: OrdenSan.papelitos,
          ordenFecha: '1 dic',
          ordenPor: 'Yokasta R.',
          turnos: <Turno>[
            Turno(1, primera, '15 dic'),
            const Turno(2, Gente.yokasta, '15 ene'),
            Turno(3, b, '15 feb'),
            const Turno(4, Gente.pedro, '15 mar'),
          ],
          cuotas: const <CuotaMiembro>[],
        );

    void preparar(San san) {
      // La del 15 dic la pagaron todos; la del 15 ene la mandaron las dos Nenas.
      for (final Miembro m in <Miembro>[Gente.yokasta, b, Gente.pedro]) {
        estado.sellarParaPrueba(san.id, 0, m, EstadoMovimiento.confirmado, DateTime(2026, 12, 15));
      }
      for (final Miembro m in <Miembro>[a, b]) {
        estado.sellarParaPrueba(san.id, 1, m, EstadoMovimiento.enviado, DateTime(2027, 1, 10));
      }
    }

    EstadoCuota en(San san, Miembro m) =>
        estado.cuotasDe(san).firstWhere((CuotaMiembro c) => c.miembro.clave == m.clave).estado;

    test('confirmar a una Nena no confirma a la otra, en ninguna pantalla', () {
      final San san = sanDeDos(a);
      preparar(san);
      expect(en(san, a), EstadoCuota.porConfirmar);
      expect(en(san, b), EstadoCuota.porConfirmar);
      estado.confirmarRevision(san, llegaron: <Miembro>[a], noLlegaron: const <Miembro>[]);
      // Cuotas.
      expect(en(san, a), EstadoCuota.confirmado);
      expect(en(san, b), EstadoCuota.porConfirmar);
      // Confirmar pagos.
      final List<PagoRevisable> pagos = estado.pagosParaRevisar(san);
      expect(pagos.length, 2);
      expect(pagos.firstWhere((PagoRevisable p) => p.de.clave == a.clave).estado, EstadoRevision.confirmado);
      expect(pagos.firstWhere((PagoRevisable p) => p.de.clave == b.clave).estado, EstadoRevision.porRevisar);
      // Inicio: «Confirmados RD$1,000 · Faltan RD$2,000».
      expect(estado.avanceDe(san)!.texto, 'Confirmados RD\$1,000 · Faltan RD\$2,000');
      // Estado de cuenta.
      expect(estado.historialDe(san, a).first.estado, EstadoCuota.confirmado);
      expect(estado.historialDe(san, b).first.estado, EstadoCuota.porConfirmar);
      // El cuadre del 15 ene: a, al día; b, enviado y falta confirmar; Pedro A. debe la suya.
      final Cuadre c = cuadreDe(san, hoy: DateTime(2027, 1, 15));
      expect(de(c, a).textoSaldo, 'Al día');
      expect(de(c, b).textoSaldo, 'Enviado, falta confirmar');
      expect(de(c, Gente.pedro).textoSaldo, 'Debe RD\$1,000');
      expect(de(c, Gente.yokasta).textoSaldo, 'Se le debe RD\$2,000');
      expect(c.porCuadrar, 1000);
    });

    test('cambiar el celular de alguien no pierde sus pagos confirmados', () {
      preparar(sanDeDos(a));
      estado.confirmarRevision(sanDeDos(a), llegaron: <Miembro>[a], noLlegaron: const <Miembro>[]);
      final Miembro otroCelular = miembroConTelefono(a, '+18495550199');
      expect(otroCelular.clave, a.clave);
      final San san = sanDeDos(otroCelular);
      expect(en(san, otroCelular), EstadoCuota.confirmado);
      expect(de(cuadreDe(san, hoy: DateTime(2027, 1, 15)), otroCelular).textoSaldo, 'Al día');
    });

    test('un guardado de antes (por nombre y por celular) pasa al libro por persona', () {
      final AlmacenEnMemoria viejo = AlmacenEnMemoria()
        ..guardar(
            claveRevisiones,
            jsonEncode(<String, Object?>{
              'v': 1,
              'oficina': <String, Object?>{
                'conf': <String>['Wanda Encarnación'],
                'no': <String>[],
                'otro': <String>[],
              },
              'conf': <String, Object?>{},
              'no': <String, Object?>{},
              'otro': <String, Object?>{},
              'cuando': <String, Object?>{},
            }))
        ..guardar(
            'misan.libro.v1',
            jsonEncode(<String, Object?>{
              'v': 1,
              'sellos': <String, Object?>{
                'oficina|5|+18295550117': <String, Object?>{'e': 'noLlego', 'c': '2026-12-03'},
              },
            }));
      estado.limpiarEnMemoria();
      estado.usarAlmacen(viejo);
      expect(cuota(Gente.wanda).estado, EstadoCuota.confirmado);
      expect(cuota(Gente.junior).estado, EstadoCuota.noLlego);
      final String guardado = viejo.leer(EstadoApp.claveLibro)!;
      expect(guardado.contains('"de":"g-wanda"'), isTrue);
      expect(guardado.contains('"de":"g-junior"'), isTrue);
    });
  });

  group('las mismas cifras en todas partes', () {
    test('San de la oficina: Cuotas, Confirmar pagos, Inicio y Pagos; confirmar en un sitio se ve en todos', () {
      final San ofi = sanPorId('oficina')!;
      void cifras(int confirmados, int porConfirmar, String linea) {
        // Cuotas.
        expect(estado.cuotasOficina.where((CuotaMiembro c) => c.estado == EstadoCuota.confirmado).length,
            confirmados);
        expect(estado.porConfirmarOficina, porConfirmar);
        // Confirmar pagos.
        expect(
            estado.pagosParaRevisar(ofi).where((PagoRevisable p) => p.estado == EstadoRevision.porRevisar).length,
            porConfirmar);
        // Inicio y Pagos.
        expect(estado.avanceDe(ofi)!.texto, linea);
        expect(estado.llegadoOficina, confirmados * 2000);
      }

      cifras(4, 2, 'Confirmados RD\$8,000 · Faltan RD\$10,000');
      estado.confirmarRevision(ofi, llegaron: <Miembro>[Gente.wanda], noLlegaron: const <Miembro>[]);
      cifras(5, 1, 'Confirmados RD\$10,000 · Faltan RD\$8,000');
      recargar();
      cifras(5, 1, 'Confirmados RD\$10,000 · Faltan RD\$8,000');
      // El cuadre del 15 dic: Wanda E. confirmada; Junior M. envió y falta confirmar (no debe).
      final Cuadre c = cuadreDe(ofi, hoy: DateTime(2026, 12, 15));
      expect(de(c, Gente.junior).textoSaldo, 'Enviado, falta confirmar');
      expect(de(c, Gente.junior).deudas, isEmpty);
      expect(de(c, Gente.yudelka).textoSaldo, 'Debe RD\$2,000');
      expect(deudasDe(ofi, Gente.junior, hoy: DateTime(2026, 12, 15)), isEmpty);
    });

    test('San de Contabilidad: Confirmar pagos, Inicio y el estado de cuenta; recargar no cambia nada', () {
      final San conta = contabilidad;
      expect(estado.avanceDe(conta)!.texto, 'Confirmados RD\$0 · Faltan RD\$54,000');
      final List<PagoRevisable> pagos =
          estado.pagosParaRevisar(conta).where((PagoRevisable p) => !p.propia).toList();
      final Miembro primero = pagos.first.de;
      estado.confirmarRevision(conta,
          llegaron: <Miembro>[for (final PagoRevisable p in pagos) p.de], noLlegaron: const <Miembro>[]);
      void cifras() {
        expect(estado.avanceDe(conta)!.texto, 'Confirmados RD\$54,000 · Faltan RD\$0');
        expect(estado.pagosParaRevisar(conta).every((PagoRevisable p) => p.estado == EstadoRevision.confirmado),
            isTrue);
        expect(estado.historialDe(conta, primero).first.estado, EstadoCuota.confirmado);
      }

      cifras();
      recargar();
      cifras();
    });
  });

  group('comprobante, y el +1 que no es de ningún país', () {
    test('el libro dice «comprobante: sí» solo cuando lo hay', () {
      final San ofi = sanPorId('oficina')!;
      // Wanda E. no subió comprobante; Junior M. sí.
      estado.confirmarRevision(ofi, llegaron: <Miembro>[Gente.wanda, Gente.junior], noLlegaron: const <Miembro>[]);
      final List<Movimiento> deHoy = movimientosDe(ofi)
          .where((Movimiento x) => x.fecha == 5 && x.tipo == TipoMovimiento.cuota && x.de != x.para)
          .toList();
      expect(deHoy.firstWhere((Movimiento x) => x.de == Gente.wanda).comprobante, isFalse);
      expect(deHoy.firstWhere((Movimiento x) => x.de == Gente.junior).comprobante, isTrue);
      expect(estado.pagosParaRevisar(ofi).firstWhere((PagoRevisable p) => p.de == Gente.wanda).tieneComprobante,
          isFalse);
    });

    test('un +1 sin área posible es «Norteamérica»; con un área válida que no es de otro país, Estados Unidos', () {
      expect(paisDeE164('+12995550123')!.nombre, 'Estados Unidos');
      final Pais p = paisDeE164('+11115550123')!;
      expect(p.nombre, 'Norteamérica');
      expect(p.mas, '+1');
      expect(paisDeE164('+12015550123')!.nombre, 'Estados Unidos');
      expect(paisDeE164('+18095550142')!.nombre, 'República Dominicana');
    });
  });
}
