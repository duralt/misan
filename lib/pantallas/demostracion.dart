import 'package:flutter/material.dart';

import '../datos.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';

/// Perfil → Demostración: todas las acciones que solo existen en la maqueta, en un solo sitio.
/// Ninguna pantalla real las dibuja.
class PantallaDemostracion extends StatelessWidget {
  const PantallaDemostracion({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demostración'),
        leading: BotonVolver('/perfil'),
      ),
      body: ValueListenableBuilder<List<AccionDemo>>(
        valueListenable: accionesDemo,
        builder: (BuildContext context, List<AccionDemo> deLaPantalla, Widget? _) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Esto solo existe en la maqueta.',
                  style: t.textTheme.bodyLarge,
                ),
              ),
              Grupo(
                titulo: 'En toda la app',
                hijos: <Widget>[
                  Fila(
                    titulo: 'Pasar 23 días',
                    subtitulo: 'Mueve la fecha de la app para ver los avisos de sanes sin terminar.',
                    alTocar: () => sinTerminar.pasarDias(23),
                  ),
                  Fila(
                    titulo: 'Pasar 7 días más',
                    subtitulo: 'Adelanta una semana más la fecha de la app.',
                    alTocar: () => sinTerminar.pasarDias(7),
                  ),
                  Fila(
                    titulo: 'Quitar Plus',
                    subtitulo: 'Apaga Plus en todos tus sanes.',
                    alTocar: estado.desactivarPlus,
                  ),
                ],
              ),
              Grupo(
                titulo: 'En la pantalla que dejaste abierta',
                hijos: deLaPantalla.isEmpty
                    ? const <Widget>[Fila(titulo: 'Ninguna por ahora')]
                    : <Widget>[
                        for (final AccionDemo a in deLaPantalla)
                          Fila(titulo: a.titulo, subtitulo: a.detalle, alTocar: a.alTocar),
                      ],
              ),
            ],
          );
        },
      ),
    );
  }
}
