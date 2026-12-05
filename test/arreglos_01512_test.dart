import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/ayudas.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/sin_terminar.dart';

/// 0.15.12: una sola puerta para leer un san, un solo algoritmo de sorteo que sobrevive a
/// recargar, nadie en dos fechas, ganancia completa y los textos de ayuda exactos.
void main() {
  tearDown(() {
    rolesDePrueba = null;
    estado.limpiarDivisiones();
  });

  group('E · una sola puerta para leer un san', () {
    test('lo que se lee por nombre y por id es el mismo san', () {
      expect(contabilidad.id, 'contabilidad');
      expect(sanPorId('contabilidad') == contabilidad, isTrue);
      expect(sanPorId('barrio') == barrio, isTrue);
      expect(<String>{for (final San s in sanesTodos) s.id}.length, sanesTodos.length);
    });

    test('aceptar una división cambia el san que sale por la puerta única', () {
      final DivisionDeNumero d = estado.sembrarDivisionPorOrganizar()!;
      final San antes = sanDeDivision(d.contexto.clave)!;
      final int unidades = d.mitadesPasa * antes.escala ~/ 2;
      final int yoAntes = antes.numerosDe(d.contexto.de);
      expect(estado.respondeQuienOrganiza(d.id, acepta: true), isTrue);
      final San despues = sanDeDivision(d.contexto.clave)!;
      expect(despues.numerosDe(d.contexto.de), yoAntes - unidades);
      expect(despues.numeros, antes.numeros);
    });

    test('un san que no admite medios no ofrece ½ y de 2 números pasan enteros', () {
      ContextoDivision c(int mitades, {required bool medios}) => ContextoDivision(
            clave: 'x',
            sanNombre: 'San de prueba',
            mitades: mitades,
            cuotaNumero: 1000,
            cobroNumero: 10000,
            empezo: false,
            organiza: Gente.altagracia,
            enlace: 'misan.do/u/x',
            medios: medios,
          );
      expect(c(2, medios: false).puedeDividir, isFalse);
      expect(c(2, medios: true).puedeDividir, isTrue);
      expect(c(4, medios: false).puedeDividir, isTrue);
      expect(c(4, medios: false).parteValida(2), isTrue);
      expect(c(4, medios: false).parteValida(1), isFalse);
      expect(c(4, medios: false).parteValida(3), isFalse);
      // De 2 números nadie queda con 1½, ni con medios.
      expect(c(4, medios: true).parteValida(1), isFalse);
      expect(c(2, medios: true).parteValida(1), isTrue);
      // Nunca un miembro con 0.
      expect(c(4, medios: true).parteValida(0), isFalse);
      expect(c(4, medios: true).parteValida(4), isFalse);
      expect(() => estado.crearDivision(c(2, medios: false), nombre: 'Ana', celular: '809-555-0000', mitadesPasa: 1),
          throwsArgumentError);
    });

    test('el san que se rifa no se divide ni admite medio número', () {
      expect(contextoDeSan(barrio), isNull);
      expect(
        () => SanNuevo(
          nombre: 'San de la rifa',
          cuota: 1000,
          participantes: 10,
          calendario: const Calendario(Frecuencia.mensual, <int>[27]),
          primerPago: DateTime(2027, 1, 27),
          organiza: Gente.yokasta,
          orden: OrdenSan.rifaCadaEntrega,
          medios: true,
        ),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => e.message, 'mensaje',
            'En un san que se rifa no se admite medio número.')),
      );
    });

    test('una división desde la invitación llega a quien organiza', () {
      final PedidoPropio pedido = const PedidoPropio(4, 1);
      final ContextoDivision? c = contextoDeInvitacion(sanAlmacen, pedido);
      expect(c, isNotNull);
      expect(c!.sanId, sanAlmacen.codigo);
      expect(c.de, Gente.yokasta);
      expect(c.organiza, sanAlmacen.organiza);
      expect(sanDeDivision(c.clave), isNotNull);
    });
  });

  group('A · «Repetir el sorteo» compara con un solo algoritmo y sobrevive a recargar', () {
    Map<String, int?> hoy(San san) => <String, int?>{
          for (int f = 0; f < san.cobros.length; f++)
            for (final Cobro c in san.cobros[f]) c.miembro.nombre: f,
        };

    test('sin tocar nada sale igual; mover a mano a dos personas lo delata con sus nombres', () {
      final Armado lista = armadoInicial(contabilidad, sinFechas: true);
      final String clave = contabilidad.clave!;
      final Map<String, int?> actual = hoy(contabilidad);
      expect(repetirSorteo(lista, clave, actual).saleIgual, isTrue);

      final List<String> nombres =
          actual.keys.where((String n) => actual[n] != null).toList();
      String? a;
      String? b;
      for (final String x in nombres) {
        for (final String y in nombres) {
          if (actual[x] != actual[y]) {
            a = x;
            b = y;
          }
        }
      }
      expect(a, isNotNull);
      final Map<String, int?> movido = Map<String, int?>.of(actual);
      movido[a!] = actual[b!];
      movido[b] = actual[a];
      final RepeticionSorteo r = repetirSorteo(lista, clave, movido);
      expect(r.saleIgual, isFalse);
      expect(r.texto.startsWith('Ya no sale igual'), isTrue);
      expect(r.movidos.length, 2);
      final Miembro ma = Gente.todos.followedBy(GenteConta.todos).firstWhere((Miembro m) => m.nombre == a);
      expect(r.movidos.contains(ma.corto), isTrue);
    });

    test('Contabilidad queda como la dejó el algoritmo que la compara', () {
      final SorteoGuardado g = estado.sorteoDe('contabilidad')!;
      expect(g.clave, contabilidad.clave);
      final Armado re = g.antes.acomodar(semilla: g.clave).armado;
      for (final PersonaArmada p in g.antes.personas) {
        if (g.antes.numerosDe(p.id) == 0) continue;
        expect(re.fechaDe(p.id), isNotNull, reason: p.miembro.nombre);
      }
    });

    test('lo sorteado se guarda y, al reconstruir el estado desde el almacén, sigue igual', () {
      final AlmacenEnMemoria mem = AlmacenEnMemoria();
      final EstadoApp uno = EstadoApp()..usarAlmacen(mem);
      final Armado lista = armadoInicial(contabilidad, sinFechas: true);
      uno.guardarSorteo('otro-san', lista, 'ABCD-1234');
      expect(mem.datos.keys.any((String k) => k == EstadoApp.claveSorteos), isTrue);
      final EstadoApp dos = EstadoApp()..usarAlmacen(mem);
      final SorteoGuardado? g = dos.sorteoDe('otro-san');
      expect(g, isNotNull);
      expect(g!.clave, 'ABCD-1234');
      final RepeticionSorteo r = repetirSorteo(g.antes, g.clave, <String, int?>{
        for (final PersonaArmada p in g.antes.personas)
          p.miembro.nombre: g.antes.acomodar(semilla: g.clave).armado.fechaDe(p.id),
      });
      expect(r.saleIgual, isTrue);
    });
  });

  group('B · nadie cobra en dos fechas', () {
    test('repartirCobros y acomodar ponen a cada persona en una sola fecha', () {
      final List<Participacion> gente = <Participacion>[
        for (int i = 0; i < 9; i++) Participacion(Gente.todos[i], <int>[3, 3, 3, 2, 2, 2, 1, 1, 1][i]),
      ];
      for (final String clave in <String>['AAAA-1111', 'BBBB-2222', 'CCCC-3333', 'DDDD-4444']) {
        final List<List<Cobro>> bins =
            repartirCobros(gente: gente, fechas: 3, porFecha: 6, clave: clave);
        final List<Miembro> todos = <Miembro>[for (final List<Cobro> f in bins) for (final Cobro c in f) c.miembro];
        expect(todos.toSet().length, todos.length, reason: clave);
        for (final List<Cobro> f in bins) {
          expect(f.fold<int>(0, (int s, Cobro c) => s + c.numeros) <= 6, isTrue, reason: clave);
        }
        for (final Cobro c in bins.expand((List<Cobro> f) => f)) {
          expect(c.numeros, gente.firstWhere((Participacion p) => p.miembro == c.miembro).numeros);
        }
      }
    });

    test('quien no cabe entero se queda fuera, no se parte', () {
      final List<Participacion> gente = <Participacion>[
        Participacion(Gente.ana, 3),
        Participacion(Gente.ramon, 3),
        Participacion(Gente.massiel, 3),
      ];
      final List<List<Cobro>> bins = repartirCobros(gente: gente, fechas: 2, porFecha: 4, clave: 'AAAA-1111');
      expect(bins.expand((List<Cobro> f) => f).length, 2);
      expect(quienNoCabe(gente: gente, fechas: 2, porFecha: 4, clave: 'AAAA-1111').length, 1);
    });

    test('SanNuevo no admite un tope mayor que los números de una fecha', () {
      expect(
        () => SanNuevo(
          nombre: 'San de prueba',
          cuota: 1000,
          participantes: 10,
          calendario: const Calendario(Frecuencia.mensual, <int>[27]),
          primerPago: DateTime(2027, 1, 27),
          organiza: Gente.yokasta,
          modalidad: ModalidadSan.porNumeros,
          topeNumeros: 11,
          numerosPorFecha: 10,
        ),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => e.message, 'mensaje',
            'Una persona no puede llevar más números de los que se cobran en una fecha (10).')),
      );
    });
  });

  group('C · la ganancia completa', () {
    San turnos({int pct = 5, int proximo = 3}) => San(
          id: 'prueba',
          nombre: 'San de prueba',
          rol: Rol.administras,
          cuota: 1000,
          frecuencia: 'mensual',
          numeros: 4,
          ganancia: 0,
          gananciaPct: pct,
          entrega: 4000,
          fechaCuota: '15 dic',
          fechasFijas: <DateTime>[
            DateTime(2026, 12, 15),
            DateTime(2027, 1, 15),
            DateTime(2027, 2, 15),
            DateTime(2027, 3, 15),
          ],
          proximo: proximo,
          tuNumero: 3,
          administradora: 'Yokasta R.',
          gracia: 2,
          orden: OrdenSan.papelitos,
          ordenFecha: '1 dic',
          ordenPor: 'Yokasta R.',
          turnos: const <Turno>[
            Turno(1, Gente.ana, '15 dic'),
            Turno(2, Gente.ramon, '15 ene'),
            Turno(3, Gente.yokasta, '15 feb'),
            Turno(4, Gente.pedro, '15 mar'),
          ],
          cuotas: const <CuotaMiembro>[
            CuotaMiembro(Gente.ana, EstadoCuota.confirmado, 'x'),
            CuotaMiembro(Gente.ramon, EstadoCuota.confirmado, 'x'),
            CuotaMiembro(Gente.yokasta, EstadoCuota.propia, 'x'),
            CuotaMiembro(Gente.pedro, EstadoCuota.pendiente, 'x'),
          ],
        );

    test('quien organiza ve su ganancia total y lo que lleva', () {
      final San s = turnos();
      expect(s.gananciaDeQuienOrganiza, (total: 600, llevas: 400));
      expect(s.lineaTuGanancia, 'Tu ganancia: RD\$600 en todo el san · llevas RD\$400');
    });

    test('sin ganancia no hay línea', () {
      expect(turnos(pct: 0).lineaTuGanancia, isNull);
      expect(oficina.lineaTuGanancia, isNull);
    });

    test('el Excel trae la columna «Ganancia de quien organiza» solo si hay ganancia', () {
      final List<List<String>> con = filasDeSan(turnos());
      expect(con.first.last, 'Ganancia de quien organiza');
      expect(con.every((List<String> f) => f.length == con.first.length), isTrue);
      expect(filasDeSan(turnos(pct: 0)).first.contains('Ganancia de quien organiza'), isFalse);
    });
  });

  group('F · cabos sueltos', () {
    test('un borrador con 1½ no se corrige en silencio: no se abre', () {
      final SanNuevo ok = SanNuevo(
        nombre: 'San de prueba',
        cuota: 1000,
        participantes: 10,
        calendario: const Calendario(Frecuencia.mensual, <int>[27]),
        primerPago: DateTime(2027, 1, 27),
        organiza: Gente.yokasta,
        modalidad: ModalidadSan.porNumeros,
        medios: true,
        topeNumeros: 4,
        numerosPorFecha: 10,
      );
      final Map<String, Object?> json = sanNuevoAJson(ok)..['topeNumeros'] = 3;
      expect(() => sanNuevoDeJson(json), throwsArgumentError);
    });

    test('los textos de «Por números» y «Dividir mi número» son exactamente estos', () {
      expect(Ayudas.porNumeros.ejemplo,
          'Por ejemplo: quien lleva 3 números de RD\$1,000 paga RD\$3,000 por fecha y cobra 3 veces lo de un número. En los sanes que lo permiten se puede llevar medio número.');
      expect(Ayudas.dividirNumero.ejemplo,
          'Por ejemplo: de 2 números, uno y uno. Si el san admite medio número, de 1 salen medio y medio.');
    });
  });
}
