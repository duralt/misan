import 'dart:io' show Platform;

/// Si las piezas del teléfono se usan de verdad: abrir enlaces y páginas, elegir fotos y archivos, guardar descargas y
/// lo guardado en el teléfono. En Android (e iOS) sí; en `flutter test`, que corre en la computadora, no: así ninguna
/// prueba toca la plataforma. Las pruebas pueden fijarlo.
/// Solo lo usa el código de la VM (los `*_vm.dart`): la web no tiene `dart:io`.
bool Function() enElTelefono =
    () => !Platform.environment.containsKey('FLUTTER_TEST') && (Platform.isAndroid || Platform.isIOS);
