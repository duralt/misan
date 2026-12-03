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
}) {
  final Widget cifra = MontoRD(monto, tam: 17);
  return Fila(
    titulo: titulo,
    subtitulo: subtitulo,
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
List<Widget> filasCuotasFamiliar({required bool conSan}) {
  final String pre = conSan ? 'San familiar · ' : '';
  final String c5 = conSan ? 'cuota del 5 dic' : 'Cuota del 5 dic';
  final String c28 = conSan ? 'cuota del 28 nov' : 'Cuota del 28 nov';
  final String c21 = conSan ? 'cuota del 21 nov' : 'Cuota del 21 nov';
  final String quien = familiar.turnoProximo.miembro.corto;
  final Widget primera;
  switch (estado.pagoFamiliar) {
    case PagoFamiliar.pendiente:
      primera = filaPago(titulo: '$pre$c5', monto: 500, estadoCuota: EstadoCuota.pendiente);
      break;
    case PagoFamiliar.enviado:
      primera = filaPago(
          titulo: '$pre$c5', monto: 500, subtitulo: 'Enviada, falta que $quien confirme');
      break;
    case PagoFamiliar.confirmado:
      primera = filaPago(titulo: '$pre$c5', monto: 500, subtitulo: 'Confirmada hoy');
      break;
  }
  return <Widget>[
    primera,
    filaPago(titulo: '$pre$c28', monto: 500, subtitulo: 'Pagaste el 27 nov'),
    filaPago(titulo: '$pre$c21', monto: 500, subtitulo: 'Pagaste el 20 nov'),
  ];
}

class PantallaPagos extends StatelessWidget {
  const PantallaPagos({super.key});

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
                final List<Widget> fam = filasCuotasFamiliar(conSan: true);
                final int pc = estado.porConfirmarOficina;
                final int confirmado = estado.confirmadosOficina * oficina.cuota;
                final int total = oficina.numeros * oficina.cuota;
                final String detalle =
                    '${rd(confirmado)} confirmados de ${rd(total)}${pc > 0 ? ' · $pc por confirmar' : ''}';
                return ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    Grupo(
                      titulo: 'Te van a pagar',
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.comprobante),
                          titulo: 'Cuota del 15 dic · San de la oficina',
                          subtitulo: detalle,
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/validar'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: 'Tus cuotas',
                      hijos: <Widget>[
                        fam[0],
                        filaPago(
                          titulo: 'San de la oficina · cuota del 15 dic',
                          monto: 2000,
                          subtitulo: 'Tu propia cuota · cuenta como pagada',
                        ),
                        filaPago(
                          titulo: 'San de la oficina · cuota del 30 nov',
                          monto: 2000,
                          subtitulo: 'Pagaste el 25 nov',
                        ),
                        fam[1],
                        fam[2],
                      ],
                    ),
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
