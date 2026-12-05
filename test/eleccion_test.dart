import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/sin_terminar.dart';

/// «Que la gente elija» (0.13): lo apartado por pedidos cuenta en todo, con y sin medio número.
void main() {
  Miembro quien(String n) => miembroImportado(n, '809-555-0300');

  /// [n] fechas de [porFecha]; cada fila es (nombre, números, fecha).
  Armado montar(int n, int porFecha, List<(String, int, int?)> filas,
      {int escala = 1, int tope = 10, DateTime? hasta, Set<int> abiertas = const <int>{}}) {
    return Armado(
      fechas: <DateTime>[for (int i = 0; i < n; i++) DateTime(2027, 1, 1).add(Duration(days: 14 * i))],
      personas: <PersonaArmada>[
        for (int i = 0; i < filas.length; i++)
          PersonaArmada('p${i + 1}', miembroImportado(filas[i].$1, '809-555-0${100 + i}')),
      ],
      puestos: <Puesto>[
        for (int i = 0; i < filas.length; i++)
          Puesto('p${i + 1}', filas[i].$2, filas[i].$3, filas[i].$3 != null),
      ],
      cupo: n * porFecha,
      porFecha: porFecha,
      tope: tope,
      cuota: 1000,
      escala: escala,
      abiertas: abiertas,
      eligenHasta: hasta,
    );
  }

  final DateTime hasta = DateTime(2026, 12, 10);

  for (final int esc in <int>[1, 2]) {
    final String con = esc == 2 ? ' (con medio número)' : '';
    // Todo en unidades: con escala 2 cada «número» son 2 unidades.
    int u(int numeros) => numeros * esc;

    group('pedidos$con', () {
      Armado base() => montar(2, u(5), <(String, int, int?)>[('Ana', u(3), 0)],
          escala: esc, hasta: hasta, abiertas: <int>{0, 1});

      test('un pedido aparta: baja lo que cabe y lo que queda', () {
        final Armado a = base();
        expect(a.faltanEn(0), u(2));
        expect(a.sinDueno, u(7));
        final Armado b = a.conPedido(PedidoEleccion('e1', quien('Beto'), u(2), 0));
        expect(b.faltanEn(0), 0);
        expect(b.sinDueno, u(5));
        expect(b.apartadoEn(0), u(2));
        final Armado c = b.conPedido(PedidoEleccion('e2', quien('Carla'), u(1)));
        expect(c.faltanEn(0), 0);
        expect(c.faltanEn(1), u(5));
        expect(c.sinDueno, u(4));
        expect(c.apartadoSinFecha, u(1));
        expect(c.fechasCompletas, 1);
      });

      test('no aparta lo que no cabe', () {
        final Armado a = base();
        expect(identical(a.conPedido(PedidoEleccion('e1', quien('Beto'), u(3), 0)), a), isTrue);
        expect(identical(a.conPedido(PedidoEleccion('e1', quien('Beto'), u(8))), a), isTrue);
      });

      test('fechasElegibles solo da las abiertas donde cabe', () {
        final Armado a = montar(3, u(5), <(String, int, int?)>[('Ana', u(4), 0), ('Beto', u(3), 1)],
            escala: esc, hasta: hasta, abiertas: <int>{0, 1});
        expect(a.fechasElegibles(u(1)), <int>[0, 1]);
        expect(a.fechasElegibles(u(2)), <int>[1]);
        expect(a.fechasElegibles(u(3)), isEmpty);
        expect(a.cabeParaElegir(2, u(1)), isFalse);
        expect(a.cabeParaElegir(0, u(1)), isTrue);
        expect(a.cabeParaElegir(0, u(2)), isFalse);
        // Sin fecha límite no está abierto.
        final Armado cerrado = montar(3, u(5), <(String, int, int?)>[], escala: esc, abiertas: <int>{0});
        expect(cerrado.fechasElegibles(u(1)), isEmpty);
        expect(cerrado.cabeParaElegir(0, u(1)), isFalse);
      });

      test('lo apartado cuenta en las sugerencias de «Caben»', () {
        final Armado a = base().conPedido(PedidoEleccion('e1', quien('Beto'), u(1), 0));
        expect(a.faltanEn(0), u(1));
        final int faltan = a.faltanEn(0);
        final List<List<(int, int)>> formas = sugerenciasCupo(faltan, faltan);
        expect(formas, isNotEmpty);
        expect(formas.every((List<(int, int)> f) => f.fold(0, (int s, (int, int) g) => s + g.$1 * g.$2) == faltan),
            isTrue);
      });

      test('aceptar con fecha: queda en esa fecha con «Eligió este turno»', () {
        final Armado a = base().conPedido(PedidoEleccion('e1', quien('Beto'), u(2), 1));
        final int sinAntes = a.sinDueno;
        final Armado b = a.aceptarPedido('e1');
        expect(b.porAceptar, isEmpty);
        expect(b.sinDueno, sinAntes);
        final Puesto p = b.puestos.last;
        expect(p.fecha, 1);
        expect(p.eligio, isTrue);
        expect(p.pedido, isFalse);
        expect(p.numeros, u(2));
        expect(b.persona(p.personaId).nombre, 'Beto');
        expect(b.ocupadosEn(1), u(2));
      });

      test('aceptar sin fecha: va a «Sin turno todavía»', () {
        final Armado b = base().conPedido(PedidoEleccion('e1', quien('Carla'), u(2))).aceptarPedido('e1');
        expect(b.sinFecha.length, 1);
        expect(b.sinFecha.single.eligio, isFalse);
        expect(b.personasSinFecha, 1);
      });

      test('rechazar libera lo apartado', () {
        final Armado a = base();
        final Armado b = a.conPedido(PedidoEleccion('e1', quien('Beto'), u(2), 0));
        final Armado c = b.rechazarPedido('e1');
        expect(c.faltanEn(0), a.faltanEn(0));
        expect(c.sinDueno, a.sinDueno);
        expect(c.porAceptar, isEmpty);
      });

      test('cambiar los números de quien eligió no le quita la marca', () {
        final Armado b = base().conPedido(PedidoEleccion('e1', quien('Beto'), u(1), 1)).aceptarPedido('e1');
        final int i = b.puestos.length - 1;
        final Armado c = b.cambiarPuesto(i, numeros: u(2), fecha: 1);
        expect(c.puestos[i].eligio, isTrue);
        expect(c.puestos[i].pedido, isFalse);
        final Armado d = b.cambiarPuesto(i, numeros: u(1), fecha: 0);
        expect(d.puestos[i].eligio, isFalse);
        expect(d.puestos[i].pedido, isTrue);
      });

      test('la razón de «Listo»: con todo repartido, «Hay 1 persona por aceptar.»', () {
        final Armado a = montar(2, u(2), <(String, int, int?)>[('Ana', u(2), 0), ('Beto', u(1), 1)],
            escala: esc, hasta: hasta, abiertas: <int>{1});
        final Armado b = a.conPedido(PedidoEleccion('e1', quien('Carla'), u(1), 1));
        expect(b.sinDueno, 0);
        expect(b.cuadra, isFalse);
        expect(b.razonPendiente, 'Hay 1 persona por aceptar.');
        final Armado c = b.aceptarPedido('e1');
        expect(c.cuadra, isTrue);
        expect(c.razonPendiente, isNull);
      });
    });

    group('cerrar la elección$con', () {
      Armado preparado() {
        final Armado a = montar(2, u(4), <(String, int, int?)>[
          ('Ana', u(2), 0),
          ('Hugo', u(2), null),
        ], escala: esc, hasta: hasta, abiertas: <int>{1});
        return a
            .conPedido(PedidoEleccion('e1', quien('Beto'), u(2), 1))
            .conPedido(PedidoEleccion('e2', quien('Carla'), u(2)));
      }

      test('con pedidos por aceptar no cierra', () {
        final Armado a = preparado();
        final CierreEleccion c = a.cerrarEleccion(semilla: 'ABCD-EFGH');
        expect(c.cerro, isFalse);
        expect(c.pendientes, 2);
        expect(identical(c.armado, a), isTrue);
        expect(c.armado.eleccionAbierta, isTrue);
      });

      test('cierra, sortea a los sin turno y deja todo cuadrado', () {
        final Armado a = preparado().aceptarPedido('e1').aceptarPedido('e2');
        final CierreEleccion c = a.cerrarEleccion(semilla: 'ABCD-EFGH');
        expect(c.cerro, isTrue);
        expect(c.sorteadas, 2);
        expect(c.armado.eleccionAbierta, isFalse);
        expect(c.armado.abiertas, isEmpty);
        expect(c.armado.personasSinFecha, 0);
        expect(c.armado.cuadra, isTrue);
        // Quien eligió su fecha no se movió.
        final Puesto beto =
            c.armado.puestos.firstWhere((Puesto p) => c.armado.persona(p.personaId).nombre == 'Beto');
        expect(beto.fecha, 1);
        expect(beto.eligio, isTrue);
      });

      test('cerrar sin nadie a quien sortear', () {
        final Armado a = montar(2, u(2), <(String, int, int?)>[('Ana', u(2), 0), ('Beto', u(2), 1)],
            escala: esc, hasta: hasta, abiertas: <int>{1});
        final CierreEleccion c = a.cerrarEleccion();
        expect(c.cerro, isTrue);
        expect(c.sorteadas, 0);
        expect(c.armado.eleccionAbierta, isFalse);
      });
    });
  }

  group('medio número en pedidos', () {
    test('medio número aparta una unidad y cabe donde no cabe uno entero', () {
      final Armado a = montar(2, 4, <(String, int, int?)>[('Ana', 3, 0)],
          escala: 2, hasta: hasta, abiertas: <int>{0, 1});
      expect(a.cabeParaElegir(0, 1), isTrue);
      expect(a.cabeParaElegir(0, 2), isFalse);
      final Armado b = a.conPedido(PedidoEleccion('e1', quien('Beto'), 1, 0));
      expect(b.faltanEn(0), 0);
      expect(b.fechasElegibles(1), <int>[1]);
      expect(b.sinDueno, 4);
    });
  });

  group('guardado', () {
    test('la elección abierta, los pedidos y la excepción se leen de vuelta', () {
      Armado a = montar(2, 4, <(String, int, int?)>[('Ana', 2, 0)],
          escala: 2, hasta: hasta, abiertas: <int>{1});
      a = a.conPedido(PedidoEleccion('e1', quien('Beto'), 1, 1)).conPedido(PedidoEleccion('e2', quien('Carla'), 2));
      a = a.conPersona(a.persona('p1').copiar(excepcion: true));
      a = a.conPedido(PedidoEleccion('e3', quien('Dani'), 1, 1)).aceptarPedido('e3');
      final Armado b = armadoDeJson(armadoAJson(a));
      expect(b.eleccionAbierta, isTrue);
      expect(b.eligenHasta, hasta);
      expect(b.abiertas, <int>{1});
      expect(<(String, int, int?)>[for (final PedidoEleccion e in b.porAceptar) (e.id, e.cantidad, e.fecha)],
          <(String, int, int?)>[('e1', 1, 1), ('e2', 2, null)]);
      expect(b.persona('p1').excepcion, isTrue);
      expect(b.puestos.last.eligio, isTrue);
      expect(b.sinDueno, a.sinDueno);
      expect(b.faltanEn(1), a.faltanEn(1));
    });

    test('un guardado de la versión anterior se lee como «no abierto»', () {
      final Armado a = montar(2, 4, <(String, int, int?)>[('Ana', 2, 0)]);
      final Map<String, Object?> j = armadoAJson(a);
      for (final String k in <String>['abiertas', 'hasta', 'porAceptar']) {
        j.remove(k);
      }
      for (final Object? p in j['personas']! as List<Object?>) {
        (p! as Map<String, Object?>).remove('ex');
      }
      for (final Object? p in j['puestos']! as List<Object?>) {
        (p! as Map<String, Object?>).remove('el');
      }
      final Armado b = armadoDeJson(j);
      expect(b.eleccionAbierta, isFalse);
      expect(b.abiertas, isEmpty);
      expect(b.porAceptar, isEmpty);
      expect(b.persona('p1').excepcion, isFalse);
      expect(b.puestos.single.eligio, isFalse);
      expect(b.sinDueno, a.sinDueno);
    });
  });

  group('excepción al máximo', () {
    test('una fila de Excel por encima del máximo entra con excepción', () {
      final San san = sanDeImportacion(
          <FilaImportada>[
            const FilaImportada(nombre: 'Ana Pérez', telefono: '809-555-0141', numeros: 12, fechaTexto: '17/12/2026'),
            const FilaImportada(nombre: 'Beto Gil', telefono: '809-555-0142', numeros: 8, fechaTexto: '17/12/2026'),
          ],
          1000);
      expect(san.topeNumeros, 10);
      final Armado a = armadoInicial(san);
      expect(a.personas[0].excepcion, isTrue);
      expect(a.personas[1].excepcion, isFalse);
      expect(a.numerosDe('p1'), 12);
    });

    test('con medio número el máximo es de 10 números = 20 mitades', () {
      final San san = sanDeImportacion(
          <FilaImportada>[
            const FilaImportada(nombre: 'Ana Pérez', telefono: '809-555-0141', numeros: 10, medio: true, fechaTexto: '17/12/2026'),
            const FilaImportada(nombre: 'Beto Gil', telefono: '809-555-0142', numeros: 0, medio: true, fechaTexto: '17/12/2026'),
          ],
          1000);
      expect(san.escala, 2);
      expect(san.topeNumeros, 20);
      expect(armadoInicial(san).personas[0].excepcion, isTrue);
      expect(armadoInicial(san).personas[1].excepcion, isFalse);
    });

    test('un san sin pasar del máximo no cambia', () {
      final San san = sanDeImportacion(
          <FilaImportada>[
            const FilaImportada(nombre: 'Ana Pérez', telefono: '809-555-0141', numeros: 3, fechaTexto: '17/12/2026'),
            const FilaImportada(nombre: 'Beto Gil', telefono: '809-555-0142', numeros: 2, fechaTexto: '17/12/2026'),
          ],
          1000);
      expect(san.topeNumeros, 3);
      expect(armadoInicial(san).personas.every((PersonaArmada p) => !p.excepcion), isTrue);
    });
  });

  group('arreglos de la revisión (0.14.0)', () {
    Armado crudo(List<(String, int, int?)> filas, List<PedidoEleccion> pedidos,
        {int n = 2, int porFecha = 6, int escala = 1, Set<int> abiertas = const <int>{0, 1}}) {
      return Armado(
        fechas: <DateTime>[for (int i = 0; i < n; i++) DateTime(2027, 1, 1).add(Duration(days: 14 * i))],
        personas: <PersonaArmada>[
          for (int i = 0; i < filas.length; i++)
            PersonaArmada('p${i + 1}', miembroImportado(filas[i].$1, '809-555-0${100 + i}')),
        ],
        puestos: <Puesto>[
          for (int i = 0; i < filas.length; i++) Puesto('p${i + 1}', filas[i].$2, filas[i].$3),
        ],
        cupo: 100,
        porFecha: porFecha,
        tope: 10,
        cuota: 1000,
        escala: escala,
        abiertas: abiertas,
        eligenHasta: DateTime(2026, 12, 10),
        porAceptar: pedidos,
      );
    }

    test('acomodar no mete a nadie en el hueco de un pedido «que se lo rifen»', () {
      // La fecha 2 tiene 5 libres; el pedido sin fecha aparta 3 y Beto, sin turno, lleva 3.
      final Armado a = crudo(
        <(String, int, int?)>[('Ana', 6, 0), ('Dora', 1, 1), ('Beto', 3, null)],
        <PedidoEleccion>[PedidoEleccion('e1', quien('Carla'), 3)],
      );
      expect(a.faltanEn(1), 5);
      final ResultadoAcomodo r = a.acomodar(semilla: 'ABCD-EFGH');
      final Puesto beto = r.armado.puestos.firstWhere((Puesto p) => p.personaId == 'p3');
      expect(beto.fecha, isNull, reason: 'el hueco es del pedido');
      expect(r.sinLugar.map((PersonaArmada p) => p.nombre), contains('Beto'));
      // Nunca queda sin sitio el pedido ni se llena de más una fecha.
      for (int f = 0; f < 2; f++) {
        expect(r.armado.faltanEn(f), greaterThanOrEqualTo(0));
      }
      expect(r.armado.porAceptar, hasLength(1));
      expect(r.propuestas.every((PropuestaPartir p) => p.personaId != 'p3' || p.partes.every((x) => x.$2 <= 2)), isTrue);
    });

    test('con sitio para todos, se coloca a quien no tiene turno y al pedido le sigue cabiendo', () {
      final Armado a = crudo(
        <(String, int, int?)>[('Beto', 3, null)],
        <PedidoEleccion>[PedidoEleccion('e1', quien('Carla'), 3)],
      );
      final ResultadoAcomodo r = a.acomodar(semilla: 'ABCD-EFGH');
      final Puesto beto = r.armado.puestos.firstWhere((Puesto p) => p.personaId == 'p1');
      expect(beto.fecha, isNotNull);
      expect(<int>[for (int f = 0; f < 2; f++) r.armado.faltanEn(f)].any((int x) => x >= 3), isTrue);
      expect(r.armado.porAceptar, hasLength(1));
    });

    test('un pedido con fecha que se cierra sigue apartando y no se acepta con esa fecha', () {
      final Armado a = crudo(<(String, int, int?)>[], <PedidoEleccion>[
        PedidoEleccion('e1', quien('Carla'), 2, 0),
      ]);
      expect(a.pedidoVigente(a.porAceptar.first), isTrue);
      final Armado b = a.abrirEleccion(<int>{1}, DateTime(2026, 12, 10));
      expect(b.pedidoVigente(b.porAceptar.first), isFalse);
      expect(b.apartadoEn(0), 2);
      expect(identical(b.aceptarPedido('e1'), b), isTrue);
      final Armado c = b.aceptarPedido('e1', sinFecha: true);
      expect(c.porAceptar, isEmpty);
      expect(c.puestos.single.fecha, isNull);
      expect(c.puestos.single.eligio, isFalse);
    });

    test('«Eligió este turno» y «Turno pedido» nunca van juntas', () {
      const Puesto eligio = Puesto('p1', 2, 0, false, true);
      final Puesto movido = eligio.copiar(pedido: true);
      expect(movido.pedido, isTrue);
      expect(movido.eligio, isFalse);
      final Armado a = crudo(<(String, int, int?)>[('Ana', 2, 0), ('Beto', 1, 1)], <PedidoEleccion>[]);
      final Armado b = Armado(
        fechas: a.fechas,
        personas: a.personas,
        puestos: <Puesto>[eligio, a.puestos[1]],
        cupo: a.cupo,
        porFecha: a.porFecha,
        tope: a.tope,
        cuota: a.cuota,
      );
      final Armado c = b.cambiarPuesto(0, numeros: 2, fecha: 1);
      expect(c.puestos.any((Puesto p) => p.pedido && p.eligio), isFalse);
      expect(c.puestos[0].pedido, isTrue);
    });

    test('con medio número una cuota impar no se acepta', () {
      expect(
          () => SanNuevo(
                nombre: 'Impar',
                cuota: 1001,
                participantes: 10,
                calendario: calendarioDeFrecuencia('mensual'),
                primerPago: DateTime(2027, 1, 12),
                organiza: Gente.yokasta,
                medios: true,
              ),
          throwsA(isA<AssertionError>()));
      final SanNuevo par = SanNuevo(
        nombre: 'Par',
        cuota: 1000,
        participantes: 10,
        calendario: calendarioDeFrecuencia('mensual'),
        primerPago: DateTime(2027, 1, 12),
        organiza: Gente.yokasta,
        medios: true,
      );
      expect(par.cuotaDeU(1), 500);
      expect(par.cobroDeU(1), 5000);
    });

    test('cerrar la elección con medio número reparte a quien no eligió, sin partir mitades', () {
      final Armado a = crudo(
        <(String, int, int?)>[('Ana', 6, 0)],
        <PedidoEleccion>[PedidoEleccion('e1', quien('Carla'), 1)],
        porFecha: 10,
        escala: 2,
      );
      final Armado b = a.aceptarPedido('e1');
      final CierreEleccion c = b.cerrarEleccion(semilla: 'ABCD-EFGH');
      expect(c.cerro, isTrue);
      expect(c.armado.eleccionAbierta, isFalse);
      expect(c.armado.personasSinFecha, 0);
      expect(c.sorteadas, 1);
      final Puesto carla = c.armado.puestos.firstWhere((Puesto p) => p.personaId != 'p1');
      expect(carla.numeros, 1);
      expect(carla.fecha, isNotNull);
      for (int f = 0; f < 2; f++) {
        expect(c.armado.faltanEn(f), greaterThanOrEqualTo(0));
      }
    });

    test('el enlace propio de un san sin terminar se guarda y se lee', () {
      final SinTerminar s = SinTerminar(
          id: 'x', origen: OrigenSinTerminar.demo, nombre: 'San', tocado: DateTime(2026, 12, 1))
        ..enlace = 'ABCD-EFGH';
      final SinTerminar t = SinTerminar.deJson(s.aJson());
      expect(t.enlace, 'ABCD-EFGH');
      expect(SinTerminar.deJson((s..enlace = null).aJson()).enlace, isNull);
    });
  });
}
