/// Elegir el idioma (0.45.0): la pastilla de los pasos de entrada y la hoja «Idioma».
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../idioma.dart';
import '../real/idioma_cuenta.dart';
import '../tema.dart';
import 'grupo.dart';
import 'iconos.dart';

/// «Idioma» en cada idioma, para leerlo aunque la app esté en uno que no se entiende. No se traducen.
const Map<Idioma, String> _palabraIdioma = <Idioma, String>{
  Idioma.es: 'Idioma',
  Idioma.en: 'Language',
  Idioma.fr: 'Langue',
};

/// La pastilla con el idioma en uso; al tocarla abre la hoja. [sobreMarca]: sobre el fondo rojo de la entrada
/// (clara y translúcida); si no, sobre el papel de la app.
class PastillaIdioma extends StatelessWidget {
  const PastillaIdioma({super.key, this.sobreMarca = true});

  final bool sobreMarca;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final Color tinta = sobreMarca ? entrarCrema : t.colorScheme.onSurface;
    return ValueListenableBuilder<Idioma>(
      valueListenable: idiomaEnUso,
      builder: (BuildContext context, Idioma idioma, Widget? _) {
        const BorderRadius forma = BorderRadius.all(Radius.circular(22));
        return Semantics(
          button: true,
          container: true,
          label: '${tr('Idioma')}: ${idioma.nombre}',
          excludeSemantics: true,
          onTap: () => mostrarHojaIdioma(context),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: forma,
              onTap: () => mostrarHojaIdioma(context),
              // 44 de alto para el dedo; la pastilla que se ve mide 40.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
                    decoration: BoxDecoration(
                      color: sobreMarca ? entrarCrema.withValues(alpha: 0.12) : t.colorScheme.surfaceContainerLow,
                      borderRadius: forma,
                      border: Border.all(
                          color: sobreMarca ? entrarCrema.withValues(alpha: 0.45) : t.colorScheme.outline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconoMS(IconoMiSan.mundo, tam: 18, color: tinta),
                        const SizedBox(width: 7),
                        Text(idioma.nombre,
                            style: t.textTheme.bodyMedium!
                                .copyWith(fontSize: 14.5, fontWeight: FontWeight.w500, color: tinta)),
                        const SizedBox(width: 5),
                        Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: tinta),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// La fila «Idioma» de Perfil, con el idioma actual a la derecha.
class FilaIdioma extends StatelessWidget {
  const FilaIdioma({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ValueListenableBuilder<Idioma>(
      valueListenable: idiomaEnUso,
      builder: (BuildContext context, Idioma idioma, Widget? _) => Fila(
        inicio: const CuadritoIcono(IconoMiSan.mundo),
        titulo: tr('Idioma'),
        fin: Text(idioma.nombre,
            style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
        flecha: true,
        alTocar: () => mostrarHojaIdioma(context, conNota: false),
      ),
    );
  }
}

/// La hoja «Idioma» con los tres, cada uno en su idioma. [conNota]: dice que se puede cambiar después en Perfil.
Future<void> mostrarHojaIdioma(BuildContext context, {bool conNota = true}) async {
  final Idioma? elegido = await showModalBottomSheet<Idioma>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext _) => _HojaIdioma(conNota: conNota),
  );
  if (elegido == null) return;
  // Primero se cierra la hoja: al cambiar de idioma la app se vuelve a crear entera.
  await cambiarIdioma(elegido);
  if (idiomaEnUso.value != elegido) {
    // Su catálogo no cargó (por ejemplo, sin conexión): todo sigue como estaba.
    if (context.mounted) avisar(context, tr('No se pudo cargar ese idioma. Inténtalo otra vez.'));
    return;
  }
  unawaited(contarIdiomaALaCuenta());
}

class _HojaIdioma extends StatelessWidget {
  const _HojaIdioma({required this.conNota});

  final bool conNota;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final Idioma actual = idiomaEnUso.value;
    final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Semantics(header: true, child: Text(tr('Idioma'), style: estiloTitulo(24, color: c.onSurface))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
              child: Text(
                  <String>[
                    for (final Idioma i in Idioma.values)
                      if (i != actual) _palabraIdioma[i]!,
                  ].join(' · '),
                  style: suave),
            ),
            for (final Idioma i in Idioma.values)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  button: true,
                  selected: i == actual,
                  child: Material(
                    color: i == actual ? c.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(i),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 60),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  i.nombre,
                                  style: t.textTheme.bodyLarge!.copyWith(
                                    fontWeight: i == actual ? FontWeight.w600 : FontWeight.w500,
                                    color: i == actual ? c.onPrimaryContainer : c.onSurface,
                                  ),
                                ),
                              ),
                              if (i == actual) Icon(Icons.check_rounded, color: c.primary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (conNota)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
                child: Text(tr('Lo puedes cambiar cuando quieras en Perfil.'), style: suave),
              ),
          ],
        ),
      ),
    );
  }
}
