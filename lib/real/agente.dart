// El navegador en que corre la app: en la web su userAgent; en la VM (pruebas) vacío.
export 'agente_vm.dart' if (dart.library.js_interop) 'agente_web.dart';
