/// En la VM no hay página: no lee nada.
Future<String?> leerTextoFresco(String ruta) async => null;

/// En la VM no hay página: no recarga nada.
void recargarPagina() {}

/// En la VM no hay pestaña: nunca avisa.
void alVolverALaVista(void Function() f) {}

/// En la VM no hay página: no cambia nada.
void ponerIdiomaDeLaPagina(String idioma, String titulo) {}
