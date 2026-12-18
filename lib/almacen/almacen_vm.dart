import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import '../en_el_telefono.dart';
import 'almacen_base.dart';

/// Lo guardado en el teléfono (Android), ya leído entero: las lecturas son al instante, como localStorage en la web, y
/// guardar escribe en el teléfono sin esperar. Usa las mismas claves que la web. Si el teléfono no deja leer o guardar,
/// la app sigue igual.
class AlmacenDelTelefono implements AlmacenLocal {
  AlmacenDelTelefono({
    required String? Function(String clave) leer,
    required Future<void> Function(String clave, String valor) escribir,
  })  : _leer = leer,
        _escribir = escribir;

  final String? Function(String clave) _leer;
  final Future<void> Function(String clave, String valor) _escribir;

  @override
  String? leer(String clave) {
    try {
      return _leer(clave);
    } catch (_) {
      return null;
    }
  }

  @override
  void guardar(String clave, String valor) {
    try {
      unawaited(_escribir(clave, valor).then<void>((_) {}, onError: (Object _) {}));
    } catch (_) {}
  }
}

/// Quien abre lo guardado en el teléfono (shared_preferences, todo leído de una vez). Las pruebas lo sustituyen por
/// uno en memoria.
Future<AlmacenLocal> Function() abridorDelAlmacen = _abrirPreferencias;

Future<AlmacenLocal> _abrirPreferencias() async {
  final SharedPreferencesWithCache p =
      await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions());
  return AlmacenDelTelefono(leer: p.getString, escribir: p.setString);
}

AlmacenLocal? _delTelefono;

/// Lee de una vez lo guardado en el teléfono, antes de abrir la app (`main` lo espera antes de `runApp`). Si falla o
/// tarda más de [espera], la app abre igual sin recordar nada, como la web cuando el navegador no deja guardar.
/// En las pruebas no hace nada.
Future<void> prepararAlmacen({Duration espera = const Duration(seconds: 3)}) async {
  if (!enElTelefono()) return;
  try {
    _delTelefono = await abridorDelAlmacen().timeout(espera);
  } catch (_) {
    _delTelefono = null;
  }
}

/// Para las pruebas: olvida lo leído, como al cerrar la app.
@visibleForTesting
void olvidarAlmacenDelTelefono() => _delTelefono = null;

/// En el teléfono, lo guardado allí (tras [prepararAlmacen]); en las pruebas, nada.
AlmacenLocal almacenDelNavegador() => _delTelefono ?? const AlmacenNulo();
