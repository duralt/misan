import 'package:flutter/material.dart';

import '../datos.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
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
  return <Widget>[
    if (estado.esperando)
      filaPago(titulo: '$pre$c5', monto: 500, subtitulo: 'Enviada, falta confirmar')
    else
      filaPago(titulo: '$pre$c5', monto: 500, estadoCuota: EstadoCuota.pendiente),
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
      appBar: AppBar(title: const Text('Pagos'), automaticallyImplyLeading: false),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final List<Widget> familiar = filasCuotasFamiliar(conSan: true);
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Grupo(
                titulo: 'Tus cuotas',
                hijos: <Widget>[
                  familiar[0],
                  filaPago(
                    titulo: 'San de la oficina · cuota del 15 dic',
                    monto: 2000,
                    subtitulo: 'Pagaste el 1 dic',
                  ),
                  filaPago(
                    titulo: 'San de la oficina · cuota del 30 nov',
                    monto: 2000,
                    subtitulo: 'Pagaste el 25 nov',
                  ),
                  familiar[1],
                  familiar[2],
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  'MiSan no mueve dinero: registra lo que cada quien transfiere y la administradora lo confirma.',
                  style: t.textTheme.labelMedium!
                      .copyWith(color: t.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
