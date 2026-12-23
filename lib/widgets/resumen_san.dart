import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../servidor/modo.dart';
import 'cargando.dart';
import '../tema.dart';
import 'ronda.dart';
import 'grupo.dart';
import 'tarjeta_san.dart' show esSanClasico, textoGenteDelSan;

const EdgeInsets _margenPorDefecto = EdgeInsets.fromLTRB(16, 16, 16, 0);

/// Resumen de un san «por números» en la pestaña Sanes y en Inicio: quién lo administra («Lo administras»), la gente,
/// quién cobra la próxima fecha y la ronda.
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
    // Un san que se está armando todavía no tiene fechas. En el modo real, la próxima es la de la ronda (F3).
    final int prox = modoReal ? indiceDeLaProxima(san) : san.proximaFecha;
    final bool sinFechas = san.fechasCobro.isEmpty || prox < 0 || san.cobros.length <= prox;
    final DateTime? f = sinFechas ? null : san.fechasCobro[prox];
    final int quienesN = sinFechas ? 0 : san.cobros[prox].length;
    final String quienes = sinFechas
        ? ''
        : <String>[
            for (final Cobro x in san.cobros[prox]) x.miembro.corto,
          ].join(tr(' y '));
    final String rol = puedeOrganizar(san) ? tr('administras') : tr('participas');
    // F14: un san clásico (un turno cada quien) dice «la cuota», no «el número».
    final String precio = modoReal && esSanClasico(san) ? tr('{dinero} la cuota', {'dinero': san.dinero(san.valorNumero)}) : tr('{dinero} el número', {'dinero': san.dinero(san.valorNumero)});
    final String linea = f == null
        ? (prox < 0 && san.fechasCobro.isNotEmpty ? tr('{precio} · ya pasaron todas las fechas', {'precio': precio}) : tr('{precio} · todavía sin fechas', {'precio': precio}))
        : (quienes.isEmpty
            ? tr('{precio} · próxima fecha {fechaCorta}', {'precio': precio, 'fechaCorta': fechaCorta(f)})
            : tr('{precio} · próxima fecha {fechaCorta} · {v1} {quienes}', {'precio': precio, 'fechaCorta': fechaCorta(f), 'v1': quienesN == 1 ? tr('cobra') : tr('cobran'), 'quienes': quienes}));
    // F52/F53: «Lo administras» o «Participas» (sin «Por números»), y el estado solo si pide algo (no «en marcha»).
    final bool conEstado = estadoTexto != null && estadoTexto!.isNotEmpty && estadoTexto != tr('en marcha');
    final String lineaRol = modoReal
        ? <String>[puedeOrganizar(san) ? tr('Lo administras') : tr('Participas'), if (conEstado) estadoTexto!].join(' · ')
        : <String>[
            san.porNumeros ? tr('Por números · {rol}', {'rol': rol}) : (puedeOrganizar(san) ? tr('Administras') : tr('Participas')),
            if (estadoTexto != null && estadoTexto!.isNotEmpty) estadoTexto!,
          ].join(' · ');
    final String? gente = modoReal ? textoGenteDelSan(san) : null;
    final Widget detalle = Padding(
      padding: EdgeInsets.fromLTRB(16, escritorio ? 12 : 0, 16, 16),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (gente != null) Text(gente, style: t.textTheme.bodyMedium),
            Text(
              linea,
              textAlign: TextAlign.start,
              style: t.textTheme.bodyMedium,
            ),
            // La firma «la ronda» en cada tarjeta de san (modo real: un puesto por fecha de cobro).
            if (modoReal && san.fechasCobro.isNotEmpty && san.cobros.isNotEmpty)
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
          subtitulo: modoReal ? lineaRol : null,
          fin: modoReal
              ? null
              : Text(
                  tr('Por números · {rol}', {'rol': rol}),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
          flecha: true,
          alTocar: () => modoReal
              ? Navigator.of(context).pushNamed(rutaDeSan(san))
              : abrirConEspera(context, '/san/contabilidad',
              mensaje: tr('Armando quién le paga a quién…'),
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
                  if (gente != null) Text(gente, style: t.textTheme.bodyMedium),
                  Text(
                    linea,
                    textAlign: TextAlign.start,
                    style: t.textTheme.bodyMedium,
                  ),
                  // La firma «la ronda» en cada tarjeta de san (modo real: un puesto por fecha de cobro).
                  if (modoReal && san.fechasCobro.isNotEmpty && san.cobros.isNotEmpty)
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
                tr('Se rifa · {v1}', {'v1': puedeOrganizar(san) ? tr('administras') : tr('participas')}),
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
                        ? tr('Ya cobraron todos')
                        : tr('Faltan {faltan} por cobrar · próxima entrega {fechaCorta}', {'faltan': faltan, 'fechaCorta': fechaCorta(f)}),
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
