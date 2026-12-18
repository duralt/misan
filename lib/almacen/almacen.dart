// Guardar lo que la persona eligió en el teléfono. En la web usa localStorage (dart:js_interop); en Android,
// shared_preferences, leído entero antes de abrir la app (main espera a prepararAlmacen); en las pruebas (VM) no guarda
// nada, salvo el almacén en memoria que las pruebas le pasan.
export 'almacen_base.dart';
export 'almacen_vm.dart' if (dart.library.js_interop) 'almacen_web.dart';
