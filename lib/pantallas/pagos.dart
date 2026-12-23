import 'package:flutter/material.dart';

import '../widgets/cargando.dart';
import '../datos.dart';
import '../widgets/banda.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/monto.dart';
import 'pagar.dart' show ArgumentosAtrasada;

/// Fila de una cuota propia: monto a la derecha y, si hay algo que hacer, su estado debajo.
Widget filaPago({
  required String titulo,
  required int monto,
  required Moneda moneda,
  String? subtitulo,
  EstadoCuota? estadoCuota,
  VoidCallback? alTocar,
}) {
  final Widget cifra = MontoRD(monto, moneda: moneda, tam: 17);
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
    final String c = 'cuota del ${fechaSinDia(f)}';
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
          monto: proximo.monto, moneda: proximo.san.moneda,
          subtitulo: 'Enviada, falta que ${proximo.para} confirme');
      break;
    case EstadoPagoYo.confirmado:
      primera = filaPago(titulo: titulo, monto: proximo.monto, moneda: proximo.san.moneda, subtitulo: 'Confirmada hoy');
      break;
    default:
      primera = filaPago(
          titulo: titulo, monto: proximo.monto, moneda: proximo.san.moneda, estadoCuota: EstadoCuota.pendiente);
  }
  return <Widget>[
    primera,
    for (final PagoDeYokasta p in estado.pagosHechosDeYokasta())
      if (p.san.id == 'familiar')
        filaPago(
          titulo: '$pre${cuota(p.fecha)}',
          monto: p.monto, moneda: p.san.moneda,
          subtitulo: 'Pagaste el ${p.pagoEl}',
        ),
  ];
}

class PantallaPagos extends StatelessWidget {
  const PantallaPagos({super.key});

  /// «Te van a pagar»: lo que Yokasta recibe o recoge, por fecha.
  List<Widget> _teVanAPagar(BuildContext context) {
    final List<(DateTime, Widget)> filas = <(DateTime, Widget)>[];
    // Sanes que se rifan: la entrega que sigue y cuánto se ha recogido (solo si organizas).
    for (final San r in sanesTodos) {
      if (!r.seRifa || !puedeOrganizar(r)) continue;
      final DateTime? entrega = estado.proximaEntrega(r);
      if (entrega == null) continue;
      final int faltan = estado.faltanPorPagar(r);
      final int n = r.participaciones.length;
      final String detalle = faltan == 0
          ? '${r.nombre} · ${r.dinero(r.entrega)} de $n · falta rifarla'
          : '${r.nombre} · ${r.dinero((n - faltan) * r.cuota)} de ${r.dinero(r.entrega)} · faltan $faltan por pagar';
      filas.add((
        entrega,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.sorteo),
          titulo: 'Entrega del ${fechaCorta(entrega)}',
          subtitulo: detalle,
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed(rutaDeSan(r)),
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
        titulo: 'Cuota del ${oficina.fechaCuota}',
        subtitulo:
            '${oficina.nombre} · ${oficina.dinero(confirmado)} de ${oficina.dinero(total)}${pc > 0 ? ' · $pc por confirmar' : ''}',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/validar'),
      ),
    ));
    }
    // Sanes por números: lo que pasa por Yokasta en la próxima fecha, sacado del plan.
    for (final San nu in sanesTodos) {
      if (!nu.porNumeros) continue;
      final List<Transferencia> recibe = estado.transferenciasQueRecibe(nu);
      if (recibe.isEmpty) continue;
      final DateTime f = nu.fechasCobro[nu.proximaFecha];
      final int suma = recibe.fold(0, (int a, Transferencia x) => a + x.monto);
      final Set<Miembro> personas = <Miembro>{for (final Transferencia x in recibe) x.de};
      // El detalle («se los pasas a …», lo confirmado) vive en la pantalla del mes.
      final String detalle = '${nu.nombre} · ${nu.dinero(suma)} de ${contar(personas.length, 'persona', 'personas')}';
      filas.add((
        f,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.cuenta),
          titulo: 'Cobro del ${fechaCorta(f)}',
          subtitulo: detalle,
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('${rutaDeSan(nu)}/mes'),
        ),
      ));
    }
    filas.sort(((DateTime, Widget) a, (DateTime, Widget) b) => a.$1.compareTo(b.$1));
    return <Widget>[for (final (DateTime, Widget) f in filas) f.$2];
  }

  /// «Tus pagos»: lo que viene, por fecha. El título es el san; la línea de abajo, la cuota y a quién.
  List<Widget> _tusPagos(BuildContext context) {
    final List<Widget> filas = <Widget>[];
    // Las cuotas de fechas pasadas van primero: «Atrasada» lleva a pagar esa entrega.
    for (final CuotaAtrasadaYo v in estado.cuotasAtrasadasDeYokasta()) {
      filas.add(v.enviada
          ? filaPago(
              titulo: v.san.nombre,
              monto: v.monto, moneda: v.san.moneda,
              subtitulo: '${v.titulo} · enviada, falta que ${v.para.corto} confirme')
          : filaPago(
              titulo: v.san.nombre,
              monto: v.monto, moneda: v.san.moneda,
              subtitulo: '${v.titulo} · a ${v.para.corto}',
              estadoCuota: EstadoCuota.atrasado,
              alTocar: () =>
                  Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosAtrasada(v)),
            ));
    }
    for (final PagoDeYokasta p in estado.pagosDeYokasta()) {
      final String cuando = p.san.id == 'barrio' ? fechaCorta(p.fecha) : fechaSinDia(p.fecha);
      final String cuota = 'Cuota del $cuando';
      switch (p.san.id) {
        case 'familiar':
          final String quien = p.para;
          switch (p.estado) {
            case EstadoPagoYo.enviado:
              filas.add(filaPago(
                  titulo: p.san.nombre,
                  monto: p.monto, moneda: p.san.moneda,
                  subtitulo: '$cuota · enviada, falta que $quien confirme'));
              break;
            case EstadoPagoYo.confirmado:
              filas.add(filaPago(
                  titulo: p.san.nombre, monto: p.monto, moneda: p.san.moneda, subtitulo: '$cuota · confirmada hoy'));
              break;
            default:
              filas.add(filaPago(
                titulo: p.san.nombre,
                monto: p.monto, moneda: p.san.moneda,
                subtitulo: '$cuota · a $quien',
                estadoCuota: EstadoCuota.pendiente,
                alTocar: () => Navigator.of(context).pushNamed('/pagar'),
              ));
          }
          break;
        case 'contabilidad':
          filas.add(filaPago(
            titulo: p.san.nombre,
            monto: p.monto, moneda: p.san.moneda,
            subtitulo: '$cuota · a ${p.para}',
            estadoCuota: EstadoCuota.pendiente,
            alTocar: () =>
                Navigator.of(context).pushNamed('/pagar', arguments: contabilidad),
          ));
          break;
        default:
          filas.add(filaPago(
            titulo: p.san.nombre,
            monto: p.monto, moneda: p.san.moneda,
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
          titulo: p.san.nombre,
          monto: p.monto, moneda: p.san.moneda,
          subtitulo: p.san.id == 'contabilidad'
              ? 'Cuota del ${fechaSinDia(p.fecha)} · a ${p.para} · pagaste el ${p.pagoEl}'
              : 'Cuota del ${fechaSinDia(p.fecha)} · pagaste el ${p.pagoEl}',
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
