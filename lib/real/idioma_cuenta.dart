/// El idioma en la cuenta (0.45.0): `mi_idioma()` y `poner_idioma`. Ningún fallo de aquí (tampoco que la función
/// todavía no exista) se enseña ni se reporta: el idioma nunca estorba la entrada.
library;

import '../idioma.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import 'avisos_reales.dart';
import 'sanes_reales.dart';
import 'sesion_real.dart';
import 'whatsapp_real.dart' show waPropio;

Object? _servidorAlDia;
String? _personaAlDia;

/// Al cambiar de idioma: olvida los textos ya armados que sobreviven a las pantallas (errores, avisos y franjas), para
/// que ninguno quede en el idioma viejo.
void olvidarTextosDelIdiomaAnterior() {
  sesionReal.error = null;
  sesionReal.aviso = null;
  sanesReales.error = null;
  sanesReales.franjaArmar.clear();
  avisosReales.error = null;
  waPropio.error = null;
}

/// Con sesión, le dice a la cuenta el idioma elegido aquí (o el que se está usando).
Future<void> contarIdiomaALaCuenta() async {
  if (!modoReal || sesionReal.actual == null) return;
  try {
    await servidor.rpc('poner_idioma', <String, Object?>{'p_idioma': (idiomaElegidoAqui ? idiomaGuardado : idiomaEnUso.value).codigo});
  } catch (_) {}
}

/// Tras entrar o recuperar la sesión, una sola vez: si aquí ya se eligió idioma, la cuenta lo aprende; si no, la
/// app toma el de la cuenta.
Future<void> ponerIdiomaAlDia() async {
  if (!modoReal) return;
  final String? persona = sesionReal.actual?.personaId;
  if (persona == null) {
    _personaAlDia = null;
    return;
  }
  if (persona == _personaAlDia && identical(servidor, _servidorAlDia)) return;
  _personaAlDia = persona;
  _servidorAlDia = servidor;
  if (idiomaElegidoAqui) {
    await contarIdiomaALaCuenta();
    return;
  }
  try {
    final Object? r = await servidor.rpc('mi_idioma');
    // Mientras contestaba pudieron salir de la cuenta o elegir idioma aquí.
    if (r is! String || idiomaElegidoAqui || sesionReal.actual?.personaId != persona) return;
    final Idioma suyo = Idioma.deCodigo(r);
    if (suyo != idiomaEnUso.value || suyo != idiomaGuardado) await adoptarIdioma(suyo);
  } catch (_) {}
}
