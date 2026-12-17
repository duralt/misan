import 'package:flutter/foundation.dart' show visibleForTesting;

// Modo de la app: maqueta (sin red, como siempre) o real (con Supabase).
// Las llaves llegan al compilar con --dart-define; nunca se escriben en el repositorio.
const String misanUrl = String.fromEnvironment('MISAN_URL');
const String misanAnon = String.fromEnvironment('MISAN_ANON');

/// Dirección pública de esta versión de la app, sin barra final. Cada versión publicada lleva la suya.
const String misanApp = String.fromEnvironment('MISAN_APP', defaultValue: 'https://duralt.github.io/misan/beta');

/// Dirección de un JSON con la última APK de Android (`{"version","compilacion","url","peso_mb"}`). Vacía por defecto:
/// sin ella, en la web o fuera de Android, el aviso de «versión nueva» de la APK no existe (ver version/aviso_apk.dart).
const String misanApkAviso = String.fromEnvironment('MISAN_APK_AVISO');

bool? _modoForzado;

/// Solo para pruebas: fuerza el modo sin depender de `--dart-define` (null lo deja como estaba).
@visibleForTesting
set modoRealForzado(bool? valor) => _modoForzado = valor;

/// Verdadero solo si se compiló con la URL y la llave pública del proyecto.
bool get modoReal => _modoForzado ?? (misanUrl.isNotEmpty && misanAnon.isNotEmpty);
