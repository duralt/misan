/// La versión compilada de MiSan, en un solo sitio. Tiene que ser igual a `version:` de
/// pubspec.yaml (una prueba lo comprueba). La publicación deja esa misma versión en
/// `ahora.json`, al lado de index.html; si la publicada es otra, la app avisa (ver aviso_version.dart).
const String versionCompilada = '0.22.11+93';

/// La parte que se enseña («0.22.11»), sin el número de compilación.
String get versionCorta => versionCompilada.split('+').first;

/// El texto de Perfil: «MiSan 0.22.11».
String get textoVersion => 'MiSan $versionCorta';
