import 'package:flutter/material.dart';

import '../widgets/cargando.dart';
import '../datos.dart';
import '../widgets/banda.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/monto.dart';

/// Fila de una cuota propia: monto a la derecha y, si hay algo que hacer, su estado debajo.
Widget filaPago({
  required String titulo,
  required int monto,
  String? subtitulo,
  EstadoCuota? estadoCuota,
  VoidCallback? alTocar,
}) {
  final Widget cifra = MontoRD(monto, tam: 17);
  return Fila(
    titulo: titulo,
    subtitulo: subtitulo,
    alTocar: alTocar,
    flecha: alTocar != null,
    fin: estadoCuota == null
        ? cifra
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              cifra,
              const SizedBox(height: 4),
              EstadoTexto.cuota(estadoCuota),
            ],
          ),
  );
}

/// Las tres cuotas de Yokasta en el san familiar. Con [conSan] el título nombra el san.
/// Montos, fechas y nombres salen de la misma fuente que Inicio y Pagos
/// (`estado.pagosDeYokasta()` y `estado.pagosHechosDeYokasta()`).
List<Widget> filasCuotasFamiliar({required bool conSan}) {
  final String pre = conSan ? 'San familiar · ' : '';
  String cuota(DateTime f) {
    final String c = 'cuota del ${fechaCorta(f).substring(4)}';
    return conSan ? c : '${c[0].toUpperCase()}${c.substring(1)}';
  }

  final PagoDeYokasta proximo =
      estado.pagosDeYokasta().firstWhere((PagoDeYokasta p) => p.san.id == 'familiar');
  final String titulo = '$pre${cuota(proximo.fecha)}';
  final Widget primera;
  switch (proximo.estado) {
    case EstadoPagoYo.enviado:
      primera = filaPago(
          titulo: titulo,
          monto: proximo.monto,
          subtitulo: 'Enviada, falta que ${proximo.para} confirme');
      break;
    case EstadoPagoYo.confirmado:
      primera = filaPago(titulo: titulo, monto: proximo.monto, subtitulo: 'Confirmada hoy');
      break;
    default:
      primera = filaPago(
          titulo: titulo, monto: proximo.monto, estadoCuota: EstadoCuota.pendiente);
  }
  return <Widget>[
    primera,
    for (final PagoDeYokasta p in estado.pagosHechosDeYokasta())
      if (p.san.id == 'familiar')
        filaPago(
          titulo: '$pre${cuota(p.fecha)}',
          monto: p.monto,
          subtitulo: 'Pagaste el ${p.pagoEl}',
        ),
  ];
}

class PantallaPagos extends StatelessWidget {
  const PantallaPagos({super.key});

  /// «Te van a pagar»: lo que Yokasta recibe o recoge, por fecha.
  List<Widget> _teVanAPagar(BuildContext context) {
    final List<(DateTime, Widget)> filas = <(DateTime, Widget)>[];
    // San del barrio: la entrega que sigue y cuánto se ha recogido.
    final DateTime? entrega = estado.proximaEntrega(barrio);
    if (sanesTodos.contains(barrio) && puedeOrganizar(barrio) && entrega != null) {
      final int faltan = estado.faltanPorPagar(barrio);
      final int n = barrio.participaciones.length;
      final String detalle = faltan == 0
          ? 'Recogiste ${rd(barrio.entrega)} de $n · falta rifarla'
          : '${rd((n - faltan) * barrio.cuota)} de ${rd(barrio.entrega)} · faltan $faltan por pagar';
      filas.add((
        entrega,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.sorteo),
          titulo: 'Entrega del ${fechaCorta(entrega)} · ${barrio.nombre}',
          subtitulo: detalle,
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/san/barrio'),
        ),
      ));
    }
    // San de la oficina: la cuota que Yokasta recibe en su turno.
    if (sanesTodos.contains(oficina) && estado.puedeConfirmar(oficina)) {
    final int pc = estado.porConfirmarOficina;
    final int confirmado = estado.llegadoOficina;
    final int total = desgloseTuyo(oficina)!.neto;
    filas.add((
      fechaDe(oficina.fechaCuota),
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.comprobante),
        titulo: 'Cuota del ${oficina.fechaCuota} · ${oficina.nombre}',
        subtitulo:
            '${rd(confirmado)} confirmados de ${rd(total)}${pc > 0 ? ' · $pc por confirmar' : ''}',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/validar'),
      ),
    ));
    }
    // San de Contabilidad: lo que pasa por Yokasta en la próxima fecha, sacado del plan.
    final List<Transferencia> recibe = sanesTodos.contains(contabilidad)
        ? estado.transferenciasQueRecibe(contabilidad)
        : <Transferencia>[];
    if (recibe.isNotEmpty) {
      final DateTime f = contabilidad.fechasCobro[contabilidad.proximaFecha];
      final int suma = recibe.fold(0, (int a, Transferencia x) => a + x.monto);
      final Set<Miembro> personas = <Miembro>{for (final Transferencia x in recibe) x.de};
      final List<Miembro> pasa = cobranPorLaOrganizadora(
        contabilidad,
        planDePagos(san: contabilidad, cobranEsaFecha: contabilidad.cobros[contabilidad.proximaFecha]),
      );
      final AvanceDeCobro? avance = estado.avanceDe(contabilidad);
      final String progreso = avance == null ? '' : ' · ${avance.texto}';
      final String detalle = pasa.isEmpty
          ? 'Te pagan ${rd(suma)} de ${personas.length} personas$progreso'
          : 'Te pasan ${rd(suma)} de ${personas.length} personas$progreso; se los pasas a ${pasa.map((Miembro m) => m.corto).join(' y ')}';
      filas.add((
        f,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.cuenta),
          titulo: 'Cobro del ${fechaCorta(f)} · ${contabilidad.nombre}',
          subtitulo: conPunto(detalle),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/san/contabilidad/mes'),
        ),
      ));
    }
    filas.sort(((DateTime, Widget) a, (DateTime, Widget) b) => a.$1.compareTo(b.$1));
    return <Widget>[for (final (DateTime, Widget) f in filas) f.$2];
  }

  /// «Tus pagos»: lo que viene, por fecha.
  List<Widget> _tusPagos(BuildContext context) {
    final List<Widget> filas = <Widget>[];
    for (final PagoDeYokasta p in estado.pagosDeYokasta()) {
      final String cuando = p.san.id == 'barrio' ? fechaCorta(p.fecha) : fechaCorta(p.fecha).substring(4);
      final String titulo = '${p.san.nombre} · cuota del $cuando';
      switch (p.san.id) {
        case 'familiar':
          final String quien = p.para;
          switch (p.estado) {
            case EstadoPagoYo.enviado:
              filas.add(filaPago(
                  titulo: titulo, monto: p.monto, subtitulo: 'Enviada, falta que $quien confirme'));
              break;
            case EstadoPagoYo.confirmado:
              filas.add(filaPago(titulo: titulo, monto: p.monto, subtitulo: 'Confirmada hoy'));
              break;
            default:
              filas.add(filaPago(
                titulo: titulo,
                monto: p.monto,
                estadoCuota: EstadoCuota.pendiente,
                alTocar: () => Navigator.of(context).pushNamed('/pagar'),
              ));
          }
          break;
        case 'contabilidad':
          filas.add(filaPago(
            titulo: titulo,
            monto: p.monto,
            subtitulo: 'Para ${p.para} · vence ${fechaCorta(p.fecha)}',
            estadoCuota: EstadoCuota.pendiente,
            alTocar: () =>
                Navigator.of(context).pushNamed('/pagar', arguments: contabilidad),
          ));
          break;
        default:
          filas.add(filaPago(
            titulo: titulo,
            monto: p.monto,
            subtitulo: p.estado == EstadoPagoYo.propiaLaRecoges
                ? 'Tu propia cuota · la recoges tú'
                : 'Tu propia cuota · cuenta como pagada',
          ));
      }
    }
    return filas;
  }

  /// «Ya pagaste»: los pagos confirmados más recientes.
  List<Widget> _yaPagaste() {
    return <Widget>[
      for (final PagoDeYokasta p in estado.pagosHechosDeYokasta())
        filaPago(
          titulo: '${p.san.nombre} · cuota del ${fechaCorta(p.fecha).substring(4)}',
          monto: p.monto,
          subtitulo: p.san.id == 'contabilidad'
              ? 'A ${p.para} · pagaste el ${p.pagoEl}'
              : 'Pagaste el ${p.pagoEl}',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          const BandaPestana(titulo: 'Pagos', subtitulo: 'Lo que pagas y lo que te pagan'),
          Expanded(
            child: ListenableBuilder(
              listenable: estado,
              builder: (BuildContext context, Widget? _) {
                return ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    Grupo(
                      titulo: 'Te van a pagar',
                      sangria: 72,
                      hijos: _teVanAPagar(context),
                    ),
                    Grupo(titulo: 'Tus pagos', hijos: _tusPagos(context)),
                    Grupo(titulo: 'Ya pagaste', hijos: _yaPagaste()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(
                        'MiSan no mueve dinero: cada quien transfiere a la cuenta de quien recibe, y quien recibe confirma.',
                        style: t.textTheme.labelMedium!
                            .copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => abrirConEspera(context, '/estado',
                              mensaje: 'Preparando tu estado de cuenta…',
                              duracion: const Duration(milliseconds: 1200)),
                          icon: const IconoMS(IconoMiSan.documento, tam: 20),
                          label: const Text('Descargar estado de cuenta'),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
