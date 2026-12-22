import 'package:flutter/material.dart';

import 'iconos.dart';
import '../tema.dart';

/// Sección de filas sobre papel alto: radio 12, sin sombra, raya de 1 px entre filas.
class Grupo extends StatelessWidget {
  const Grupo({
    super.key,
    this.titulo,
    this.accion,
    required this.hijos,
    this.margen = const EdgeInsets.fromLTRB(16, 16, 16, 0),
    this.borde = false,
    this.sangria = 16,
  });

  final String? titulo;
  final Widget? accion;
  final List<Widget> hijos;
  final EdgeInsets margen;

  /// Contorno fino, para grupos que van sobre papel alto (hojas inferiores).
  final bool borde;

  /// Sangría de la raya entre filas (72 si las filas llevan cuadrito de ícono).
  final double sangria;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final List<Widget> filas = <Widget>[];
    for (int i = 0; i < hijos.length; i++) {
      final bool conRaya =
          i > 0 && hijos[i] is! SeparadorGrupo && hijos[i - 1] is! SeparadorGrupo;
      if (conRaya) filas.add(Divider(indent: sangria, endIndent: 0));
      filas.add(hijos[i]);
    }
    final Widget caja = Material(
      color: c.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: borde ? BorderSide(color: c.outlineVariant) : BorderSide.none,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: filas),
    );
    final Widget? cabeza = titulo == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  // Con nodo propio (container): si no, el lector lo funde con una única fila tocable del grupo.
                  child: Semantics(
                    header: true,
                    container: true,
                    child: Text(titulo!, style: t.textTheme.titleMedium),
                  ),
                ),
                if (accion != null) accion!,
              ],
            ),
          );
    return Padding(
      padding: margen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (cabeza != null) cabeza,
          caja,
        ],
      ),
    );
  }
}

/// Hijo de un Grupo que ya trae su propia raya: el Grupo no pone Divider a su lado.
class SeparadorGrupo extends StatelessWidget {
  const SeparadorGrupo({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Fila de un grupo. Alto mínimo 56; si tiene acción es tocable.
class Fila extends StatelessWidget {
  const Fila({
    super.key,
    this.inicio,
    required this.titulo,
    this.subtitulo,
    this.fin,
    this.alTocar,
    this.flecha = false,
    this.marca,
    this.pie,
    this.tituloFuerte = false,
    this.alinearArriba = false,
    this.tituloSuave = false,
    this.subtituloIcono,
    this.subtituloColor,
    this.subtituloAncho = false,
    this.etiquetaTitulo,
    this.estiloTitulo,
  });

  /// Otro estilo para el título (las líneas del resumen de «Nuevo san»); nulo, el de siempre.
  final TextStyle? estiloTitulo;

  /// 0.40.0: una etiqueta (por ejemplo «NUEVO») junto al título; pasa a otra línea si no cabe.
  final Widget? etiquetaTitulo;

  /// 0.39.2: con un valor a la derecha, el subtítulo va en su propia línea bajo el título y el valor, a todo el ancho, en vez de partirse al lado del valor (lo usa «Celular» en Perfil).
  final bool subtituloAncho;

  /// Ícono de línea antes del subtítulo (0.38.1: la marca de «Validado por WhatsApp»). No se lee: el texto basta.
  final IconData? subtituloIcono;

  /// Color del subtítulo (y de su ícono); nulo, el suave de siempre.
  final Color? subtituloColor;

  /// El título es un dato que falta (por ejemplo, «Sin nombre»): va en tinta suave.
  final bool tituloSuave;

  final Widget? inicio;
  final String titulo;
  final String? subtitulo;
  final Widget? fin;
  final VoidCallback? alTocar;
  final bool flecha;

  /// Palabra corta junto al título («Tú»).
  final String? marca;

  /// Widget bajo el subtítulo (por ejemplo, un estado).
  final Widget? pie;

  /// Título de tarjeta de san: 16/600, como «San de la oficina» en Inicio.
  final bool tituloFuerte;

  /// El ícono de inicio se alinea con el título (arriba) en vez de quedar a mitad del bloque.
  final bool alinearArriba;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final Widget? ini = inicio;
    final Widget? derecha = fin;
    final Widget? abajo = pie;
    final String? sub = subtitulo;
    final String? etiqueta = marca;

    final Widget tituloBase = etiqueta == null
        ? Text(titulo,
            style: estiloTitulo ??
                (tituloFuerte ? t.textTheme.titleMedium : t.textTheme.bodyLarge)!
                    .copyWith(color: tituloSuave ? context.col.tintaSuave : null))
        : Text.rich(
            TextSpan(
              text: titulo,
              style: t.textTheme.bodyLarge,
              children: <InlineSpan>[
                TextSpan(
                  text: '  $etiqueta',
                  style: t.textTheme.labelMedium!
                      .copyWith(color: c.secondary, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          );

    final Widget? sello = etiquetaTitulo;
    final Widget textoTitulo = sello == null
        ? tituloBase
        : Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[tituloBase, sello],
          );

    // Con la letra muy grande lo de la derecha no cabe junto al texto: pasa a un renglón de abajo.
    final bool letraGrande = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final bool aLaDerecha = derecha != null && !letraGrande;
    // 0.39.2: título y valor en la primera línea; el subtítulo debajo, a todo el ancho del bloque de texto.
    final bool subAncho = subtituloAncho && aLaDerecha && sub != null;
    final Widget contenido = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: alinearArriba ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: <Widget>[
            if (ini != null) ...<Widget>[ini, SizedBox(width: ini is CuadritoIcono ? 16 : 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (subAncho)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(child: textoTitulo),
                        const SizedBox(width: 8),
                        derecha,
                      ],
                    )
                  else
                    textoTitulo,
                  if (sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: subtituloIcono == null
                          ? Text(
                              sub,
                              style: t.textTheme.bodyMedium!.copyWith(color: subtituloColor ?? c.onSurfaceVariant),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(subtituloIcono, size: 16, color: subtituloColor ?? c.onSurfaceVariant),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    sub,
                                    style: t.textTheme.bodyMedium!
                                        .copyWith(color: subtituloColor ?? c.onSurfaceVariant),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  if (abajo != null)
                    Padding(padding: const EdgeInsets.only(top: 6), child: abajo),
                  if (derecha != null && letraGrande)
                    Padding(padding: const EdgeInsets.only(top: 6), child: derecha),
                ],
              ),
            ),
            if (aLaDerecha && !subAncho) ...<Widget>[const SizedBox(width: 8), derecha],
            if (flecha) ...<Widget>[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );

    if (alTocar == null) return contenido;
    return Semantics(button: true, child: InkWell(onTap: alTocar, child: contenido));
  }
}
