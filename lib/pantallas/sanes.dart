import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/grupo.dart';

class PantallaSanes extends StatelessWidget {
  const PantallaSanes({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sanes'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Grupo(
            hijos: <Widget>[
              Fila(
                titulo: 'San de la oficina',
                subtitulo: '${rd(oficina.cuota)} quincenal · ${oficina.numeros} números · administras',
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/san/oficina'),
              ),
              Fila(
                titulo: 'San familiar',
                subtitulo: '${rd(familiar.cuota)} semanal · ${familiar.numeros} números · participas',
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/san/familiar'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: OutlinedButton.icon(
              onPressed: () => avisar(context, 'Pronto podrás crear un san desde aquí'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Crear un san'),
            ),
          ),
        ],
      ),
    );
  }
}
