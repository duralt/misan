import 'package:flutter/services.dart';

/// Un paquete del que no se puede leer nada, como la web sin conexión.
class CatalogoRoto extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw Exception('sin conexión');
}
