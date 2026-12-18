// Descargar y elegir archivos y fotos, y abrir enlaces y páginas. En la web usa dart:js_interop; en Android, los
// diálogos del sistema («Guardar», el selector de archivos, la cámara y la galería); en las pruebas (VM) no tocan
// la plataforma: solo anotan lo que se pidió.
export 'archivo_elegido.dart';
export 'archivos_vm.dart' if (dart.library.js_interop) 'archivos_web.dart';
