import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import 'salida.dart' show BotonSacarDelSan;
import 'solo_organiza.dart';
import '../tema.dart';
import '../widgets/boton_volver.dart';
import '../widgets/captura.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/avatar.dart';

/// Argumentos de la ruta /miembro.
class ArgumentosMiembro {
  const ArgumentosMiembro({required this.sanId, required this.miembro});

  final String sanId;
  final Miembro miembro;
}

/// Quién recibe en la fecha [fecha] («30 nov»): del turno, o del primer cobro si es por números.
Miembro _quienRecibe(San san, String fecha) {
  for (final Turno u in san.turnos) {
    if (u.fecha == fecha) return u.miembro;
  }
  final List<DateTime> fechas = san.fechasCobro;
  for (int i = 0; i < fechas.length && i < san.cobros.length; i++) {
    if (fechaSinDia(fechas[i]) == fecha) return san.cobros[i].first.miembro;
  }
  return san.organizadora;
}

/// Lo que hay de [m] en un san sin turnos (por números o que se rifa): sus números y lo que
/// cobra o cobró. Vacío si todavía no hay nada.
List<String> movimientosSinTurno(San san, Miembro m) {
  final List<String> lineas = <String>[];
  for (final Participacion p in san.participaciones) {
    if (p.miembro == m) lineas.add(tr('Tiene {cantidadTexto}', {'cantidadTexto': cantidadTexto(p.numeros, san.escala)}));
  }
  if (san.seRifa) {
    for (final Rifa r in estado.rifasDe(san)) {
      final int suyos = r.salieron.where((Boleto b) => b.miembro == m).length;
      if (suyos > 0) {
        lineas.add(tr('Cobró el {fechaCorta} · {dinero}', {'fechaCorta': fechaCorta(r.fecha), 'dinero': san.dinero(suyos * san.cobroPorNumero)}));
      }
    }
  } else {
    final List<DateTime> fechas = san.fechasCobro;
    for (int i = 0; i < fechas.length && i < san.cobros.length; i++) {
      final int suyos = san.cobros[i].where((Cobro c) => c.miembro == m).fold(0, (int a, Cobro c) => a + c.numeros);
      if (suyos > 0) lineas.add(tr('Cobra el {fechaCorta} · {cantidadTexto}', {'fechaCorta': fechaCorta(fechas[i]), 'cantidadTexto': cantidadTexto(suyos, san.escala)}));
    }
  }
  return lineas;
}

/// Historial de cuotas de una persona en un san.
class PantallaMiembro extends StatelessWidget {
  const PantallaMiembro({super.key, this.sanId = 'oficina', this.miembro = Gente.junior});

  final String sanId;
  final Miembro miembro;

  Widget _cifra(BuildContext context, String valor, String etiqueta) {
    final ThemeData t = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(valor, style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra, fontSize: 24)),
          const SizedBox(height: 2),
          Text(
            etiqueta,
            style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// Referencia de muestra, siempre la misma para la misma cuota.
  String _referencia(int i) => '88${(412093 + i * 7919 + miembro.nombre.length * 131) % 1000000}'
      .padRight(8, '0')
      .substring(0, 8);

  Widget _fila(BuildContext context, San san, CuotaHistorial q, int i) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool soyYo = miembro == yo;
    final String fecha = fechaConDia(q.fecha);
    Widget? pie;
    String? subtitulo;
    switch (q.estado) {
      case EstadoCuota.confirmado:
        final Miembro recibe = _quienRecibe(san, q.fecha);
        pie = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: IconoMS(IconoMiSan.candado, tam: 16, color: c.onSurfaceVariant),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    q.confirmo == 'tú'
                        ? tr('Confirmaste tú · {confirmadoEn}', {'confirmadoEn': q.confirmadoEn})
                        : tr('Confirmó {confirmo} · {confirmadoEn}', {'confirmo': q.confirmo, 'confirmadoEn': q.confirmadoEn}),
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            if (q.conCaptura)
              TextButton(
                onPressed: () => mostrarCaptura(
                  context,
                  monto: san.cuota,
                  moneda: san.moneda,
                  cuentaDestino: recibe.cuenta.enmascarada,
                  referencia: _referencia(i),
                  cuando: q.confirmadoEn ?? '',
                ),
                child: Text(tr('Ver comprobante')),
              ),
          ],
        );
        break;
      case EstadoCuota.propia:
        subtitulo = soyYo ? tr('Tu turno: cuenta como pagada') : tr('Su turno: cuenta como pagada');
        break;
      case EstadoCuota.atrasado:
        subtitulo = tr('Debe esta cuota');
        break;
      case EstadoCuota.noLlego:
        subtitulo = tr('Marcaron que el pago no llegó');
        break;
      case EstadoCuota.porConfirmar:
        subtitulo = tr('Envió el comprobante; falta que la confirmen');
        break;
      case EstadoCuota.pendiente:
        subtitulo = tr('Vence el {fecha}', {'fecha': q.fecha});
        break;
    }
    return Fila(
      titulo: fecha,
      subtitulo: subtitulo,
      pie: pie,
      fin: q.estado == EstadoCuota.propia
          ? EstadoTexto.cuota(q.estado, texto: soyYo ? tr('Tu turno') : tr('Su turno'))
          : EstadoTexto.cuota(q.estado,
              texto: q.estado == EstadoCuota.confirmado && q.deRevision
                  ? tr('Pago confirmado')
                  : (q.estado == EstadoCuota.confirmado && q.conAtraso ? tr('Con atraso') : null)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San? existe = sanPorId(sanId);
    if (existe == null) return const PantallaSanNoExiste();
    final San san = existe;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Historial')),
        leading: BotonVolver('/sanes'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final List<Turno> turnos = estado.turnosDe(san);
          // Un san por números o que se rifa no tiene turnos: no se busca ninguno.
          final Turno? turno = turnos.isEmpty
              ? null
              : turnos.firstWhere((Turno u) => u.miembro == miembro, orElse: () => turnos.first);
          final List<String> sinTurno = turno == null ? movimientosSinTurno(san, miembro) : <String>[];
          // Quien solo participa ve de otra persona su nombre, su turno y su fecha, nada más.
          if (!puedeOrganizar(san) && miembro != yo) {
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: <Widget>[
                      AvatarPersona(miembro, tam: 56),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Semantics(
                              header: true,
                              child: Text(miembro.nombre, style: t.textTheme.titleLarge),
                            ),
                            const SizedBox(height: 2),
                            if (turno != null)
                              Text(
                                tr('Turno {numero} · cobra el {fecha}', {'numero': turno.numero, 'fecha': turno.fecha}),
                                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  child: Text(san.nombre,
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                ),
                if (turno == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      sinTurno.isEmpty ? tr('Todavía no hay movimientos.') : sinTurno.join('\n'),
                      style: t.textTheme.bodyMedium,
                    ),
                  ),
              ],
            );
          }
          final List<CuotaHistorial> filas = estado.historialDe(san, miembro);
          final int total = filas.length;
          final int confirmadas = filas.where((CuotaHistorial q) => q.confirmada).length;
          final int aTiempo =
              filas.where((CuotaHistorial q) => q.confirmada && !q.conAtraso).length;
          final int conAtraso = filas.where((CuotaHistorial q) => q.conAtraso).length;
          final CuentaCobro cuenta = miembro == yo ? estado.cuenta : miembro.cuenta;
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: <Widget>[
                    AvatarPersona(miembro, tam: 56),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text(miembro.nombre, style: t.textTheme.titleLarge),
                          ),
                          const SizedBox(height: 2),
                          if (turno != null)
                            Text(
                              tr('Turno {numero} · recibe el {fecha}', {'numero': turno.numero, 'fecha': turno.fecha}),
                              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                            ),
                          Text(
                            tr('Cobra en {banco} {enmascarada}', {'banco': cuenta.banco, 'enmascarada': cuenta.enmascarada}),
                            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Text(san.nombre,
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _cifra(context, tr('{confirmadas} de {total}', {'confirmadas': confirmadas, 'total': total}), tr('cuotas confirmadas')),
                    _cifra(context, '$aTiempo', tr('a tiempo')),
                    _cifra(context, '$conAtraso', tr('con atraso')),
                  ],
                ),
              ),
              if (turno == null && filas.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    movimientosSinTurno(san, miembro).isEmpty
                        ? tr('Todavía no hay movimientos.')
                        : movimientosSinTurno(san, miembro).join('\n'),
                    style: t.textTheme.bodyMedium,
                  ),
                )
              else
                Grupo(
                  titulo: tr('Cuotas'),
                  hijos: <Widget>[
                    for (int i = 0; i < filas.length; i++) _fila(context, san, filas[i], i),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  tr('Lo confirmado queda en la libreta y no se borra.'),
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              BotonSacarDelSan(san: san, miembro: miembro),
            ],
          );
        },
      ),
    );
  }
}
