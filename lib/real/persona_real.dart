import '../idioma.dart';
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
    this.terminosVersion,
    this.terminosAceptadosEn,
    this.conTerminos = false,
    this.creada,
  });

  final String id;
  final String nombre;
  final String apellido;
  final String? fotoPath;
  final bool encontrable;

  /// La versión de los términos que aceptó y cuándo (nulos si nunca aceptó).
  final String? terminosVersion;
  final DateTime? terminosAceptadosEn;

  /// El servidor trae las columnas de términos (si no, no se pide aceptar nada).
  final bool conTerminos;

  /// Cuándo se creó la cuenta (nulo si el servidor no lo trae).
  final DateTime? creada;

  /// Hay que pedirle que acepte los términos [version]: el servidor los maneja y no aceptó esa versión.
  bool debeAceptar(String version) => conTerminos && terminosVersion != version;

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
  if (s == null) throw ErrorDeServidor(tr('Tu sesión venció. Entra otra vez.'), sesionVencida: true);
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
  if (filas.isEmpty) {
    // Con sesión pero sin perfil: si la cuenta ya no existe (se borró desde otro aparato), la sesión guardada
    // no sirve; se cierra aquí y la app cae en «Entrar» con el aviso tranquilo.
    if (!await servidor.cuentaSigueViva()) {
      sesionReal.vencida();
      throw ErrorDeServidor(tr('Tu sesión venció. Entra otra vez.'), sesionVencida: true);
    }
    throw ErrorDeServidor(tr('No encontramos tu perfil. Inténtalo otra vez.'));
  }
  final Map<String, Object?> f = filas.first;
  return PersonaReal(
    id: id,
    nombre: (f['nombre'] as String?) ?? '',
    apellido: (f['apellido'] as String?) ?? '',
    fotoPath: f['foto_path'] as String?,
    encontrable: (f['encontrable'] as bool?) ?? true,
    conTerminos: f.containsKey('terminos_version'),
    terminosVersion: f['terminos_version'] as String?,
    terminosAceptadosEn: DateTime.tryParse('${f['terminos_aceptados_en']}'),
    creada: DateTime.tryParse('${f['creada']}')?.toLocal(),
  );
}

/// `aceptar_terminos(p_version)`. Si el servidor aún no tiene la función, sigue sin error y devuelve falso.
Future<bool> aceptarTerminosReal(String version) async {
  try {
    await vigilarSesion(() => servidor.rpc('aceptar_terminos', <String, Object?>{'p_version': version}));
    return true;
  } on ErrorDeServidor catch (e) {
    if (e.funcionNoExiste) return false;
    rethrow;
  }
}

/// Guarda nombre y apellido con una sola llamada; si alguno no vale, no llama.
Future<void> guardarNombre(String nombre, String apellido) async {
  if (!nombreValido(nombre) || !nombreValido(apellido)) {
    throw ErrorDeServidor(tr('Escribe tu nombre y tu apellido, de 1 a 60 letras cada uno.'));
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
