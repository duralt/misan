import 'package:flutter/material.dart';

import '../datos.dart';
import '../widgets/grupo.dart';
import '../widgets/iniciales.dart';
import 'reglas.dart';

class PantallaPerfil extends StatelessWidget {
  const PantallaPerfil({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: <Widget>[
                const Iniciales('YR', tam: 56),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Yokasta Rodríguez', style: t.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        'Teléfono verificado',
                        style: t.textTheme.bodyMedium!
                            .copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Grupo(
            margen: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            hijos: <Widget>[
              Fila(
                titulo: 'Recordatorios por WhatsApp',
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/recordatorios'),
              ),
              Fila(
                titulo: 'Cómo funciona un san',
                flecha: true,
                alTocar: () => mostrarReglas(context, oficina),
              ),
            ],
          ),
          const Grupo(
            titulo: 'Acerca de',
            hijos: <Widget>[
              Fila(titulo: 'MiSan 0.2.0', subtitulo: 'Maqueta con datos de prueba'),
            ],
          ),
        ],
      ),
    );
  }
}
