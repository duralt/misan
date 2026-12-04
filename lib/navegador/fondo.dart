// Pinta el fondo de la página web para que, en el iPhone, la franja de arriba y la de abajo
// sigan al tema. En la web usa dart:js_interop; en la VM (pruebas) no hace nada.
export 'fondo_base.dart';
export 'fondo_vm.dart' if (dart.library.js_interop) 'fondo_web.dart';
