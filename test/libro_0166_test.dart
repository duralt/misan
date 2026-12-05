import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';
import 'package:misan/salidas.dart';

/// 0.16.6: cierres del libro. Cuota cubierta con una sola verdad, guardados que no se leen se
/// respaldan y se avisan, homónimos que no se adivinan, permisos dentro de las funciones que
/// escriben y pagar una cuota atrasada en su entrega. Cifras a mano.
void main() {
  late AlmacenEnMemoria almacen;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    estado.limpiarDivisiones();
    almacen = AlmacenEnMemoria();
    estado.usarAlmacen(almacen);
  });

  tearDown(() {
    rolesDePrueba = null;
    estado.limpiarDivisiones();
    estado.usarAlmacen(AlmacenEnMemoria());
  });

  String libro() => jsonEncode(<Object?>[for (final RegistroPago r in estado.libroEscrito) r.aJson()]);
  CuotaMiembro cuota(Miembro m) =>
      estado.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro.clave == m.clave);

  group('A · cuota cubierta: una sola verdad', () {
    // San de la oficina: 10 personas, RD$2,000. La entrega en curso es la del 15 dic.
    test('cubrir la del 15 dic de Yudelka B.: ya no se le paga a quien cobra; debe a quien la cubrió', () {
      final San ofi = sanPorId('oficina')!;
      expect(estado.cubrirCuota(ofi, 5, Gente.yudelka), isNotNull);
      final String antes = libro();
      expect(estado.confirmarRevision(ofi, llegaron: <Miembro>[Gente.yudelka], noLlegaron: const <Miembro>[]),
          isFalse);
      expect(estado.confirmarPago(Gente.yudelka), isFalse);
      expect(libro(), antes);
      expect(cuota(Gente.yudelka).detalle, 'La cubrió Yokasta R.');
      final List<DeudaDeCuota> deudas = deudasDe(ofi, Gente.yudelka);
      expect(deudas.length, 1);
      expect(deudas.single.monto, 2000);
      expect(deudas.single.para, Gente.yokasta);
      // Quien cubrió confirma la devolución: sin deudas, y el cuadre del 15 dic suma cero.
      expect(estado.cubiertaPagada(deudas.single.cubierta!.id), isTrue);
      expect(deudasDe(ofi, Gente.yudelka), isEmpty);
      final Cuadre c = cuadreDe(ofi, hoy: DateTime(2026, 12, 15));
      expect(c.filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
      expect(c.filas.firstWhere((FilaCuadre f) => f.miembro == Gente.yudelka).textoSaldo, 'Al día');
    });

    test('lo mismo con una atrasada: Darío S., la del 30 nov', () {
      final San ofi = sanPorId('oficina')!;
      expect(estado.cubrirCuota(ofi, 4, Gente.dario), isNotNull);
      final String antes = libro();
      expect(estado.pagarCuotaAtrasada(ofi, 4, de: Gente.dario, comoQuienPaga: true), isFalse);
      expect(libro(), antes);
      expect(cuota(Gente.dario).detalle, contains('cubrió Yokasta R.'));
      final List<DeudaDeCuota> deudas = deudasDe(ofi, Gente.dario);
      expect(deudas.single.monto, 2000);
      expect(deudas.single.para, Gente.yokasta);
      expect(estado.cubiertaPagada(deudas.single.cubierta!.id), isTrue);
      expect(deudasDe(ofi, Gente.dario), isEmpty);
      expect(cuadreDe(ofi).filas.fold(0, (int a, FilaCuadre f) => a + f.saldo), 0);
    });
  });

  group('B · lo guardado que no se lee no se borra en silencio', () {
    final String buena1 = jsonEncode(RegistroPago(
      sanId: 'oficina',
      entrega: 5,
      de: 'g-wanda',
      para: 'g-yokasta',
      estado: EstadoMovimiento.confirmado,
      cuando: DateTime(2026, 12, 3),
    ).aJson());
    final String buena2 = jsonEncode(RegistroPago(
      sanId: 'oficina',
      entrega: 5,
      de: 'g-junior',
      para: 'g-yokasta',
      estado: EstadoMovimiento.noLlego,
      cuando: DateTime(2026, 12, 3),
    ).aJson());

    void abrir(String texto, {String? respaldo}) {
      final AlmacenEnMemoria a = AlmacenEnMemoria()..guardar(EstadoApp.claveLibro, texto);
      if (respaldo != null) a.guardar(EstadoApp.claveRespaldoLibro, respaldo);
      almacen = a;
      estado.limpiarEnMemoria();
      estado.usarAlmacen(a);
    }

    test('texto roto: libro limpio, copia y aviso', () {
      abrir('no es json');
      expect(estado.libroEscrito, isEmpty);
      expect(almacen.leer(EstadoApp.claveRespaldoLibro), 'no es json');
      expect(estado.libroConProblemas, isTrue);
      expect(estado.filasNoLeidas, 1);
      expect(estado.avisoDelLibro, isTrue);
      estado.cerrarAvisoDelLibro();
      expect(estado.avisoDelLibro, isFalse);
    });

    test('otra versión: copia y aviso', () {
      abrir('{"v":1,"sellos":{}}');
      expect(almacen.leer(EstadoApp.claveRespaldoLibro), '{"v":1,"sellos":{}}');
      expect(estado.libroConProblemas, isTrue);
    });

    test('una fila mala entre tres: se leen las dos buenas', () {
      final String texto = '{"v":2,"pagos":[$buena1,{"s":"oficina"},$buena2],"personas":[]}';
      abrir(texto);
      expect(estado.libroEscrito.length, 2);
      expect(estado.filasNoLeidas, 1);
      expect(almacen.leer(EstadoApp.claveRespaldoLibro), texto);
      expect(cuota(Gente.wanda).estado, EstadoCuota.confirmado);
      expect(cuota(Gente.junior).estado, EstadoCuota.noLlego);
    });

    test('con una copia ya guardada, no se pisa', () {
      abrir('otro roto', respaldo: 'la primera copia');
      expect(almacen.leer(EstadoApp.claveRespaldoLibro), 'la primera copia');
      expect(estado.libroConProblemas, isTrue);
    });
  });

  group('C · dos personas con el mismo nombre al pasar un guardado viejo', () {
    test('lo guardado por nombre no se le atribuye a ninguna', () {
      // En la cooperativa entra, por una división, alguien que se llama igual que otra persona.
      final San coop = sanPorId('cooperativa')!;
      Miembro? divide;
      for (final Participacion p in coop.participaciones) {
        final ContextoDivision? c = contextoDeSan(coop, de: p.miembro);
        if (p.miembro != Gente.yokasta && c != null && c.puedeDividir && c.parteValida(c.mitades > 2 ? 2 : 1)) {
          divide = p.miembro;
          break;
        }
      }
      expect(divide, isNotNull);
      final Miembro tocaya =
          coop.participaciones.map((Participacion p) => p.miembro).firstWhere((Miembro m) => m != divide);
      final ContextoDivision ctx = contextoDeSan(coop, de: divide!)!;
      final DivisionDeNumero d = estado.crearDivision(ctx,
          nombre: tocaya.nombre, celular: '+18095550199', mitadesPasa: ctx.mitades > 2 ? 2 : 1);
      estado.respondeLaOtra(d.id, acepta: true);
      expect(estado.simulaQuienOrganiza(d.id, acepta: true), isTrue);
      expect(sanPorId('cooperativa')!.participaciones.where((Participacion p) => p.miembro.nombre == tocaya.nombre).length,
          2);
      // Un guardado de antes de 0.16.4 confirmaba por nombre.
      final AlmacenEnMemoria viejo = AlmacenEnMemoria()
        ..guardar(EstadoApp.claveDivisiones, almacen.leer(EstadoApp.claveDivisiones)!)
        ..guardar(
            claveRevisiones,
            jsonEncode(<String, Object?>{
              'v': 1,
              'conf': <String, Object?>{
                'cooperativa': <String>[tocaya.nombre],
              },
            }));
      almacen = viejo;
      estado.limpiarEnMemoria();
      estado.usarAlmacen(viejo);
      expect(estado.libroEscrito, isEmpty);
      expect(estado.filasNoLeidas, 1);
      expect(viejo.leer(EstadoApp.claveRespaldoLibro), isNotNull);
    });
  });

  group('D · solo escribe a quien le toca', () {
    test('confirmar donde no se recibe, confirmar la propia cuota o la rifa sin organizarla: nada cambia', () {
      final String antes = libro();
      // En el San familiar cobra Carolina M., no la persona de la sesión.
      expect(
          estado.confirmarRevision(sanPorId('familiar')!,
              llegaron: <Miembro>[Gente.luis], noLlegaron: <Miembro>[Gente.mildred]),
          isFalse);
      expect(estado.pedirOtroComprobante(sanPorId('familiar')!, Gente.luis), isFalse);
      expect(estado.confirmarPago(Gente.yokasta), isFalse);
      expect(estado.marcarNoLlego(Gente.yokasta), isFalse);
      expect(estado.pedirOtraCaptura(Gente.yokasta), isFalse);
      rolesDePrueba = <String, Rol>{'barrio': Rol.participas};
      final EstadoApp e = EstadoApp();
      e.rifarAhora(barrio);
      expect(e.confirmarPagoRifa(barrio, Gente.ana), isFalse);
      expect(libro(), antes);
    });

    test('la devolución la confirma quien cubrió y la marca quien debía', () {
      // Guardado de antes: Ana Lucía F. cubrió la del 30 nov de Darío S.
      final AlmacenEnMemoria viejo = AlmacenEnMemoria()
        ..guardar(
            EstadoApp.claveSalidas,
            jsonEncode(<String, Object?>{
              'v': 1,
              'salidas': <Object?>[],
              'cubiertas': <Object?>[
                <String, Object?>{
                  'id': 'cubierta-1',
                  'sanId': 'oficina',
                  'entrega': 4,
                  'deudor': <String, Object?>{'nombre': 'Darío Santana', 'telefono': '+18495550121'},
                  'cubrio': <String, Object?>{'nombre': 'Ana Lucía Féliz', 'telefono': '+18495550112'},
                  'cuando': '2026-12-01',
                  'pagada': false,
                },
              ],
            }));
      estado.limpiarEnMemoria();
      estado.usarAlmacen(viejo);
      final Cubierta c = estado.cubiertasDe('oficina').single;
      expect(c.cubrio, Gente.ana);
      final String antes = libro();
      expect(estado.marcarDevolucionEnviada(c.id), isFalse);
      expect(estado.cubiertaPagada(c.id), isFalse);
      expect(libro(), antes);
      expect(estado.marcarDevolucionEnviada(c.id, comoQuienPaga: true), isTrue);
      expect(estado.cubiertasDe('oficina').single.enviada, isTrue);
      expect(estado.cubiertaPagada(c.id, comoQuienCubrio: true), isTrue);
    });
  });

  group('E · pagar una cuota atrasada en su entrega', () {
    // Siete personas, RD$2,000. Yokasta R. cobró el 15 nov (entrega 3); la en curso es la del
    // 15 dic (entrega 5). Pedro A. no pagó la del 15 nov.
    San atrasos() => San(
          id: 'atrasos',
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
          turnos: const <Turno>[
            Turno(1, Gente.ana, '15 ago'),
            Turno(2, Gente.ramon, '15 sep'),
            Turno(3, Gente.massiel, '15 oct'),
            Turno(4, Gente.yokasta, '15 nov'),
            Turno(5, Gente.wanda, '30 nov'),
            Turno(6, Gente.junior, '15 dic'),
            Turno(7, Gente.pedro, '15 ene'),
          ],
          cuotas: const <CuotaMiembro>[],
        );

    test('queda enviada en la del 15 nov (no en la en curso); al confirmarla, ya no se debe', () {
      final San san = atrasos();
      final List<EntregaDelSan> es = entregasDe(san);
      for (int k = 0; k <= 4; k++) {
        for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[k], const <Traspaso>[])) {
          if (k == 3 && t.$1 == Gente.pedro) continue;
          estado.sellarParaPrueba(san.id, k, t.$1, EstadoMovimiento.confirmado, es[k].fecha);
        }
      }
      expect(deudasDe(san, Gente.pedro).single.monto, 2000);
      expect(cuentaDeSalida(san, Gente.pedro).pagado, 8000);
      expect(estado.pagarCuotaAtrasada(san, 3, de: Gente.pedro), isFalse);
      expect(estado.pagarCuotaAtrasada(san, 3, de: Gente.pedro, comoQuienPaga: true), isTrue);
      final RegistroPago r = estado.libroEscrito.firstWhere((RegistroPago x) => x.de == Gente.pedro.clave && x.estado == EstadoMovimiento.enviado);
      expect(r.entrega, 3);
      expect(r.para, Gente.yokasta.clave);
      // Quien cobró esa fecha la ve con su fecha.
      final PagoRevisable p = estado.pagosAtrasadosParaRevisar(san).single;
      expect(p.etiqueta, 'Cuota del 15 nov · atrasada');
      expect(p.entrega, 3);
      expect(p.monto, 2000);
      expect(estado.confirmarRevision(san, llegaron: <Miembro>[Gente.pedro], noLlegaron: const <Miembro>[], entrega: 3),
          isTrue);
      expect(deudasDe(san, Gente.pedro), isEmpty);
      expect(estado.pagosAtrasadosParaRevisar(san), isEmpty);
      // 5 cuotas de RD$2,000 pagadas.
      expect(cuentaDeSalida(san, Gente.pedro).pagado, 10000);
    });
  });

  group('F · menores', () {
    test('lo que ya pagaste en Pagos dice lo mismo que el libro', () {
      for (final PagoDeYokasta p in estado.pagosHechosDeYokasta()) {
        final San san = sanPorId(p.san.id)!;
        final EntregaDelSan e = entregasDe(san).firstWhere((EntregaDelSan x) => x.fecha == p.fecha);
        for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, estado.traspasosDe(san))) {
          if (t.$1 != Gente.yokasta) continue;
          expect(estado.pagoEn(san, e.indice, Gente.yokasta, t.$2)?.estado, EstadoMovimiento.confirmado,
              reason: '${san.id} ${p.fecha}');
        }
      }
      expect(estado.pagosHechosDeYokasta().length, 4);
    });

    test('a quien ya cobró no se le devuelve nada al salir', () {
      // San de la cuadra: Ramón P. cobró el 30 sep.
      final CuentaDeSalida c = cuentaDeSalida(sanPorId('demo-deuda')!, Gente.ramon);
      expect(c.yaCobro, isTrue);
      expect(c.pagado, 0);
    });
  });
}
