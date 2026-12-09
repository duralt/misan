import 'package:flutter/widgets.dart';

/// Cierra la hoja, el diálogo o la pantalla de [context] UNA sola vez: si ya se está cerrando (segundo
/// toque, Enter antes de que termine la animación), no hace nada. Un `pop()` de más cerraría la pantalla
/// de abajo. [resultado] es lo que recibe quien abrió la hoja. Devuelve si la cerró; quien hace algo
/// además de cerrar, que lo haga solo si devuelve verdadero.
/// Regla de la versión conectada: ningún `pop()` directo en `lib/pantallas/real` (lo vigila una prueba).
bool cerrarUnaVez(BuildContext context, [Object? resultado]) {
  if (ModalRoute.of(context)?.isCurrent != true) return false;
  Navigator.of(context).pop(resultado);
  return true;
}

final Set<Object> _enCurso = <Object>{};

/// Una acción a la vez: corre [accion] solo si no hay otra con la misma [clave] en curso (el segundo
/// toque, mientras el servidor aún no respondió, no llama nada). Quien ya tenga su propia bandera
/// (`_ocupado`, `_enviando`…) puede seguir con ella.
Future<void> unaVez(Object clave, Future<void> Function() accion) async {
  if (!_enCurso.add(clave)) return;
  try {
    await accion();
  } finally {
    _enCurso.remove(clave);
  }
}
