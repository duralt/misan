import 'package:url_launcher/url_launcher.dart';

/// Abre [direccion] en el navegador del teléfono (fuera de la app). Falso si no se pudo.
Future<bool> abrirEnlaceExterno(Uri direccion) async {
  try {
    return await launchUrl(direccion, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Abre [direccion] dentro de la app, con la vista de navegador del sistema (una pestaña del navegador encima de la
/// app); si no se puede, en el navegador del teléfono. Falso si no se pudo de ninguna forma.
/// [lanzar] es para las pruebas: por defecto, `launchUrl` de url_launcher.
Future<bool> abrirEnlaceEnLaApp(Uri direccion, {Future<bool> Function(Uri direccion, LaunchMode modo)? lanzar}) async {
  final Future<bool> Function(Uri direccion, LaunchMode modo) abrir = lanzar ?? _lanzar;
  try {
    if (await abrir(direccion, LaunchMode.inAppBrowserView)) return true;
  } catch (_) {}
  try {
    return await abrir(direccion, LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> _lanzar(Uri direccion, LaunchMode modo) => launchUrl(direccion, mode: modo);
