import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/grupo.dart';

/// Hoja «Solicitud de cambio de turno» (San de la oficina: Franklin T. y Yudelka B.).
///
/// Aprobar o rechazar es de quien organiza [san] (el de la oficina si no se dice): quien solo
/// participa ve que no tiene ningún pedido.
Future<void> mostrarCambio(BuildContext context, {San? san}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaCambio(padre: context, san: san ?? oficina),
  );
}

class _HojaCambio extends StatelessWidget {
  const _HojaCambio({required this.padre, required this.san});

  final San san;

  /// Contexto de la pantalla que abrió la hoja, para avisar después de cerrarla.
  final BuildContext padre;

  Widget _linea(BuildContext context, IconData icono, Color color, String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icono, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    if (!puedeOrganizar(san)) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(tr('Cambio de turno'), style: t.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(tr('No tienes ningún pedido de cambio de turno.'), style: t.textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('Listo')),
              ),
            ],
          ),
        ),
      );
    }
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final EstadoCambio cambio = estado.cambio;
        final bool pendiente = cambio == EstadoCambio.pendiente;
        final bool aprobado = cambio == EstadoCambio.aprobado;

        final TextStyle fuerte = t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w600);

        final Widget grupo = Grupo(
          margen: EdgeInsets.zero,
          borde: true,
          hijos: <Widget>[
            Fila(
              titulo: tr('Franklin Tavárez'),
              subtitulo: pendiente
                  ? tr('Ahora: turno 9 · 30 ene')
                  : (aprobado ? tr('Turno 8 · 15 ene') : tr('Turno 9 · 30 ene')),
              fin: pendiente ? Text(tr('Pasa al 8 · 15 ene'), style: fuerte) : null,
            ),
            Fila(
              titulo: tr('Yudelka Batista'),
              subtitulo: pendiente
                  ? tr('Ahora: turno 8 · 15 ene')
                  : (aprobado ? tr('Turno 9 · 30 ene') : tr('Turno 8 · 15 ene')),
              fin: pendiente ? Text(tr('Pasa al 9 · 30 ene'), style: fuerte) : null,
            ),
          ],
        );

        final List<Widget> cuerpo;
        final List<Widget> botones;
        if (pendiente) {
          cuerpo = <Widget>[
            _linea(context, Icons.check_circle_rounded, c.secondary, tr('Yudelka ya aceptó')),
            _linea(context, Icons.hourglass_empty_rounded, context.col.pendiente,
                tr('Falta tu aprobación como quien administra')),
            const SizedBox(height: 4),
            Text(
              tr('Los dos siguen pagando igual; solo cambia la fecha en que reciben.'),
              style: t.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              tr('Al aprobar, se actualiza la ronda y avisamos por WhatsApp a los miembros.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ];
          botones = <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  estado.rechazarCambio();
                  if (padre.mounted) {
                    avisar(
                      padre,
                      tr('Rechazaste el cambio. Le avisamos a Franklin T.'),
                      accion: tr('Deshacer'),
                      alTocar: estado.reponerCambio,
                    );
                  }
                },
                child: Text(tr('Rechazar')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  estado.aprobarCambio();
                  if (padre.mounted) {
                    avisar(
                      padre,
                      tr('Cambio aprobado. Avisamos a los miembros.'),
                      accion: tr('Deshacer'),
                      alTocar: estado.reponerCambio,
                    );
                  }
                },
                child: Text(tr('Aprobar cambio')),
              ),
            ),
          ];
        } else {
          cuerpo = <Widget>[
            aprobado
                ? _linea(context, Icons.check_circle_rounded, c.secondary,
                    tr('Aprobaste el cambio. La ronda ya está actualizada.'))
                : _linea(context, Icons.cancel_outlined, c.error,
                    tr('Rechazaste el cambio. Los turnos siguen igual.')),
          ];
          botones = <Widget>[
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('Listo')),
              ),
            ),
          ];
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(tr('Solicitud de cambio de turno'), style: t.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  tr('San de la oficina · la pidió Franklin T. ayer'),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                grupo,
                const SizedBox(height: 16),
                ...cuerpo,
                const SizedBox(height: 16),
                Row(children: botones),
              ],
            ),
          ),
        );
      },
    );
  }
}
