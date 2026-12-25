import 'dart:typed_data';

import '../idioma.dart';

// La puerta al servidor. Solo `servidor_supabase.dart` conoce la librería de Supabase;
// el resto de la app (y las pruebas, con `ServidorFalso`) habla con esta clase.

/// Error que se le enseña a la persona: llega en español y [mensaje] lo dice en el idioma en uso.
class ErrorDeServidor implements Exception {
  ErrorDeServidor(this.original,
      {this.sinRed = false,
      this.sesionVencida = false,
      this.funcionNoExiste = false,
      this.esRegla = true,
      this.frenado = false,
      this.funcion,
      this.codigo});

  /// El mensaje en español, como llegó: es el que lee el código que necesita saber qué pasó.
  final String original;

  /// El mensaje para enseñar, traducido en el momento de pedirlo.
  String get mensaje => trServidor(original);

  /// Verdadero cuando la sesión ya no vale: hay que volver a entrar.
  final bool sesionVencida;

  /// Verdadero cuando no hubo conexión con el servidor.
  final bool sinRed;

  /// Verdadero cuando la función pedida (o esa forma de llamarla) todavía no está en el servidor.
  final bool funcionNoExiste;

  /// Verdadero si es una regla del san (los `raise exception` del servidor, código P0001) o un aviso que la
  /// persona puede arreglar; falso si es un fallo (5xx, permisos, tipos, respuestas raras).
  final bool esRegla;

  /// Verdadero cuando el servidor frenó por pedir demasiado seguido (HTTP 429) o por un tope de subidas: nunca es
  /// un fallo que se ofrezca reportar, ni repetido.
  final bool frenado;

  /// Qué función del servidor falló y con qué código, si se sabe (para reportar el fallo).
  String? funcion;
  String? codigo;

  @override
  String toString() => 'ErrorDeServidor: $original';
}

/// La sesión abierta: quién es la persona y con qué correo entró.
class SesionReal {
  const SesionReal({required this.personaId, required this.correo});

  final String personaId;
  final String correo;
}

abstract class Servidor {
  /// La sesión actual, o null si nadie ha entrado.
  SesionReal? get sesion;

  /// Avisa cada vez que se abre o se cierra la sesión.
  Stream<SesionReal?> get cambiosDeSesion;

  /// Manda el código por correo; crea la cuenta si no existe.
  Future<void> pedirCodigo(String correo, {String? idioma});

  /// Entra con el código (6 u 8 cifras) que llegó al correo.
  Future<SesionReal> entrarConCodigo(String correo, String codigo);

  Future<void> salir();

  /// ¿La cuenta de la sesión guardada sigue viva en el servidor? Falso solo si el servidor dice que ya no existe
  /// o que la sesión no vale (y entonces cierra la sesión SOLO en este aparato). Sin red o con dudas: verdadero.
  Future<bool> cuentaSigueViva();

  /// Llama a una función de la base.
  Future<Object?> rpc(String funcion, [Map<String, Object?> datos = const <String, Object?>{}]);

  /// Lee filas de una tabla (la base decide cuáles puede ver la persona).
  Future<List<Map<String, Object?>>> leer(
    String tabla, {
    String columnas = '*',
    Map<String, Object?> iguales = const <String, Object?>{},
    String? orden,
  });

  /// Cambia filas; solo `personas` (columnas con permiso) y siempre con [iguales]:
  /// con otra tabla o sin [iguales] lanza `ArgumentError`.
  Future<void> cambiar(
    String tabla,
    Map<String, Object?> valores, {
    required Map<String, Object?> iguales,
  });

  /// Guarda MI cuenta de cobro (la tabla `cuentas_cobro` solo la ve y la cambia su dueña).
  Future<void> guardarCuentaCobro(Map<String, Object?> fila);

  /// Sube un comprobante al almacén `capturas`, en la carpeta de la persona; devuelve la ruta.
  Future<String> subirCaptura(Uint8List bytes, String extension);

  /// Una dirección temporal para ver un comprobante (la base decide quién puede).
  Future<String> enlaceCaptura(String ruta);
}

/// El servidor del modo real. Se pone en `main()` solo si `modoReal`.
late Servidor servidor;
