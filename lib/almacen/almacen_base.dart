/// Un lugar donde guardar textos con una clave.
abstract class AlmacenLocal {
  String? leer(String clave);
  void guardar(String clave, String valor);
}

/// No guarda nada: es el de la VM y el de antes de abrir la app.
class AlmacenNulo implements AlmacenLocal {
  const AlmacenNulo();

  @override
  String? leer(String clave) => null;

  @override
  void guardar(String clave, String valor) {}
}

/// Guarda en memoria: para las pruebas, que simulan el teléfono con él.
class AlmacenEnMemoria implements AlmacenLocal {
  final Map<String, String> datos = <String, String>{};

  @override
  String? leer(String clave) => datos[clave];

  @override
  void guardar(String clave, String valor) => datos[clave] = valor;
}
