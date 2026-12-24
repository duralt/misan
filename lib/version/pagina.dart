// Leer un archivo de la página sin caché, recargar la página y saber cuándo la pestaña vuelve a
// estar a la vista, y poner el idioma de la página. En la web usa dart:js_interop; en la VM (pruebas) no hace nada.
export 'pagina_vm.dart' if (dart.library.js_interop) 'pagina_web.dart';
