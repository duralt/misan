import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/plus.dart';

/// «MiSan Plus»: qué es gratis, qué es Plus y en qué sanes está activo.
class PantallaPlus extends StatelessWidget {
  const PantallaPlus({super.key});

  static const List<String> _gratis = <String>[
    'Avisos por notificación y correo',
    'Mandar tú por WhatsApp',
    'Plantillas y preparar el próximo san',
    'Armar los números y las fechas',
  ];
  static const List<String> _conPlus = <String>[
    'MiSan manda solo por WhatsApp y SMS',
    'Traer y sacar Excel',
    'Leer una lista en foto',
  ];

  Widget _filaSan(BuildContext context, String titulo, String id) {
    final bool activo = estado.plusEn(id);
    return Fila(
      titulo: titulo,
      subtitulo: activo ? 'Plus activo' : 'Gratis',
      fin: activo
          ? const EtiquetaPlus()
          : TextButton(
              onPressed: () {
                estado.activarPlus(id);
                avisar(context, 'MiSan Plus activo en $titulo');
              },
              child: const Text('Activar'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MiSan Plus'),
        leading: BotonVolver('/perfil'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Grupo(
                titulo: 'Gratis',
                hijos: <Widget>[for (final String f in _gratis) Fila(titulo: f)],
              ),
              Grupo(
                titulo: 'Con Plus · RD\$199 al mes por san',
                hijos: <Widget>[for (final String f in _conPlus) Fila(titulo: f)],
              ),
              Grupo(
                titulo: 'Tus sanes',
                hijos: <Widget>[
                  for (final San s in sanesQueAdministras) _filaSan(context, s.nombre, s.id),
                  if (estado.plusEn('nuevo')) _filaSan(context, 'El san que estás creando', 'nuevo'),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: BotonDemo(
                  texto: 'Demo: quitar Plus',
                  alTocar: estado.desactivarPlus,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
