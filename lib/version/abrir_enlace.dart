// Abrir una dirección en el navegador del teléfono, fuera de la app. En Android/VM usa `url_launcher`; en la web este
// código no se usa (el aviso de la APK no existe allí) y devuelve falso.
export 'abrir_enlace_vm.dart' if (dart.library.js_interop) 'abrir_enlace_web.dart';
