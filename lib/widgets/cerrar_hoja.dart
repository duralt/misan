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

/// Las acciones de [unaVez] en curso, para que los botones se apaguen mientras esperan al servidor
/// (véase [MientrasUnaVez]).
final ValueNotifier<Set<Object>> accionesEnCurso = ValueNotifier<Set<Object>>(<Object>{});

/// Una acción a la vez: corre [accion] solo si no hay otra con la misma [clave] en curso (el segundo
/// toque, mientras el servidor aún no respondió, no llama nada). Quien ya tenga su propia bandera
/// (`_ocupado`, `_enviando`…) puede seguir con ella.
Future<void> unaVez(Object clave, Future<void> Function() accion) async {
  if (accionesEnCurso.value.contains(clave)) return;
  accionesEnCurso.value = <Object>{...accionesEnCurso.value, clave};
  try {
    await accion();
  } finally {
    accionesEnCurso.value = <Object>{...accionesEnCurso.value}..remove(clave);
  }
}

/// Arma un botón que se apaga mientras corre la acción [clave] de [unaVez]. La [clave] tiene que ser
/// la misma que usa la llamada a [unaVez] de ese botón.
class MientrasUnaVez extends StatelessWidget {
  const MientrasUnaVez({super.key, required this.clave, required this.builder});

  final Object clave;
  final Widget Function(BuildContext context, bool ocupado) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<Object>>(
        valueListenable: accionesEnCurso,
        builder: (BuildContext c, Set<Object> s, Widget? _) => builder(c, s.contains(clave)),
      );
}
