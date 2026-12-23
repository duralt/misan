import '../idioma.dart';

/// La versión compilada de MiSan, en un solo sitio. Tiene que ser igual a `version:` de
/// pubspec.yaml (una prueba lo comprueba). La publicación deja esa misma versión en
/// `ahora.json`, al lado de index.html; si la publicada es otra, la app avisa (ver aviso_version.dart).
const String versionCompilada = '0.44.0+157';

/// La parte que se enseña («0.23.2»), sin el número de compilación.
String get versionCorta => versionCompilada.split('+').first;

/// El texto de Perfil: «MiSan 0.23.2».
String get textoVersion => tr('MiSan {versionCorta}', {'versionCorta': versionCorta});

/// El número de compilación («142») de [versionCompilada]: lo que la APK instalada compara con la publicada.
/// Es 0 si la versión no trae número.
int get numeroDeCompilacion {
  final List<String> partes = versionCompilada.split('+');
  return partes.length > 1 ? (int.tryParse(partes[1]) ?? 0) : 0;
}
