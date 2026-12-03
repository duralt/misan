import 'package:flutter/material.dart';

import '../widgets/cargando.dart';
import '../datos.dart';
import '../widgets/banda.dart';
import '../tema.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/ronda.dart';

class PantallaSanes extends StatelessWidget {
  const PantallaSanes({super.key});

  Widget _grupoSan(BuildContext context, San san) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String ruta = san.id == 'familiar' ? '/san/familiar' : '/san/oficina';
    return Grupo(
      hijos: <Widget>[
        Fila(
          titulo: san.nombre,
          fin: Text(
            san.rol == Rol.administras ? 'Administras' : 'Participas',
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          ),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed(ruta),
        ),
        SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Ronda(san: san),
                const SizedBox(height: 12),
                Text(san.proximoTexto, style: t.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// El san «por números»: etiqueta «Por números · administras» y quién cobra la próxima fecha.
  Widget _grupoNumeros(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = contabilidad;
    final DateTime f = san.fechasCobro[san.proximaFecha];
    final String quienes = <String>[
      for (final Cobro x in san.cobros[san.proximaFecha]) x.miembro.corto,
    ].join(' y ');
    return Grupo(
      hijos: <Widget>[
        Fila(
          titulo: san.nombre,
          fin: Text(
            'Por números · administras',
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          ),
          flecha: true,
          alTocar: () => abrirConEspera(context, '/san/contabilidad',
              mensaje: 'Armando quién le paga a quién…',
              duracion: const Duration(milliseconds: 900),
              soloLaPrimeraVez: true),
        ),
        SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Text(
              '${rd(san.valorNumero)} el número · próxima fecha ${fechaCorta(f)} · cobran $quienes',
              style: t.textTheme.bodyMedium,
            ),
          ),
        ),
      ],
    );
  }

  /// El san que se rifa en cada entrega: cuántos faltan por cobrar y cuándo es la próxima rifa.
  Widget _grupoBarrio(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = barrio;
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final DateTime? f = estado.proximaEntrega(san);
        final int faltan = estado.bolsaDe(san).length;
        return Grupo(
          hijos: <Widget>[
            Fila(
              titulo: san.nombre,
              fin: Text(
                'Se rifa · administras',
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              ),
              flecha: true,
              alTocar: () => Navigator.of(context).pushNamed('/san/barrio'),
            ),
            SeparadorGrupo(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  f == null
                      ? 'Ya cobraron todos'
                      : 'Faltan $faltan por cobrar · próxima entrega ${fechaCorta(f)}',
                  style: t.textTheme.bodyMedium,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: <Widget>[
          const BandaPestana(titulo: 'Sanes', subtitulo: '4 sanes · administras 3'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                _grupoSan(context, oficina),
                _grupoSan(context, familiar),
                _grupoNumeros(context),
                _grupoBarrio(context),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pushNamed('/nuevo'),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Nuevo san'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pushNamed('/unirme'),
                        icon: IconoMS(IconoMiSan.invitacion, tam: 22, color: context.col.secundario),
                        label: const Text('Unirme con un código'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
