import 'package:flutter/material.dart';

import '../datos.dart';
import '../widgets/banda.dart';
import '../tema.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/resumen_san.dart';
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
          tituloFuerte: true,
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
                const ResumenSanNumeros(),
                const ResumenSanBarrio(),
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
