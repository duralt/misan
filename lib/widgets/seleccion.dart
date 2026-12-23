import 'package:flutter/material.dart';

import '../datos.dart' show anteriorCantidad, cantidadCorta, siguienteCantidad;

import '../ayudas.dart';
import '../idioma.dart';
import '../tema.dart';
import 'ayuda.dart';
import 'grupo.dart';
import 'iconos.dart';
import 'plus.dart';

/// Paso a paso − / + con el valor al centro.
class PasoContador extends StatelessWidget {
  const PasoContador({
    super.key,
    required this.valor,
    required this.minimo,
    required this.maximo,
    required this.alCambiar,
    this.escala = 1,
    this.tooltipMenos,
    this.tooltipMas,
  });

  /// Lo que dice el lector en «−» y «+» cuando hay varios contadores iguales (p. ej. «Quitar una cuota a Ana M.»).
  /// Sin ellos dicen «Menos» y «Más».
  final String? tooltipMenos;
  final String? tooltipMas;

  /// Con 2, el contador va ½ → 1 → 2 → 3… (nunca 1½) y muestra «½», «1», «2».
  final int escala;
  final int valor;
  final int minimo;
  final int maximo;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) {
    return BotonesContador(
      texto: cantidadCorta(valor, escala),
      escala: escala,
      tooltipMenos: tooltipMenos ?? (escala == 2 ? tr('Quitar medio número') : tr('Menos')),
      tooltipMas: tooltipMas ?? (escala == 2 ? tr('Agregar medio número') : tr('Más')),
      alMenos: anteriorCantidad(valor, escala) >= minimo && valor > minimo
          ? () => alCambiar(anteriorCantidad(valor, escala))
          : null,
      alMas: siguienteCantidad(valor, escala) <= maximo ? () => alCambiar(siguienteCantidad(valor, escala)) : null,
    );
  }
}

/// El dibujo del contador: «−» y «+» como botones redondos con fondo y el número al centro. Lo usa [PasoContador]
/// y quien decide por su cuenta qué hace cada botón (la cantidad de la invitación). Un botón sin acción va apagado.
class BotonesContador extends StatelessWidget {
  const BotonesContador({
    super.key,
    required this.texto,
    required this.tooltipMenos,
    required this.tooltipMas,
    required this.alMenos,
    required this.alMas,
    this.escala = 1,
    this.unidad,
  });

  /// Con la palabra que va debajo («números»), el contador sale grande y a lo ancho (maqueta 0.43.0): «−» a la
  /// izquierda, el número al centro y «+» a la derecha.
  final String? unidad;

  final String texto;
  final String tooltipMenos;
  final String tooltipMas;
  final VoidCallback? alMenos;
  final VoidCallback? alMas;

  /// Con 2 el número va más ancho («1½»).
  final int escala;

  @override
  Widget build(BuildContext context) {
    if (unidad != null) return _grande(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton.filledTonal(icon: const Icon(Icons.remove_rounded), tooltip: tooltipMenos, onPressed: alMenos),
        SizedBox(
          width: escala == 2 ? 40 : 32,
          child: Text(
            texto,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(fontSize: 20),
          ),
        ),
        IconButton.filledTonal(icon: const Icon(Icons.add_rounded), tooltip: tooltipMas, onPressed: alMas),
      ],
    );
  }

  Widget _grande(BuildContext context) {
    final ColoresMiSan k = context.col;
    Widget boton(IconData icono, String nombre, VoidCallback? alTocar) => IconButton.filledTonal(
          icon: Icon(icono),
          iconSize: 28,
          style: IconButton.styleFrom(fixedSize: const Size(52, 52)),
          tooltip: nombre,
          onPressed: alTocar,
        );
    return Row(
      children: <Widget>[
        boton(Icons.remove_rounded, tooltipMenos, alMenos),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: MergeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(texto, style: estiloTitulo(40, altura: 1.1, color: k.tinta)),
                  Text(unidad!, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
                ],
              ),
            ),
          ),
        ),
        boton(Icons.add_rounded, tooltipMas, alMas),
      ],
    );
  }
}

/// Opción de selección única con un círculo propio (sin Radio).
class OpcionSeleccion extends StatelessWidget {
  const OpcionSeleccion({
    super.key,
    required this.icono,
    required this.titulo,
    this.detalle,
    required this.elegida,
    required this.alTocar,
    this.plus = false,
    this.habilitada = true,
    this.ayuda,
  });

  final IconoMiSan icono;
  final String titulo;
  final String? detalle;
  final bool elegida;
  final VoidCallback alTocar;

  /// Apagada: no se puede elegir (sale atenuada y sin tocar).
  final bool habilitada;

  /// El «?» que explica esta opción, pegado a su fila y fuera de la selección.
  final TextoAyuda? ayuda;

  /// Con la etiqueta «Plus» junto al círculo (funciones de MiSan Plus).
  final bool plus;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final TextoAyuda? explica = ayuda;
    final Widget opcion = MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: elegida,
        enabled: habilitada,
        child: Opacity(
          opacity: habilitada ? 1 : 0.5,
          child: Fila(
          inicio: CuadritoIcono(icono),
          titulo: titulo,
          subtitulo: detalle,
          alTocar: habilitada ? alTocar : null,
          fin: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (plus) ...<Widget>[const EtiquetaPlus(), const SizedBox(width: 12)],
              ExcludeSemantics(
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: elegida ? c.primary : c.outline, width: elegida ? 2 : 1.5),
                  ),
                  child: elegida
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
    if (explica == null) return opcion;
    return Row(
      children: <Widget>[
        Expanded(child: opcion),
        BotonAyuda(explica),
        const SizedBox(width: 4),
      ],
    );
  }
}
