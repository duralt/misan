import 'package:url_launcher/url_launcher.dart';

/// Abre [direccion] en el navegador del teléfono (fuera de la app). Falso si no se pudo.
Future<bool> abrirEnlaceExterno(Uri direccion) async {
  try {
    return await launchUrl(direccion, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
