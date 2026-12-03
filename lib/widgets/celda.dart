import 'package:flutter/material.dart';
import '../tema.dart';

class IconoCirculo extends StatelessWidget {
  const IconoCirculo({super.key, required this.icono, this.tam = 40});

  final IconData icono;
  final double tam;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tam,
      height: tam,
      decoration: const BoxDecoration(color: Paleta.neutroFondo, shape: BoxShape.circle),
      child: Icon(icono, size: 20, color: Paleta.neutroTexto),
    );
  }
}

/// Grupo de celdas estilo iOS: radio 16, separador fino con sangría.
class GrupoCeldas extends StatelessWidget {
  const GrupoCeldas({super.key, required this.celdas, this.sangria = 64});

  final List<Widget> celdas;
  final double sangria;

  @override
  Widget build(BuildContext context) {
    final List<Widget> hijos = <Widget>[];
    for (int i = 0; i < celdas.length; i++) {
      if (i > 0) {
        hijos.add(Container(margin: EdgeInsets.only(left: sangria), height: 1, color: Paleta.separador));
      }
      hijos.add(celdas[i]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Material(
        color: Paleta.superficie,
        child: Column(children: hijos),
      ),
    );
  }
}

class Celda extends StatelessWidget {
  const Celda({
    super.key,
    this.leading,
    required this.titulo,
    this.subtitulo,
    this.colorSubtitulo = Paleta.secundario,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.resaltada = false,
  });

  final Widget? leading;
  final String titulo;
  final String? subtitulo;
  final Color colorSubtitulo;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final bool resaltada;

  @override
  Widget build(BuildContext context) {
    final Widget fila = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: <Widget>[
            if (leading != null) ...<Widget>[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(titulo, style: Estilos.texto),
                  if (subtitulo != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitulo!, style: Estilos.secundario.copyWith(color: colorSubtitulo)),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[const SizedBox(width: 8), trailing!],
            if (chevron) ...<Widget>[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, size: 24, color: Paleta.secundario),
            ],
          ],
        ),
      ),
    );
    final Widget cuerpo = resaltada
        ? Container(
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: Paleta.exitoFondo,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Paleta.esmeralda, width: 1.5),
            ),
            child: fila,
          )
        : fila;
    return InkWell(onTap: onTap, child: cuerpo);
  }
}
