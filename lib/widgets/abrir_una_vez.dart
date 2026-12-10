import '../archivos/archivos.dart' show abrirEnlace;
import 'cerrar_hoja.dart' show unaVez;

/// Abre un enlace externo (WhatsApp…) UNA sola vez por toque: un segundo toque seguido al mismo enlace no abre
/// otra ventana. Pasa por [unaVez] y se suelta pasado un instante.
void abrirEnlaceUnaVez(String url) {
  unaVez('enlace-$url', () async {
    abrirEnlace(url);
    await Future<void>.delayed(const Duration(milliseconds: 700));
  });
}
