/// Las páginas de la portada (misan.do) en el idioma en uso (0.45.1).
library;

import 'idioma.dart';
import 'servidor/modo.dart';

/// La [pagina] de la portada en el idioma en uso: en español, igual; en inglés y francés, `/en/…` o `/fr/…`
/// (la de Android, `/android/en/` o `/android/fr/`). Lo demás queda como está: la app (invitaciones), el .apk y
/// `ultima.json`.
Uri enlaceMisan(Uri pagina) {
  final Idioma idioma = idiomaEnUso.value;
  if (idioma == Idioma.es || pagina.host == anfitrionDeLaAppReal) return pagina;
  final String codigo = idioma.codigo;
  switch (pagina.path) {
    case '':
    case '/':
      return pagina.replace(path: '/$codigo/');
    case '/terminos/':
    case '/privacidad/':
    case '/encuesta/':
      return pagina.replace(path: '/$codigo${pagina.path}');
    case '/android/':
      return pagina.replace(path: '/android/$codigo/');
    default:
      return pagina;
  }
}
