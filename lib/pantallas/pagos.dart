import 'package:flutter/material.dart';

import '../idioma.dart';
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
  final String pre = conSan ? tr('San familiar · ') : '';
  String cuota(DateTime f) {
    final String c = tr('cuota del {fechaSinDia}', {'fechaSinDia': fechaSinDia(f)});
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
          subtitulo: tr('Enviada, falta que {para} confirme', {'para': proximo.para}));
      break;
    case EstadoPagoYo.confirmado:
      primera = filaPago(titulo: titulo, monto: proximo.monto, moneda: proximo.san.moneda, subtitulo: tr('Confirmada hoy'));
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
          subtitulo: tr('Pagaste el {pagoEl}', {'pagoEl': p.pagoEl}),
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
          ? tr('{nombre} · {dinero} de {n} · falta rifarla', {'nombre': r.nombre, 'dinero': r.dinero(r.entrega), 'n': n})
          : tr('{nombre} · {dinero} de {dinero2} · faltan {faltan} por pagar', {'nombre': r.nombre, 'dinero': r.dinero((n - faltan) * r.cuota), 'dinero2': r.dinero(r.entrega), 'faltan': faltan});
      filas.add((
        entrega,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.sorteo),
          titulo: tr('Entrega del {fechaCorta}', {'fechaCorta': fechaCorta(entrega)}),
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
        titulo: tr('Cuota del {fechaCuota}', {'fechaCuota': oficina.fechaCuota}),
        subtitulo:
            tr('{nombre} · {dinero} de {dinero2}{v1}', {'nombre': oficina.nombre, 'dinero': oficina.dinero(confirmado), 'dinero2': oficina.dinero(total), 'v1': pc > 0 ? tr(' · {pc} por confirmar', {'pc': pc}) : ''}),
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
      final String detalle = tr('{nombre} · {dinero} de {contar}', {'nombre': nu.nombre, 'dinero': nu.dinero(suma), 'contar': contar(personas.length, tr('persona'), tr('personas'))});
      filas.add((
        f,
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.cuenta),
          titulo: tr('Cobro del {fechaCorta}', {'fechaCorta': fechaCorta(f)}),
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
              subtitulo: tr('{titulo} · enviada, falta que {corto} confirme', {'titulo': v.titulo, 'corto': v.para.corto}))
          : filaPago(
              titulo: v.san.nombre,
              monto: v.monto, moneda: v.san.moneda,
              subtitulo: tr('{titulo} · a {corto}', {'titulo': v.titulo, 'corto': v.para.corto}),
              estadoCuota: EstadoCuota.atrasado,
              alTocar: () =>
                  Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosAtrasada(v)),
            ));
    }
    for (final PagoDeYokasta p in estado.pagosDeYokasta()) {
      final String cuando = p.san.id == 'barrio' ? fechaCorta(p.fecha) : fechaSinDia(p.fecha);
      final String cuota = tr('Cuota del {cuando}', {'cuando': cuando});
      switch (p.san.id) {
        case 'familiar':
          final String quien = p.para;
          switch (p.estado) {
            case EstadoPagoYo.enviado:
              filas.add(filaPago(
                  titulo: p.san.nombre,
                  monto: p.monto, moneda: p.san.moneda,
                  subtitulo: tr('{cuota} · enviada, falta que {quien} confirme', {'cuota': cuota, 'quien': quien})));
              break;
            case EstadoPagoYo.confirmado:
              filas.add(filaPago(
                  titulo: p.san.nombre, monto: p.monto, moneda: p.san.moneda, subtitulo: tr('{cuota} · confirmada hoy', {'cuota': cuota})));
              break;
            default:
              filas.add(filaPago(
                titulo: p.san.nombre,
                monto: p.monto, moneda: p.san.moneda,
                subtitulo: tr('{cuota} · a {quien}', {'cuota': cuota, 'quien': quien}),
                estadoCuota: EstadoCuota.pendiente,
                alTocar: () => Navigator.of(context).pushNamed('/pagar'),
              ));
          }
          break;
        case 'contabilidad':
          filas.add(filaPago(
            titulo: p.san.nombre,
            monto: p.monto, moneda: p.san.moneda,
            subtitulo: tr('{cuota} · a {para}', {'cuota': cuota, 'para': p.para}),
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
                ? tr('Tu propia cuota · la recoges tú')
                : tr('Tu propia cuota · cuenta como pagada'),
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
              ? tr('Cuota del {fechaSinDia} · a {para} · pagaste el {pagoEl}', {'fechaSinDia': fechaSinDia(p.fecha), 'para': p.para, 'pagoEl': p.pagoEl})
              : tr('Cuota del {fechaSinDia} · pagaste el {pagoEl}', {'fechaSinDia': fechaSinDia(p.fecha), 'pagoEl': p.pagoEl}),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          BandaPestana(titulo: tr('Pagos'), subtitulo: tr('Lo que pagas y lo que te pagan')),
          Expanded(
            child: ListenableBuilder(
              listenable: estado,
              builder: (BuildContext context, Widget? _) {
                return ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    Grupo(
                      titulo: tr('Te van a pagar'),
                      sangria: 72,
                      hijos: _teVanAPagar(context),
                    ),
                    Grupo(titulo: tr('Tus pagos'), hijos: _tusPagos(context)),
                    Grupo(titulo: tr('Ya pagaste'), hijos: _yaPagaste()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(
                        tr('MiSan no mueve dinero: cada quien transfiere a la cuenta de quien recibe, y quien recibe confirma.'),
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
                              mensaje: tr('Preparando tu estado de cuenta…'),
                              duracion: const Duration(milliseconds: 1200)),
                          icon: const IconoMS(IconoMiSan.documento, tam: 20),
                          label: Text(tr('Descargar estado de cuenta')),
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
