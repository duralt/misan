import '../servidor/servidor.dart';
import 'sesion_real.dart';

/// Mi persona tal como está en la base.
class PersonaReal {
  const PersonaReal({
    required this.id,
    required this.nombre,
    required this.apellido,
    required this.fotoPath,
    required this.encontrable,
  });

  final String id;
  final String nombre;
  final String apellido;
  final String? fotoPath;
  final bool encontrable;

  /// Una persona nueva llega con el nombre vacío: hay que pedírselo.
  bool get sinNombre => nombre.trim().isEmpty;

  String get nombreCompleto => '$nombre $apellido'.trim();
}

/// Un san de «Tus sanes» (la base solo deja ver los míos).
class SanResumen {
  const SanResumen({required this.id, required this.nombre, required this.estado});

  final String id;
  final String nombre;
  final String estado;
}

String _personaId() {
  final SesionReal? s = sesionReal.actual;
  if (s == null) throw ErrorDeServidor('Tu sesión venció. Entra otra vez.', sesionVencida: true);
  return s.personaId;
}

/// Nombre o apellido bueno: de 1 a 60 caracteres sin contar espacios de los lados.
bool nombreValido(String texto) {
  final int n = texto.trim().length;
  return n >= 1 && n <= 60;
}

Future<PersonaReal> miPersona() async {
  final String id = _personaId();
  final List<Map<String, Object?>> filas =
      await vigilarSesion(() => servidor.leer('personas', iguales: <String, Object?>{'id': id}));
  if (filas.isEmpty) throw ErrorDeServidor('No encontramos tu perfil. Inténtalo otra vez.');
  final Map<String, Object?> f = filas.first;
  return PersonaReal(
    id: id,
    nombre: (f['nombre'] as String?) ?? '',
    apellido: (f['apellido'] as String?) ?? '',
    fotoPath: f['foto_path'] as String?,
    encontrable: (f['encontrable'] as bool?) ?? true,
  );
}

/// Guarda nombre y apellido con una sola llamada; si alguno no vale, no llama.
Future<void> guardarNombre(String nombre, String apellido) async {
  if (!nombreValido(nombre) || !nombreValido(apellido)) {
    throw ErrorDeServidor('Escribe tu nombre y tu apellido, de 1 a 60 letras cada uno.');
  }
  final String id = _personaId();
  await vigilarSesion(() => servidor.cambiar(
        'personas',
        <String, Object?>{'nombre': nombre.trim(), 'apellido': apellido.trim()},
        iguales: <String, Object?>{'id': id},
      ));
}

/// Mis sanes, del más viejo al más nuevo (la base devuelve solo los míos).
Future<List<SanResumen>> misSanes() async {
  final List<Map<String, Object?>> filas =
      await vigilarSesion(() => servidor.leer('sanes', columnas: 'id,nombre,estado', orden: 'creado'));
  return filas
      .map((Map<String, Object?> f) => SanResumen(
            id: '${f['id']}',
            nombre: (f['nombre'] as String?) ?? '',
            estado: (f['estado'] as String?) ?? '',
          ))
      .toList();
}
