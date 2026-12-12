import 'package:flutter/foundation.dart' show visibleForTesting;

// Modo de la app: maqueta (sin red, como siempre) o real (con Supabase).
// Las llaves llegan al compilar con --dart-define; nunca se escriben en el repositorio.
const String misanUrl = String.fromEnvironment('MISAN_URL');
const String misanAnon = String.fromEnvironment('MISAN_ANON');

/// Dirección pública de esta versión de la app, sin barra final. Cada versión publicada lleva la suya.
const String misanApp = String.fromEnvironment('MISAN_APP', defaultValue: 'https://duralt.github.io/misan/beta');

bool? _modoForzado;

/// Solo para pruebas: fuerza el modo sin depender de `--dart-define` (null lo deja como estaba).
@visibleForTesting
set modoRealForzado(bool? valor) => _modoForzado = valor;

/// Verdadero solo si se compiló con la URL y la llave pública del proyecto.
bool get modoReal => _modoForzado ?? (misanUrl.isNotEmpty && misanAnon.isNotEmpty);
