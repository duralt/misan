// Modo de la app: maqueta (sin red, como siempre) o real (con Supabase).
// Las llaves llegan al compilar con --dart-define; nunca se escriben en el repositorio.
const String misanUrl = String.fromEnvironment('MISAN_URL');
const String misanAnon = String.fromEnvironment('MISAN_ANON');

/// Verdadero solo si se compiló con la URL y la llave pública del proyecto.
bool get modoReal => misanUrl.isNotEmpty && misanAnon.isNotEmpty;
