import 'package:flutter/material.dart';

import '../ayudas.dart';
import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/ayuda.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/plus.dart';

/// «MiSan Plus»: qué es gratis, qué es Plus y en qué sanes está activo.
class PantallaPlus extends StatelessWidget {
  const PantallaPlus({super.key});

  static List<String> get _gratis => <String>[
    tr('Avisos por notificación y correo'),
    tr('Mandar tú por WhatsApp'),
    tr('Plantillas y preparar el próximo san'),
    tr('Armar los números y las fechas'),
  ];
  static List<String> get _conPlus => <String>[
    tr('MiSan manda solo por WhatsApp y SMS'),
    tr('Traer y sacar Excel'),
    tr('Leer una lista en foto'),
  ];

  Widget _filaSan(BuildContext context, String titulo, String id) {
    final bool activo = estado.plusEn(id);
    return Fila(
      titulo: titulo,
      subtitulo: activo ? tr('Plus activo') : tr('Gratis'),
      fin: activo
          ? const EtiquetaPlus()
          : TextButton(
              onPressed: () {
                estado.activarPlus(id);
                avisar(context, tr('MiSan Plus activo en {titulo}', {'titulo': titulo}));
              },
              child: Text(tr('Activar')),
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
                titulo: tr('Gratis'),
                hijos: <Widget>[for (final String f in _gratis) Fila(titulo: f)],
              ),
              Grupo(
                titulo: tr('Con Plus · RD\$199 al mes por san'),
                accion: const BotonAyuda(Ayudas.plusPorSan),
                hijos: <Widget>[for (final String f in _conPlus) Fila(titulo: f)],
              ),
              Grupo(
                titulo: tr('Tus sanes'),
                hijos: <Widget>[
                  for (final San s in sanesQueAdministras) _filaSan(context, s.nombre, s.id),
                  if (estado.plusEn('nuevo')) _filaSan(context, tr('El san que estás creando'), 'nuevo'),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
