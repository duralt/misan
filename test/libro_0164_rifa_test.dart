import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/datos.dart';
import 'package:misan/libro.dart';

/// 0.16.4: en el San del barrio (se rifa en cada entrega, RD$1,000 por persona, 8 personas) lo
/// que se paga para la próxima rifa vive en el libro: Confirmar pagos, Inicio, Pagos y el cuadre
/// dicen lo mismo y recargar no cambia nada. Va aparte porque rifa de verdad en el estado de la app.
void main() {
  test('San del barrio: las mismas cifras en todas partes, también al recargar', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final AlmacenEnMemoria almacen = AlmacenEnMemoria();
    estado.usarAlmacen(almacen);
    // Al empezar, los 8 ya pagaron la del 5 dic.
    expect(estado.faltanPorPagar(barrio), 0);
    expect(estado.rifarAhora(barrio, sufijo: 'Q7KM'), isNotNull);
    // Los pagos de la del 12 dic llegan enviados: falta confirmarlos.
    expect(estado.faltanPorPagar(barrio), 7);
    expect(estado.avanceDe(barrio)!.texto, 'Confirmados RD\$0 · Faltan RD\$7,000');

    final List<Miembro> otros = <Miembro>[
      for (final Participacion p in barrio.participaciones)
        if (p.miembro != barrio.organizadora) p.miembro,
    ];
    estado.confirmarRevision(barrio, llegaron: otros.take(3).toList(), noLlegaron: <Miembro>[otros[3]]);

    void cifras() {
      // Confirmar pagos.
      final List<PagoRevisable> pagos =
          estado.pagosParaRevisar(barrio).where((PagoRevisable p) => !p.propia).toList();
      expect(pagos.where((PagoRevisable p) => p.estado == EstadoRevision.confirmado).length, 3);
      expect(pagos.where((PagoRevisable p) => p.estado == EstadoRevision.noLlego).length, 1);
      expect(pagos.where((PagoRevisable p) => p.estado == EstadoRevision.porRevisar).length, 3);
      // Inicio y Pagos.
      expect(estado.avanceDe(barrio)!.texto, 'Confirmados RD\$3,000 · Faltan RD\$4,000');
      expect(estado.faltanPorPagar(barrio), 4);
      expect(estado.listoParaRifar(barrio), isFalse);
      // El cuadre del 12 dic: quien confirmó, al día; quien mandó y falta confirmar no debe;
      // a quien no le llegó, debe su cuota.
      final Cuadre c = cuadreDe(barrio, hoy: DateTime(2026, 12, 12));
      FilaCuadre de(Miembro m) => c.filas.firstWhere((FilaCuadre f) => f.miembro == m);
      final List<Miembro> salio = <Miembro>[for (final Boleto b in estado.rifasDe(barrio).last.salieron) b.miembro];
      if (!salio.contains(otros[0])) expect(de(otros[0]).textoSaldo, 'Al día');
      if (!salio.contains(otros[3])) expect(de(otros[3]).textoSaldo, 'Debe RD\$1,000');
      if (!salio.contains(otros[4])) expect(de(otros[4]).textoSaldo, 'Enviado, falta confirmar');
      if (!salio.contains(otros[4])) expect(de(otros[4]).deudas, isEmpty);
    }

    cifras();
    estado.limpiarEnMemoria();
    estado.usarAlmacen(almacen);
    expect(estado.rifasDe(barrio).length, 4);
    cifras();
  });
}
