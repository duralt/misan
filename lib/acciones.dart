import 'package:flutter/material.dart';

import 'datos.dart';
import 'tema.dart';

/// «Ya pagué» en el san familiar: queda esperando que la administradora confirme.
void yaPague(BuildContext context) {
  estado.marcarEsperando();
  avisar(
    context,
    'Le avisamos a Altagracia R. para que confirme tu pago',
    accion: 'Deshacer',
    alTocar: estado.deshacerEsperando,
  );
}

/// «Pedir cambio de turno» en el san familiar.
void pedirCambioDeTurno(BuildContext context) {
  estado.pedirCambio();
  avisar(
    context,
    'Le enviamos tu solicitud a Altagracia R.',
    accion: 'Deshacer',
    alTocar: estado.cancelarPedidoCambio,
  );
}
