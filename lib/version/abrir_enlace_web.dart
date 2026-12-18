/// En la web no se usa (el aviso de la APK solo existe en Android): no abre nada.
Future<bool> abrirEnlaceExterno(Uri direccion) async => false;

/// En la web tampoco se usa: no abre nada.
Future<bool> abrirEnlaceEnLaApp(Uri direccion) async => false;
