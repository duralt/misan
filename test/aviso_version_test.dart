import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/version/aviso_version.dart';
import 'package:misan/version/version.dart';

import 'real_ayuda.dart';

/// 0.20.6: aviso de versión nueva (ahora.json) y la versión compilada en un solo sitio.
void main() {
  /// `version:` de pubspec.yaml, tal cual.
  String versionDePubspec() {
    final String texto = File('pubspec.yaml').readAsStringSync();
    final RegExpMatch m = RegExp(r'^version:\s*(\S+)\s*$', multiLine: true).firstMatch(texto)!;
    return m.group(1)!;
  }

  Future<void> abrir(WidgetTester tester, String ruta) async {
    telefonoReal(tester);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  final List<String> leidas = <String>[];
  int recargas = 0;

  /// Lector falso: contesta [texto] (null = no se pudo leer) y apunta la ruta pedida.
  void publicada(String? texto, {bool falla = false}) {
    leidas.clear();
    recargas = 0;
    avisoDeVersion.usarParaPruebas(
      leer: (String ruta) async {
        leidas.add(ruta);
        if (falla) throw Exception('sin red');
        return texto;
      },
      recargar: () => recargas++,
    );
  }

  tearDown(() => avisoDeVersion.usarParaPruebas(leer: (String _) async => null));

  group('la versión compilada sale de un solo sitio', () {
    test('es la misma que pubspec.yaml', () {
      expect(versionCompilada, versionDePubspec());
    });

    test('el texto de Perfil es «MiSan» y la versión de pubspec.yaml sin el número de compilación', () {
      expect(textoVersion, 'MiSan ${versionDePubspec().split('+').first}');
    });
  });

  group('aviso de versión nueva', () {
    testWidgets('misma versión publicada: sin banda', (WidgetTester tester) async {
      publicada('{"version":"$versionCompilada","sha":"abcd1234"}');
      await abrir(tester, '/inicio');
      await avisoDeVersion.revisar();
      await tester.pump();
      expect(find.text('Hay una versión nueva de MiSan.'), findsNothing);
      expect(find.text('Actualizar'), findsNothing);
      expect(leidas, hasLength(1));
      expect(leidas.single, matches(RegExp(r'^ahora\.json\?t=\d+$')));
      await cerrar(tester);
    });

    testWidgets('versión distinta: banda arriba, no tapa nada, y «Actualizar» recarga',
        (WidgetTester tester) async {
      publicada('{"version":"9.9.9+999","sha":"abcd1234"}');
      await abrir(tester, '/inicio');
      final double arribaAntes = tester.getTopLeft(find.byType(Navigator).first).dy;
      await avisoDeVersion.revisar();
      await tester.pump();
      expect(find.text('Hay una versión nueva de MiSan.'), findsOneWidget);
      expect(find.text('Actualizar'), findsOneWidget);
      // La banda empuja la app hacia abajo: lo de arriba no queda debajo de la banda.
      final double finBanda = tester.getBottomLeft(find.byType(BandaDeVersion)).dy;
      expect(tester.getTopLeft(find.byType(Navigator).first).dy, greaterThanOrEqualTo(finBanda));
      expect(finBanda, greaterThan(arribaAntes));
      // No recarga sola: solo con el botón.
      expect(recargas, 0);
      await tester.tap(find.text('Actualizar'));
      await tester.pump();
      expect(recargas, 1);
      await cerrar(tester);
    });

    test('cada lectura lleva ?t=<milisegundos>', () async {
      publicada('{"version":"$versionCompilada"}');
      await avisoDeVersion.revisar();
      await avisoDeVersion.revisar();
      expect(leidas, hasLength(2));
      for (final String r in leidas) {
        expect(r, matches(RegExp(r'^ahora\.json\?t=\d+$')));
      }
    });

    testWidgets('fallo de lectura (sin red, 404 o mal escrito): sin banda', (WidgetTester tester) async {
      await abrir(tester, '/inicio');
      publicada(null, falla: true);
      await avisoDeVersion.revisar();
      await tester.pump();
      expect(find.text('Hay una versión nueva de MiSan.'), findsNothing);
      publicada(null);
      await avisoDeVersion.revisar();
      await tester.pump();
      expect(find.text('Hay una versión nueva de MiSan.'), findsNothing);
      publicada('<html>No encontrado</html>');
      await avisoDeVersion.revisar();
      await tester.pump();
      expect(find.text('Hay una versión nueva de MiSan.'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('en la versión conectada también sale la banda', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      publicada('{"version":"9.9.9+999","sha":"abcd1234"}');
      await abrir(tester, '/inicio');
      await avisoDeVersion.revisar();
      await tester.pump();
      expect(find.text('Hay una versión nueva de MiSan.'), findsOneWidget);
      expect(find.text('Actualizar'), findsOneWidget);
      await cerrar(tester);
    });
  });
}
