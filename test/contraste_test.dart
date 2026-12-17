import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/tema.dart';

/// Luminancia relativa de WCAG 2.x.
double _luminancia(Color c) {
  double lin(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contraste(Color a, Color b) {
  final double la = _luminancia(a);
  final double lb = _luminancia(b);
  final double claro = math.max(la, lb);
  final double oscuro = math.min(la, lb);
  return (claro + 0.05) / (oscuro + 0.05);
}

/// Claridad en OKLCH (0 negro, 1 blanco).
double _claridadOklch(Color c) {
  double lin(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final double r = lin(c.r), g = lin(c.g), b = lin(c.b);
  final double l = math.pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1 / 3).toDouble();
  final double m = math.pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1 / 3).toDouble();
  final double s = math.pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1 / 3).toDouble();
  return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
}

void main() {
  test('la banda de cada paleta oscura se despega del fondo (al menos 0,06 de claridad OKLCH)', () {
    for (final PaletaMiSan p in paletasMiSan) {
      final ColoresMiSan k = p.oscuro;
      final double banda = math.max(_claridadOklch(k.bandaDe), _claridadOklch(k.bandaA));
      expect(banda - _claridadOklch(k.superficie), greaterThanOrEqualTo(0.06),
          reason: '${p.nombre}: la banda no se despega del fondo');
    }
  });

  test('la función de contraste da los valores conocidos', () {
    expect(_contraste(const Color(0xFF000000), const Color(0xFFFFFFFF)), closeTo(21, 0.01));
    expect(_contraste(const Color(0xFF777777), const Color(0xFFFFFFFF)), closeTo(4.48, 0.02));
  });

  for (final PaletaMiSan p in paletasMiSan) {
    for (final Brightness b in Brightness.values) {
      if (b == Brightness.light && p.claro == null) continue;
      test('contraste de ${p.nombre} en ${b.name}', () {
        final ColoresMiSan k = p.colores(b);
        final List<(String, Color, Color, double)> pares = <(String, Color, Color, double)>[
          ('tinta/superficie', k.tinta, k.superficie, 4.5),
          ('tinta/tarjeta', k.tinta, k.tarjeta, 4.5),
          ('tintaSuave/superficie', k.tintaSuave, k.superficie, 4.5),
          ('tintaSuave/tarjeta', k.tintaSuave, k.tarjeta, 4.5),
          ('sobrePrimario/primario', k.sobrePrimario, k.primario, 4.5),
          ('sobrePrimarioClaro/primarioClaro', k.sobrePrimarioClaro, k.primarioClaro, 4.5),
          ('sobreSecundarioClaro/secundarioClaro', k.sobreSecundarioClaro, k.secundarioClaro, 4.5),
          ('error/errorFondo', k.error, k.errorFondo, 4.5),
          ('pendiente/pendienteFondo', k.pendiente, k.pendienteFondo, 4.5),
          ('sobreBanda/bandaDe', k.sobreBanda, k.bandaDe, 4.5),
          ('sobreBanda/bandaA', k.sobreBanda, k.bandaA, 4.5),
          ('sobreBandaSuave/bandaDe', k.sobreBandaSuave, k.bandaDe, 4.5),
          ('sobreBandaSuave/bandaA', k.sobreBandaSuave, k.bandaA, 4.5),
          ('primario (texto)/superficie', k.primario, k.superficie, 4.5),
          ('secundario (ícono)/superficie', k.secundario, k.superficie, 3.0),
          // 0.37.0: pantallas del teléfono por capas.
          ('tinta/elevado', k.tinta, k.elevado, 4.5),
          ('tintaSuave/elevado', k.tintaSuave, k.elevado, 4.5),
          ('enlace/superficie', k.enlace, k.superficie, 4.5),
          ('enlace/tarjeta', k.enlace, k.tarjeta, 4.5),
          ('sobreRelleno/relleno', k.sobreRelleno, k.relleno, 4.5),
          ('exito/exitoFondo', k.exito, k.exitoFondo, 4.5),
          ('sobreBanda/fichaDe', k.sobreBanda, k.fichaDe, 4.5),
          ('sobreBanda/fichaA', k.sobreBanda, k.fichaA, 4.5),
          ('sobreFichaSuave/fichaDe', k.sobreFichaSuave, k.fichaDe, 4.5),
          ('sobreFichaSuave/fichaA', k.sobreFichaSuave, k.fichaA, 4.5),
          ('fichaA (botón de la ficha)/sobreBanda', k.fichaA, k.sobreBanda, 4.5),
          ('sobrePrimarioClaro/primarioClaro (píldora de alerta)', k.sobrePrimarioClaro, k.primarioClaro, 4.5),
        ];
        for (final (String, Color, Color, double) par in pares) {
          expect(_contraste(par.$2, par.$3), greaterThanOrEqualTo(par.$4),
              reason: '${p.nombre} ${b.name}: ${par.$1}');
        }
      });
    }
  }

  test('Flamboyán oscuro va por capas: fondo, tarjeta, elevado y borde de la maqueta; rojo lleno y enlaces ámbar', () {
    final ColoresMiSan k = paletasMiSan.first.oscuro;
    expect(k.superficie, const Color(0xFF17100E));
    expect(k.tarjeta, const Color(0xFF221714));
    expect(k.elevado, const Color(0xFF2D1F1B));
    expect(k.borde, const Color(0xFF3A2A25));
    expect(k.tinta, const Color(0xFFF5ECE6));
    expect(k.tintaSuave, const Color(0xFFBBA79D));
    expect(k.relleno, const Color(0xFFC2452D));
    expect(k.enlace, const Color(0xFFF2B33D));
    // El rojo como texto sobre el fondo oscuro no llega a AA: por eso los enlaces van en ámbar.
    expect(_contraste(k.relleno, k.superficie), lessThan(4.5));
    // Cada capa es más clara que la de abajo.
    expect(_luminancia(k.tarjeta), greaterThan(_luminancia(k.superficie)));
    expect(_luminancia(k.elevado), greaterThan(_luminancia(k.tarjeta)));
  });

  test('son 7 paletas y «Ámbar de noche» es la única solo oscura', () {
    expect(paletasMiSan.length, 7);
    expect(paletasMiSan.first.id, 'flamboyan');
    expect(paletasMiSan.where((PaletaMiSan p) => p.soloOscuro).map((PaletaMiSan p) => p.id),
        <String>['ambarNoche']);
  });

  test('fuera de tema.dart no queda ningún color escrito a mano', () {
    final List<String> culpables = <String>[];
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart') || f.path.endsWith('tema.dart')) continue;
      final String texto = f.readAsStringSync();
      final String sinTransparentes = texto
          .replaceAll('Colors.transparent', '')
          .replaceAll('Color(0x00000000)', '');
      if (sinTransparentes.contains('Color(0xFF') ||
          sinTransparentes.contains('Paleta.') ||
          sinTransparentes.contains('Colors.') ||
          sinTransparentes.contains('Color.fromARGB') ||
          sinTransparentes.contains('Color.fromRGBO')) {
        culpables.add(f.path);
      }
    }
    expect(culpables, isEmpty);
  });
}
