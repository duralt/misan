import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'barra.dart';
import 'boton_volver.dart';

/// Pasos de la barra de progreso del registro.
const int pasosRegistro = 6;

/// Barra fina de 6 tramos, «Paso n de 6» y el título del paso.
class CabezaRegistro extends StatelessWidget {
  const CabezaRegistro({
    super.key,
    required this.paso,
    required this.titulo,
    this.etiqueta,
    this.detalle,
    this.total = pasosRegistro,
    this.progreso = true,
    this.espacioAbajo = 24,
    this.grande = false,
  });

  /// Título más grande (~32 px) para las pantallas de elegir del inicio de «Nuevo san». Por omisión, el de siempre.
  final bool grande;

  /// Lo que se deja entre el título (con su línea) y el contenido; las preguntas de «Nuevo san» y «Pasar tu san»
  /// lo acercan para que el título quede con lo suyo.
  final double espacioAbajo;

  /// Falso quita la barra y «Paso n de 6» (la entrada con cuenta no tiene pasos contados).
  final bool progreso;

  /// Tramos de la barra.
  final int total;

  /// De 1 a total: cuántos tramos van llenos.
  final int paso;
  final String titulo;

  /// Texto bajo la barra; por omisión «Paso n de 6».
  final String? etiqueta;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String texto = etiqueta ?? tr('Paso {paso} de {total}', {'paso': paso, 'total': total});
    final SanNuevo? entrando = estado.registro.entrandoA;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (entrando != null)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tr('Entrando a {nombre}', {'nombre': entrando.nombre}),
              style: t.textTheme.bodyMedium!.copyWith(
                color: c.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (progreso) ...<Widget>[
          // La barra no se lee: el texto de abajo ya dice «Paso n de 6» (una sola vez).
          ExcludeSemantics(
            child: Row(
                children: <Widget>[
                  for (int i = 1; i <= total; i++)
                    Expanded(
                      child: Container(
                        height: 4,
                        margin: EdgeInsets.only(right: i == total ? 0 : 4),
                        decoration: BoxDecoration(
                          color: i <= paso ? c.secondary : c.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(texto, style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 16),
        ],
        // Sin barra pero con rótulo («Pregunta 2»): solo el rótulo.
        if (!progreso && etiqueta != null) ...<Widget>[
          Text(etiqueta!, style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 16),
        ],
        Semantics(header: true, child: Text(titulo,
                style: grande ? t.textTheme.titleLarge!.copyWith(fontSize: 32, height: 1.12) : t.textTheme.titleLarge)),
        if (detalle != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(detalle!, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
        ],
        SizedBox(height: espacioAbajo),
      ],
    );
  }
}

/// Pantalla de un paso del registro: fondo papel, cabeza con progreso,
/// y botón principal de ancho completo abajo (apagado hasta que el paso esté bien).
class PasoRegistro extends StatelessWidget {
  const PasoRegistro({
    super.key,
    required this.paso,
    required this.titulo,
    required this.hijos,
    required this.boton,
    required this.alBoton,
    this.etiqueta,
    this.detalle,
    this.progreso = true,
    this.total = pasosRegistro,
    this.conVolver = true,
    this.ocupado = false,
    this.grande = false,
    this.acciones,
  });

  /// Lo que va arriba a la derecha (el idioma en «Tus datos»).
  final List<Widget>? acciones;

  /// Título grande (~32 px), como en «Nuevo san».
  final bool grande;

  /// Falso quita la flecha de volver (la primera pantalla del modo real no tiene a dónde volver).
  final bool conVolver;

  /// Mientras espera al servidor: el botón se apaga y muestra la rueda junto a su texto.
  final bool ocupado;

  /// Tramos de la barra (5 si entró con Google o Apple).
  final int total;
  final bool progreso;
  final int paso;
  final String titulo;
  final List<Widget> hijos;
  /// Nulo: sin botón abajo (el paso se resuelve con sus propias opciones).
  final String? boton;

  /// Nulo apaga el botón.
  final VoidCallback? alBoton;
  final String? etiqueta;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: conVolver ? BotonVolver('/bienvenida') : null,
        automaticallyImplyLeading: false,
        actions: acciones,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          CabezaRegistro(
              paso: paso,
              titulo: titulo,
              etiqueta: etiqueta,
              detalle: detalle,
              progreso: progreso,
              grande: grande,
              total: total),
          ...hijos,
        ],
      ),
      bottomNavigationBar: boton == null
          ? null
          : BarraInferior(
              hijos: <Widget>[
                Expanded(
                  child: FilledButton(
                    onPressed: ocupado ? null : alBoton,
                    child: ocupado
                        ? Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                            SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando'))),
                            const SizedBox(width: 12),
                            Flexible(child: Text(boton!, textAlign: TextAlign.center)),
                          ])
                        : Text(boton!, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Mensaje de error con ícono (un error nunca va solo en color).
class ErrorConIcono extends StatelessWidget {
  const ErrorConIcono(this.texto, {super.key, this.color});

  final String texto;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color color = this.color ?? context.col.error;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline_rounded, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                texto,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: color, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Como [campo], pero con el contorno en rojo cuando [error] es verdadero
/// (el texto del error va aparte, con [ErrorConIcono]).
InputDecoration campoRegistro(BuildContext context, String etiqueta,
    {bool error = false, String? ayuda}) {
  final InputDecoration base = campo(etiqueta);
  if (!error) return base.copyWith(hintText: ayuda);
  OutlineInputBorder borde(double grosor) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.col.error, width: grosor),
      );
  return base.copyWith(
    hintText: ayuda,
    enabledBorder: borde(1),
    focusedBorder: borde(2),
  );
}
