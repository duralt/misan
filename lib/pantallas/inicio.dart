import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/banda.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/marca.dart';
import '../widgets/ronda.dart';
import 'cambio.dart';

class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key, required this.alPerfil});

  /// Abre la pestaña Perfil.
  final VoidCallback alPerfil;

  Widget _acciones(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          icon: Icon(Icons.add_rounded, color: context.col.sobreBanda),
          tooltip: 'Nuevo san',
          onPressed: () => Navigator.of(context).pushNamed('/nuevo'),
        ),
        ListenableBuilder(
          listenable: estado,
          builder: (BuildContext context, Widget? _) {
            final int sinLeer = estado.sinLeer;
            return Semantics(
              label: sinLeer == 0
                  ? 'Notificaciones'
                  : (sinLeer == 1
                      ? 'Notificaciones, 1 sin leer'
                      : 'Notificaciones, $sinLeer sin leer'),
              button: true,
              excludeSemantics: true,
              child: Tooltip(
                message: 'Notificaciones',
                child: InkWell(
                  onTap: () => Navigator.of(context).pushNamed('/notificaciones'),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        IconoMS(IconoMiSan.campana, tam: 24, color: context.col.sobreBanda),
                        if (sinLeer > 0)
                          Positioned(
                            top: 10,
                            right: 11,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: context.col.acento,
                                shape: BoxShape.circle,
                                border: Border.all(color: context.col.bandaDe, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  List<Widget> _teToca(BuildContext context) {
    final List<Widget> filas = <Widget>[];
    final DateTime? entrega = estado.proximaEntrega(barrio);
    if (entrega != null && estado.listoParaRifar(barrio)) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuota),
        titulo: 'Rifar la entrega del ${fechaCorta(entrega)}',
        subtitulo:
            '${barrio.nombre} · ${barrio.participaciones.length - estado.faltanPorPagar(barrio)} de ${barrio.participaciones.length} pagaron',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/san/barrio'),
      ));
    }
    final int porConfirmar = estado.porConfirmarOficina;
    if (porConfirmar > 0) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.comprobante),
        titulo: porConfirmar == 1
            ? 'Confirmar 1 pago que te enviaron'
            : 'Confirmar $porConfirmar pagos que te enviaron',
        subtitulo: 'San de la oficina · cuota del 15 dic',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/validar'),
      ));
    }
    if (estado.cambio == EstadoCambio.pendiente) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.cambio),
        titulo: 'Aprobar un cambio de turno',
        subtitulo: 'San de la oficina · Franklin T. y Yudelka B.',
        flecha: true,
        alTocar: () => mostrarCambio(context),
      ));
    }
    final List<CuotaMiembro> cuotas = estado.cuotasOficina;
    final int deben = estado.debenOficina;
    if (deben > 0) {
      final List<CuotaMiembro> atrasados =
          cuotas.where((CuotaMiembro q) => q.estado == EstadoCuota.atrasado).toList();
      final String nota = atrasados.isEmpty
          ? 'San de la oficina · vencen el 15 dic'
          : (atrasados.length == 1
              ? 'San de la oficina · ${atrasados.first.miembro.corto} tiene una atrasada'
              : 'San de la oficina · ${atrasados.length} tienen cuotas atrasadas');
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.recordatorio),
        titulo: deben == 1 ? 'Cobrar 1 cuota del 15 dic' : 'Cobrar $deben cuotas del 15 dic',
        subtitulo: nota,
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/cuotas'),
      ));
    }
    final String quien = familiar.turnoProximo.miembro.corto;
    switch (estado.pagoFamiliar) {
      case PagoFamiliar.pendiente:
        filas.add(Fila(
          inicio: const CuadritoIcono(IconoMiSan.cuota),
          titulo: 'Pagar tu cuota de ${rd(familiar.cuota)}',
          subtitulo: 'San familiar · a $quien · vence el ${fechaConDia(familiar.fechaCuota)}',
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/pagar'),
        ));
        break;
      case PagoFamiliar.enviado:
        filas.add(Fila(
          inicio: const CuadritoIcono(IconoMiSan.candado),
          titulo: 'Esperando que $quien confirme tu pago',
          subtitulo: 'San familiar · cuota del ${fechaConDia(familiar.fechaCuota)}',
          fin: TextButton(
            onPressed: estado.simularConfirmacionFamiliar,
            child: const Text('Simular confirmación'),
          ),
        ));
        break;
      case PagoFamiliar.confirmado:
        break;
    }
    // San de Contabilidad (por números): lo que le toca pagar en la próxima fecha.
    final List<Transferencia> pagos = estado.pagosDeLaSesion(contabilidad);
    if (pagos.isNotEmpty) {
      final DateTime f = contabilidad.fechasCobro[contabilidad.proximaFecha];
      final String cuota = rd(pagos.fold(0, (int a, Transferencia x) => a + x.monto));
      final String a = pagos.length == 1
          ? 'a ${pagos.first.para.corto}'
          : 'a ${pagos.map((Transferencia x) => '${x.para.corto} ${rd(x.monto)}').join(' y a ')}';
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuota),
        titulo: 'Pagar tu cuota de $cuota',
        subtitulo: '${contabilidad.nombre} · $a · vence ${fechaCorta(f)}',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/pagar', arguments: contabilidad),
      ));
    }
    if (filas.isEmpty) {
      filas.add(const Fila(
        inicio: CuadritoIcono(IconoMiSan.verificado),
        titulo: 'Estás al día en todos tus sanes',
      ));
    }
    return filas;
  }

  Widget _tarjetaSan(BuildContext context, San san, List<String> lineas) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String rol = san.rol == Rol.administras ? 'Administras' : 'Participas';
    final String ruta = san.id == 'familiar' ? '/san/familiar' : '/san/oficina';
    return InkWell(
      onTap: () => Navigator.of(context).pushNamed(ruta),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(san.nombre, style: t.textTheme.titleMedium)),
                const SizedBox(width: 8),
                Text(rol, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Ronda(san: san),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (int i = 0; i < lineas.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: Text(lineas[i], style: t.textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Fila _actividad(IconoMiSan icono, String titulo, String detalle) {
    return Fila(inicio: CuadritoIcono(icono), titulo: titulo, subtitulo: detalle);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: <Widget>[
          BandaPestana(
            titulo: 'Mis sanes',
            subtitulo: 'Jueves 3 de diciembre · la quincena cierra el 15',
            inicio: MarcaMiSan(tam: 44, navidad: temporadaNavidad),
            acciones: <Widget>[_acciones(context)],
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: estado,
              builder: (BuildContext context, Widget? _) {
                final int pc = estado.porConfirmarOficina;
                final String sufijoPc = pc == 0
                    ? ''
                    : (pc == 1 ? ' · 1 pago por confirmar' : ' · $pc pagos por confirmar');
                final List<String> lineasOficina = <String>[
                  'Tu turno: ${oficina.tuNumero} · recibes ${rd(oficina.entrega)} el ${oficina.tuTurno.fecha}',
                  'Confirmados ${rd(estado.confirmadosOficina * oficina.cuota)}$sufijoPc',
                ];
                final String quien = familiar.turnoProximo.miembro.corto;
                final String cuotaFamiliar;
                switch (estado.pagoFamiliar) {
                  case PagoFamiliar.pendiente:
                    cuotaFamiliar = 'Tu cuota de esta semana: pendiente';
                    break;
                  case PagoFamiliar.enviado:
                    cuotaFamiliar = 'Tu cuota de esta semana: enviada, falta que $quien confirme';
                    break;
                  case PagoFamiliar.confirmado:
                    cuotaFamiliar = 'Tu cuota de esta semana: confirmada';
                    break;
                }
                final List<String> lineasFamiliar = <String>[
                  'Tu turno: ${familiar.tuNumero} · recibes ${rd(familiar.entrega)} el ${familiar.tuTurno.fecha}',
                  cuotaFamiliar,
                ];
                final PagoFamiliar pago = estado.pagoFamiliar;
                return ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    Grupo(titulo: 'Te toca', sangria: 72, hijos: _teToca(context)),
                    Grupo(
                      titulo: 'Tus sanes',
                      hijos: <Widget>[_tarjetaSan(context, oficina, lineasOficina)],
                    ),
                    Grupo(
                      margen: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      hijos: <Widget>[_tarjetaSan(context, familiar, lineasFamiliar)],
                    ),
                    Grupo(
                      titulo: 'Actividad',
                      sangria: 72,
                      hijos: <Widget>[
                        if (pago == PagoFamiliar.confirmado)
                          _actividad(
                            IconoMiSan.verificado,
                            '$quien confirmó tu cuota',
                            'San familiar · hoy, 10:20 a. m.',
                          )
                        else if (pago == PagoFamiliar.enviado)
                          _actividad(
                            IconoMiSan.comprobante,
                            'Enviaste tu cuota a $quien · falta que confirme',
                            'San familiar · hoy, 10:02 a. m.',
                          ),
                        _actividad(IconoMiSan.comprobante, 'Wanda E. te envió la cuota del 15 dic',
                            'San de la oficina · hoy, 9:40 a. m.'),
                        _actividad(IconoMiSan.recordatorio,
                            'Recordatorio enviado por WhatsApp a 2 personas', 'San de la oficina · ayer'),
                        _actividad(IconoMiSan.cuenta, 'Rafael R. recibió RD\$4,000',
                            'San familiar · 28 nov'),
                      ],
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
