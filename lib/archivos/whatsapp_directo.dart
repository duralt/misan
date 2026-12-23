// WhatsApp directo desde MiSan instalada en el iPhone. Dart puro: la decisión se prueba sin navegador.
//
// En la app de la pantalla de inicio de iOS, `window.open` abre el navegador interno ENCIMA de MiSan; ese navegador
// pasa a WhatsApp y al volver queda abierto y en blanco. Con el esquema `whatsapp://` en la propia ventana no se abre
// nada encima.

final RegExp _enlaceWa = RegExp(r'^https://wa\.me/(\d*)(?:\?(.*))?$');

/// El esquema `whatsapp://send?…` de un enlace `https://wa.me/…`; nulo si [url] es otra cosa. El texto se pasa tal
/// cual viene codificado.
String? enlaceDirectoDeWhatsApp(String url) {
  final RegExpMatch? m = _enlaceWa.firstMatch(url);
  if (m == null) return null;
  final String numero = m.group(1)!;
  final String consulta = m.group(2) ?? '';
  final String partes = <String>[
    if (numero.isNotEmpty) 'phone=$numero',
    if (consulta.isNotEmpty) consulta,
  ].join('&');
  return partes.isEmpty ? 'whatsapp://send' : 'whatsapp://send?$partes';
}

/// Abre [url]. Solo con la app [instaladaEnIphone] y un enlace de WhatsApp va directo ([irA]), y si la app de
/// WhatsApp no sale ([vigilarSalida] llama a su función), se navega al enlace original. En lo demás, [abrirPestana].
/// Todo en el mismo toque: aquí no se espera nada antes de abrir.
void abrirEnlaceCon(
  String url, {
  required bool instaladaEnIphone,
  required void Function(String url) abrirPestana,
  required void Function(String url) irA,
  required void Function(void Function() siNoSalio) vigilarSalida,
}) {
  final String? directo = instaladaEnIphone ? enlaceDirectoDeWhatsApp(url) : null;
  if (directo == null) {
    abrirPestana(url);
    return;
  }
  irA(directo);
  vigilarSalida(() => irA(url));
}
