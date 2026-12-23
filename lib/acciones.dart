import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'datos.dart';
import 'idioma.dart';
import 'servidor/modo.dart' show misanApp;
import 'tema.dart';

/// «Ya pagué»: abre la pantalla para pagar la cuota del san familiar.
void irAPagar(BuildContext context) {
  Navigator.of(context).pushNamed('/pagar');
}

/// «Pedir cambio de turno» en el san familiar.
void pedirCambioDeTurno(BuildContext context) {
  estado.pedirCambio();
  avisar(
    context,
    tr('Le enviamos tu solicitud a Altagracia R.'),
    accion: tr('Deshacer'),
    alTocar: estado.cancelarPedidoCambio,
  );
}

/// Copia la invitación a MiSan para pasársela a quien no tiene WhatsApp activo.
void invitar(BuildContext context, Miembro m) {
  Clipboard.setData(ClipboardData(text: tr('Únete a mi san en MiSan: {misanApp}/', {'misanApp': misanApp})));
  avisar(context, tr('Invitación copiada. Pégala en un chat con {conPunto}', {'conPunto': conPunto(m.corto)}));
}
