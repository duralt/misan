// PROVISIONAL del agente Guion: lo reemplaza el de la rama trabajo/0450-app.
import 'package:flutter/foundation.dart';

enum Idioma {
  es('es', 'Español'),
  en('en', 'English'),
  fr('fr', 'Français');

  const Idioma(this.codigo, this.nombre);
  final String codigo;
  final String nombre;

  static Idioma deCodigo(String? codigo) =>
      Idioma.values.firstWhere((Idioma i) => i.codigo == codigo, orElse: () => Idioma.es);
}

final ValueNotifier<Idioma> _enUso = ValueNotifier<Idioma>(Idioma.es);
ValueListenable<Idioma> get idiomaEnUso => _enUso;

final RegExp _valor = RegExp(r'\{(\w+)\}');

String tr(String es, [Map<String, Object?>? valores]) => valores == null
    ? es
    : es.replaceAllMapped(_valor, (Match m) => valores.containsKey(m[1]) ? '${valores[m[1]]}' : m[0]!);

String tn(num n, String uno, String otros, [Map<String, Object?>? valores]) =>
    tr(n == 1 ? uno : otros, <String, Object?>{'n': n, ...?valores});

String trServidor(String mensaje) => mensaje;

Future<void> iniciarIdioma() async {}

Future<void> cambiarIdioma(Idioma idioma) async => _enUso.value = idioma;

bool get idiomaElegidoAqui => false;

void fijarIdiomaParaPruebas(Idioma idioma, {Map<String, String>? catalogo}) => _enUso.value = idioma;
