import 'package:flutter/widgets.dart';

/// Cierra la hoja o pantalla de [context] UNA sola vez: si ya se está cerrando (segundo toque, Enter
/// antes de que termine la animación), no hace nada. Un `pop()` de más cerraría la pantalla de abajo.
/// Devuelve si la cerró; quien hace algo además de cerrar, que lo haga solo si devuelve verdadero.
bool cerrarUnaVez(BuildContext context) {
  if (ModalRoute.of(context)?.isCurrent != true) return false;
  Navigator.of(context).pop();
  return true;
}
