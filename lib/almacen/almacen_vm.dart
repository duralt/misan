import 'almacen_base.dart';

/// En la VM no hay navegador: no guarda nada.
AlmacenLocal almacenDelNavegador() => const AlmacenNulo();
