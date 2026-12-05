import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show FilaImportada, miembroImportado;
import 'package:misan/sin_terminar.dart';

SinTerminar _con(String id, DateTime tocado, {Set<int>? avisados}) => SinTerminar(
      id: id,
      origen: OrigenSinTerminar.nuevo,
      nombre: 'San $id',
      tocado: tocado,
      avisados: avisados,
    );

void main() {
  final DateTime base = DateTime(2026, 12, 1);
  DateTime mas(int d) => DateTime(2026, 12, 1 + d);

  group('revisarSinTerminar', () {
    test('a los 22 días no pasa nada', () {
      final RevisionSinTerminar r = revisarSinTerminar(<SinTerminar>[_con('a', base)], mas(22));
      expect(r.avisos, isEmpty);
      expect(r.borrar, isEmpty);
    });

    test('a los 23 avisa de los 7 días, y una sola vez', () {
      final SinTerminar s = _con('a', base);
      final RevisionSinTerminar r = revisarSinTerminar(<SinTerminar>[s], mas(23));
      expect(r.avisos.single.dias, 23);
      expect(r.avisos.single.texto,
          'Tu san sin terminar “San a” se borra en 7 días. Ábrelo para conservarlo.');
      s.avisados.add(23);
      expect(revisarSinTerminar(<SinTerminar>[s], mas(24)).avisos, isEmpty);
      expect(revisarSinTerminar(<SinTerminar>[s], mas(28)).avisos, isEmpty);
    });

    test('a los 29 avisa de mañana', () {
      final SinTerminar s = _con('a', base, avisados: <int>{23});
      final RevisionSinTerminar r = revisarSinTerminar(<SinTerminar>[s], mas(29));
      expect(r.avisos.single.dias, 29);
      expect(r.avisos.single.texto,
          'Tu san sin terminar “San a” se borra mañana. Ábrelo para conservarlo.');
      expect(r.borrar, isEmpty);
    });

    test('a los 30 se borra y avisa', () {
      final RevisionSinTerminar r = revisarSinTerminar(<SinTerminar>[_con('a', base)], mas(30));
      expect(r.borrar, <String>['a']);
      expect(r.avisos.single.texto, 'Se borró “San a” porque llevaba 30 días sin terminar.');
    });

    test('tocarlo a los 25 reinicia la cuenta', () {
      final GestorSinTerminar g = GestorSinTerminar();
      g.usarAlmacen(AlmacenEnMemoria());
      for (final SinTerminar s in g.lista.toList()) {
        g.borrar(s.id);
      }
      final SinTerminar s = _con('a', g.hoy);
      g.guardar(s);
      g.pasarDias(25);
      expect(g.avisos.length, 1);
      g.abrir('a');
      expect(g.de('a')!.diasSinTocar(g.hoy), 0);
      g.pasarDias(5);
      expect(g.lista.length, 1);
      expect(g.avisos.length, 1);
      g.pasarDias(25);
      expect(g.avisos.length, 2);
    });

    test('los dos botones de demostración: 23 días avisan y 7 más borran', () {
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(AlmacenEnMemoria());
      expect(g.lista.single.id, 'cooperativa');
      g.pasarDias(23);
      expect(g.lista.length, 1);
      expect(g.avisos.single.$1, contains('se borra en 7 días'));
      g.pasarDias(7);
      expect(g.lista, isEmpty);
      expect(g.avisos.first.$1, contains('Se borró “San de la cooperativa”'));
    });
  });

  group('el almacén', () {
    test('lo guardado se lee de vuelta al punto exacto', () {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(alm);
      final Armado a = armadoCooperativa().agregar(miembroImportado('Prueba Uno', '809-555-0100'), 2, fecha: 9).$1;
      final SinTerminar s = SinTerminar(
        id: 'nuevo-ABCD',
        origen: OrigenSinTerminar.nuevo,
        nombre: 'San de prueba',
        tocado: g.hoy,
        paso: 2,
        campos: <String, Object?>{'nombre': 'San de prueba', 'cuota': '1500'},
        armado: a,
        clave: 'K7QF-2M9X',
      );
      g.guardar(s);
      final GestorSinTerminar h = GestorSinTerminar()..usarAlmacen(alm);
      expect(h.lista.length, g.lista.length);
      final SinTerminar t = h.de('nuevo-ABCD')!;
      expect(t.nombre, 'San de prueba');
      expect(t.paso, 2);
      expect(t.campos['cuota'], '1500');
      expect(t.clave, 'K7QF-2M9X');
      final Armado b = t.armado!;
      expect(b.fechas, a.fechas);
      expect(b.cupo, a.cupo);
      expect(b.porFecha, a.porFecha);
      expect(b.tope, a.tope);
      expect(b.cuota, a.cuota);
      expect(b.escala, a.escala);
      expect(<(String, int, int?, bool)>[for (final Puesto p in b.puestos) (p.personaId, p.numeros, p.fecha, p.pedido)],
          <(String, int, int?, bool)>[for (final Puesto p in a.puestos) (p.personaId, p.numeros, p.fecha, p.pedido)]);
      expect(<(String, String)>[for (final PersonaArmada p in b.personas) (p.id, p.telefono)],
          <(String, String)>[for (final PersonaArmada p in a.personas) (p.id, p.telefono)]);
      // Las personas de muestra siguen siendo las mismas (Yokasta sigue siendo «Tú»).
      expect(b.personas.first.miembro == Gente.yokasta, isTrue);
      expect(b.razones, a.razones);
    });

    test('un san traído de Excel se reconstruye con las mismas filas', () {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      sinTerminar.usarAlmacen(alm);
      final San san = sanSinTerminarDeImportacion(const <FilaImportada>[
        FilaImportada(nombre: 'Ana Prueba', telefono: '809-555-0141', numeros: 5, fechaTexto: '27/01/2027'),
        FilaImportada(nombre: 'Beto Prueba', telefono: '829-555-0142', numeros: 5, fechaTexto: 'último'),
      ], 1000);
      final GestorSinTerminar h = GestorSinTerminar()..usarAlmacen(alm);
      final SinTerminar t = h.de(san.id)!;
      final San otra = t.san!;
      expect(otra.id, san.id);
      expect(otra.participaciones.map((Participacion p) => p.miembro.nombre).toList(),
          <String>['Ana Prueba', 'Beto Prueba']);
      expect(otra.pedidos, san.pedidos);
      sinTerminar.usarAlmacen(const AlmacenNulo());
    });

    test('un JSON dañado se descarta y la app abre con el estado inicial', () {
      for (final String malo in <String>['{no es json', '[]', '{"v":99,"sanes":[]}', '{"v":1}', '{"v":1,"desfase":0,"sanes":[{"id":1}],"avisos":[]}']) {
        final AlmacenEnMemoria alm = AlmacenEnMemoria()..guardar(claveSinTerminar, malo);
        final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(alm);
        expect(g.lista.length, 1, reason: malo);
        expect(g.lista.single.id, 'cooperativa', reason: malo);
      }
    });

    test('almacén vacío: ya hay uno de ejemplo, tocado hace 5 días', () {
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(AlmacenEnMemoria());
      final SinTerminar s = g.lista.single;
      expect(s.diasSinTocar(g.hoy), 5);
      expect(s.lineaTocado(g.hoy), 'Lo tocaste hace 5 días · se borra el 28 dic');
      expect(s.lineaFalta,
          'Faltan 5 números por repartir · hay 3 personas sin fecha · falta 1 teléfono');
    });

    test('si se borró todo, un almacén con la lista vacía no vuelve a traer el ejemplo', () {
      final AlmacenEnMemoria alm = AlmacenEnMemoria();
      final GestorSinTerminar g = GestorSinTerminar()..usarAlmacen(alm);
      g.borrar('cooperativa');
      final GestorSinTerminar h = GestorSinTerminar()..usarAlmacen(alm);
      expect(h.lista, isEmpty);
    });
  });
}
