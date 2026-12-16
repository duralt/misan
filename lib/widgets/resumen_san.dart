import 'package:flutter/material.dart';

import '../datos.dart';
import '../real/personas_san.dart';
import '../servidor/modo.dart';
import 'cargando.dart';
import '../tema.dart';
import 'ronda.dart';
import 'grupo.dart';

const EdgeInsets _margenPorDefecto = EdgeInsets.fromLTRB(16, 16, 16, 0);

/// Resumen de un san «por números» en la pestaña Sanes y en Inicio: etiqueta «Por números ·
/// administras» y quién cobra la próxima fecha.
class ResumenSanNumeros extends StatelessWidget {
  const ResumenSanNumeros({
    super.key,
    this.margen = _margenPorDefecto,
    this.san,
    this.estadoTexto,
    this.escritorio = false,
  });

  /// En computadora (rejilla de Inicio): el nombre en la letra de títulos, la línea del rol en pequeño y una raya
  /// fina entre la cabecera y el detalle.
  final bool escritorio;

  final EdgeInsets margen;

  /// En el modo real, el estado del san en minúscula («se está armando», «en marcha»): va en la misma línea del rol.
  final String? estadoTexto;

  /// El san que resume; sin él, el San de Contabilidad.
  final San? san;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = this.san ?? contabilidad;
    // Un san que se está armando todavía no tiene fechas.
    final bool sinFechas = san.fechasCobro.isEmpty || san.cobros.length <= san.proximaFecha;
    final DateTime? f = sinFechas ? null : san.fechasCobro[san.proximaFecha];
    final int quienesN = sinFechas ? 0 : san.cobros[san.proximaFecha].length;
    final String quienes = sinFechas
        ? ''
        : <String>[
            for (final Cobro x in san.cobros[san.proximaFecha]) x.miembro.corto,
          ].join(' y ');
    final String rol = puedeOrganizar(san) ? 'administras' : 'participas';
    final String linea = f == null
        ? '${rd(san.valorNumero)} el número · todavía sin fechas'
        : (quienes.isEmpty
            ? '${rd(san.valorNumero)} el número · próxima fecha ${fechaCorta(f)}'
            : '${rd(san.valorNumero)} el número · próxima fecha ${fechaCorta(f)} · ${quienesN == 1 ? 'cobra' : 'cobran'} $quienes');
    final String lineaRol = <String>[
      san.porNumeros ? 'Por números · $rol' : (puedeOrganizar(san) ? 'Administras' : 'Participas'),
      if (estadoTexto != null && estadoTexto!.isNotEmpty) estadoTexto!,
    ].join(' · ');
    final Widget detalle = Padding(
      padding: EdgeInsets.fromLTRB(16, escritorio ? 12 : 0, 16, 16),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (modoReal && textoPersonasDelSan(san) != null)
              Text(textoPersonasDelSan(san)!, style: t.textTheme.bodyMedium),
            Text(
              linea,
              textAlign: TextAlign.start,
              style: t.textTheme.bodyMedium,
            ),
            // La firma «la ronda» en cada tarjeta de san (modo real: un puesto por fecha de cobro).
            if (modoReal && !sinFechas && san.cobros.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Ronda.deFechas(san: san),
              ),
          ],
        ),
      ),
    );
    if (escritorio) {
      return Grupo(
        margen: margen,
        borde: true,
        hijos: <Widget>[
          Semantics(
            button: true,
            child: InkWell(
              onTap: () => Navigator.of(context).pushNamed(rutaDeSan(san)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(san.nombre, style: estiloTitulo(24, altura: 1.2, color: c.onSurface)),
                          const SizedBox(height: 4),
                          Text(lineaRol,
                              style: t.textTheme.bodyMedium!
                                  .copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: c.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
          // Sin SeparadorGrupo: el grupo pone la raya fina entre la cabecera y el detalle.
          detalle,
        ],
      );
    }
    return Grupo(
      margen: margen,
      hijos: <Widget>[
        Fila(
          titulo: san.nombre,
          tituloFuerte: true,
          // En el modo real la etiqueta va debajo del nombre: los nombres reales pueden ser largos.
          subtitulo: modoReal
              ? <String>[
                  san.porNumeros ? 'Por números · $rol' : (puedeOrganizar(san) ? 'Administras' : 'Participas'),
                  if (estadoTexto != null && estadoTexto!.isNotEmpty) estadoTexto!,
                ].join(' · ')
              : null,
          fin: modoReal
              ? null
              : Text(
                  'Por números · $rol',
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
          flecha: true,
          alTocar: () => modoReal
              ? Navigator.of(context).pushNamed(rutaDeSan(san))
              : abrirConEspera(context, '/san/contabilidad',
              mensaje: 'Armando quién le paga a quién…',
              duracion: const Duration(milliseconds: 900),
              soloLaPrimeraVez: true),
        ),
        SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (modoReal && textoPersonasDelSan(san) != null)
                    Text(textoPersonasDelSan(san)!, style: t.textTheme.bodyMedium),
                  Text(
                    linea,
                    textAlign: TextAlign.start,
                    style: t.textTheme.bodyMedium,
                  ),
                  // La firma «la ronda» en cada tarjeta de san (modo real: un puesto por fecha de cobro).
                  if (modoReal && !sinFechas && san.cobros.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Ronda.deFechas(san: san),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Resumen del san que se rifa en cada entrega: cuántos faltan por cobrar y cuándo es la
/// próxima rifa.
class ResumenSanBarrio extends StatelessWidget {
  const ResumenSanBarrio({super.key, this.margen = _margenPorDefecto, this.san});

  final EdgeInsets margen;

  /// El san que resume; sin él, el San del barrio.
  final San? san;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = this.san ?? barrio;
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final DateTime? f = estado.proximaEntrega(san);
        final int faltan = estado.bolsaDe(san).length;
        return Grupo(
          margen: margen,
          hijos: <Widget>[
            Fila(
              titulo: san.nombre,
              tituloFuerte: true,
              fin: Text(
                'Se rifa · ${puedeOrganizar(san) ? 'administras' : 'participas'}',
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              ),
              flecha: true,
              alTocar: () => Navigator.of(context).pushNamed('/san/barrio'),
            ),
            SeparadorGrupo(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    f == null
                        ? 'Ya cobraron todos'
                        : 'Faltan $faltan por cobrar · próxima entrega ${fechaCorta(f)}',
                    textAlign: TextAlign.start,
                    style: t.textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
