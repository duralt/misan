import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../idioma.dart';
import '../tema.dart';
import 'grupo.dart' show SeparadorGrupo;

// Piezas compartidas de las pantallas del teléfono (0.37.0, docs/maquetas/pantallas): cabecera de pestaña sobre el
// papel, tarjeta, etiqueta de sección, píldora de estado y los botones lleno y de contorno. Todo toma sus colores de
// `context.col`.

/// Cifras tabulares: montos y fechas no bailan al cambiar.
const List<FontFeature> cifrasTabulares = <FontFeature>[FontFeature.tabularFigures()];

/// Radio de las tarjetas del teléfono.
const double radioTarjeta = 18;

/// Botón lleno de las pantallas del teléfono: rojo en claro y en oscuro, con texto claro encima.
ButtonStyle estiloRelleno(BuildContext context, {double alto = 48, double radio = 12}) {
  final ColoresMiSan k = context.col;
  return FilledButton.styleFrom(
    backgroundColor: k.relleno,
    foregroundColor: k.sobreRelleno,
    minimumSize: Size(64, alto),
    padding: const EdgeInsets.symmetric(horizontal: 18),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
    textStyle: const TextStyle(fontFamily: familiaLetra, fontSize: 15, fontWeight: FontWeight.w600),
  );
}

/// Botón de contorno de las pantallas del teléfono: borde fino del papel y texto en tinta.
ButtonStyle estiloContorno(BuildContext context, {double alto = 48, double radio = 12}) {
  final ColoresMiSan k = context.col;
  return OutlinedButton.styleFrom(
    foregroundColor: k.tinta,
    minimumSize: Size(48, alto),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    side: BorderSide(color: k.borde, width: 1.5),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
    textStyle: const TextStyle(fontFamily: familiaLetra, fontSize: 14, fontWeight: FontWeight.w600),
  );
}

/// Enlace de acción («Nuevo san», «Copiar»): en el color de enlace (ámbar en oscuro, para llegar a AA).
ButtonStyle estiloEnlace(BuildContext context) {
  final ColoresMiSan k = context.col;
  return TextButton.styleFrom(
    foregroundColor: k.enlace,
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    textStyle: const TextStyle(fontFamily: familiaLetra, fontSize: 14, fontWeight: FontWeight.w600),
  );
}

/// Íconos de la barra de estado sobre el papel: oscuros en claro, claros en oscuro.
SystemUiOverlayStyle iconosSobrePapel(Brightness modo) => SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness: modo == Brightness.dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: modo,
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarIconBrightness: modo == Brightness.dark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );

/// Cabecera de una pestaña sobre el papel (sin banda): título en Fraunces 27 y una línea de apoyo. Con [saludo],
/// «Hola,» pequeño arriba y [titulo] (el nombre) grande; el lector lo dice de una vez: «Hola, Ana».
class CabeceraPestana extends StatelessWidget {
  const CabeceraPestana({
    super.key,
    required this.titulo,
    this.linea,
    this.saludo = false,
    this.accion,
    this.marca,
  });

  /// Lo de la izquierda del saludo (la marca de MiSan en Inicio): decorativo, sin nodo para el lector.
  final Widget? marca;

  final String titulo;
  final String? linea;
  final bool saludo;

  /// Lo de la derecha (la campana de avisos en Inicio).
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final double arriba = MediaQuery.paddingOf(context).top;
    final TextStyle apoyo =
        TextStyle(fontFamily: familiaLetra, fontSize: 13.5, height: 1.3, color: k.tintaSuave);
    final Widget textos = saludo
        ? Semantics(
            header: true,
            label: tr('Hola, {titulo}', {'titulo': titulo}),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(tr('Hola,'), style: apoyo),
                Text(titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: estiloTitulo(27, altura: 1.15, color: k.tinta)),
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(titulo, style: estiloTitulo(27, altura: 1.15, color: k.tinta)),
              ),
              if (linea != null && linea!.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 3), child: Text(linea!, style: apoyo)),
            ],
          );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: iconosSobrePapel(Theme.of(context).brightness),
      child: ColoredBox(
        color: k.superficie,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, arriba + 14, 16, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (marca != null) ...<Widget>[ExcludeSemantics(child: marca!), const SizedBox(width: 12)],
              Expanded(child: textos),
              if (accion != null) ...<Widget>[const SizedBox(width: 12), accion!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Cuadro de 48 px con borde fino, para una acción de la cabecera (la campana).
class CuadroAccion extends StatelessWidget {
  const CuadroAccion({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Material(
      color: k.tarjeta,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: k.borde),
      ),
      child: child,
    );
  }
}

/// Tarjeta del teléfono: fondo de tarjeta, borde de 1 px y radio 18. Con varios [hijos], una raya fina entre ellos
/// (salvo junto a un [SeparadorGrupo], que trae la suya).
class Tarjeta extends StatelessWidget {
  const Tarjeta({
    super.key,
    required this.hijos,
    this.margen = const EdgeInsets.symmetric(horizontal: 16),
    this.relleno = EdgeInsets.zero,
    this.colorBorde,
    this.grosorBorde = 1,
  });

  final List<Widget> hijos;
  final EdgeInsets margen;
  final EdgeInsets relleno;

  /// Borde de otro color (la cuota «para ahora» va con borde ámbar).
  final Color? colorBorde;
  final double grosorBorde;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final List<Widget> filas = <Widget>[];
    for (int i = 0; i < hijos.length; i++) {
      if (i > 0 && hijos[i] is! SeparadorGrupo && hijos[i - 1] is! SeparadorGrupo) {
        filas.add(Divider(height: 1, thickness: 1, color: k.borde));
      }
      filas.add(hijos[i]);
    }
    return Padding(
      padding: margen,
      child: Material(
        color: k.tarjeta,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radioTarjeta),
          side: BorderSide(color: colorBorde ?? k.borde, width: grosorBorde),
        ),
        child: Padding(
          padding: relleno,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: filas,
          ),
        ),
      ),
    );
  }
}

/// Etiqueta de sección fuera de la tarjeta: mayúsculas pequeñas (11.5, espaciado .09em) en tinta suave. El lector
/// la dice como encabezado y con su forma normal («Tus sanes»).
class EtiquetaSeccion extends StatelessWidget {
  const EtiquetaSeccion(
    this.texto, {
    super.key,
    this.accion,
    this.derecha,
    this.margen = const EdgeInsets.fromLTRB(20, 18, 16, 8),
  });

  final String texto;

  /// Una acción a la derecha («Nuevo san»).
  final Widget? accion;

  /// Un texto de apoyo a la derecha («La 1 es hoy, jueves 17 dic»).
  final String? derecha;
  final EdgeInsets margen;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Padding(
      padding: margen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              container: true,
              label: texto,
              excludeSemantics: true,
              child: Text(
                texto.toUpperCase(),
                style: TextStyle(
                  fontFamily: familiaLetra,
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.0,
                  color: k.tintaSuave,
                ),
              ),
            ),
          ),
          if (derecha != null)
            Flexible(
              child: Text(
                derecha!,
                textAlign: TextAlign.end,
                style: TextStyle(fontFamily: familiaLetra, fontSize: 12.5, height: 1.3, color: k.tintaSuave),
              ),
            ),
          if (accion != null) accion!,
        ],
      ),
    );
  }
}

/// El tono de una [PildoraEstado].
enum TonoPildora { exito, pendiente, alerta, neutro }

/// Píldora de estado («Armándose», «Terminado», «Cobras RD\$…»): fondo tenue y texto del mismo tono. F52 (0.41.0): la
/// misma en el teléfono y en la computadora, y solo donde el estado pide algo: «En marcha» no lleva píldora.
class PildoraEstado extends StatelessWidget {
  const PildoraEstado(this.texto, {super.key, this.tono = TonoPildora.neutro});

  final String texto;
  final TonoPildora tono;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final (Color fondo, Color letra) = switch (tono) {
      TonoPildora.exito => (k.exitoFondo, k.exito),
      TonoPildora.pendiente => (k.secundarioClaro, k.sobreSecundarioClaro),
      TonoPildora.alerta => (k.primarioClaro, k.sobrePrimarioClaro),
      TonoPildora.neutro => (k.elevado, k.tintaSuave),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Text(
        texto,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: 12,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: letra,
          fontFeatures: cifrasTabulares,
        ),
      ),
    );
  }
}

/// Cuadrito con una cifra (cuántos pagos por confirmar, cuántas invitaciones): 40 px, radio 11. [destacado] lo
/// pinta en ámbar.
class CuadritoCifra extends StatelessWidget {
  const CuadritoCifra(this.cifra, {super.key, this.destacado = false});

  final int cifra;
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: destacado ? k.secundarioClaro : k.elevado,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          '$cifra',
          style: TextStyle(
            fontFamily: familiaLetra,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: destacado ? k.sobreSecundarioClaro : k.tintaSuave,
            fontFeatures: cifrasTabulares,
          ),
        ),
      ),
    );
  }
}

/// Dato pequeño en una píldora elevada: «**RD\$1,000** el número». [fuerte] va en tinta y semibold.
class DatoPildora extends StatelessWidget {
  const DatoPildora({super.key, required this.fuerte, this.resto = ''});

  final String fuerte;
  final String resto;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: k.elevado, borderRadius: BorderRadius.circular(999)),
      child: Text.rich(
        TextSpan(
          text: fuerte,
          style: TextStyle(fontWeight: FontWeight.w600, color: k.tinta, fontFeatures: cifrasTabulares),
          children: <InlineSpan>[
            if (resto.isNotEmpty) TextSpan(text: resto, style: TextStyle(fontWeight: FontWeight.w500, color: k.tintaSuave)),
          ],
        ),
        style: const TextStyle(fontFamily: familiaLetra, fontSize: 12.5, height: 1.3),
      ),
    );
  }
}
