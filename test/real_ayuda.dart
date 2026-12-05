import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/real/datos_real.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/modo.dart';
import 'package:misan/servidor/servidor.dart';

import 'servidor_falso.dart';

/// Pone el modo real con un servidor falso; al terminar la prueba todo vuelve a la maqueta.
void prepararReal(ServidorFalso falso) {
  modoRealForzado = true;
  servidor = falso;
  sesionReal.iniciar();
  borradorDatos.borrar();
  addTearDown(() {
    modoRealForzado = null;
    borradorDatos.borrar();
  });
}

void telefonoReal(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Servidor falso con una sesión ya abierta y una persona con [nombre] (vacío = persona nueva).
ServidorFalso servidorConSesion({String nombre = 'Ana', String apellido = 'Pérez'}) {
  final ServidorFalso f = ServidorFalso(
    sesionInicial: const SesionReal(personaId: 'p-1', correo: 'ana@ejemplo.com'),
  );
  f.tablas['personas']!.add(<String, Object?>{
    'id': 'p-1',
    'nombre': nombre,
    'apellido': apellido,
    'foto_path': null,
    'encontrable': true,
  });
  return f;
}
