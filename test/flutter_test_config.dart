import 'dart:async';
import 'dart:ui' show Locale;

import 'package:misan/idioma.dart';

/// Las pruebas corren como en un aparato en español; la que quiera otro lo pone con [usarIdiomasDelAparato].
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  usarIdiomasDelAparato(() => const <Locale>[Locale('es')]);
  await testMain();
}
