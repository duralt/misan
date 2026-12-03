import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/burbuja_mensaje.dart';
import '../widgets/grupo.dart';

class PantallaRecordatorios extends StatelessWidget {
  const PantallaRecordatorios({super.key});

  static const List<String> _opciones = <String>[
    'Recordar la cuota 2 días antes',
    'Avisar el día del pago',
    'Avisar al grupo cuando alguien paga',
    'Avisar a quien le toca recibir',
    'Mensaje al atrasado al día siguiente',
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final int aceptaron =
        oficina.turnos.where((Turno u) => u.miembro.aceptoWhatsApp).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recordatorios automáticos'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/perfil'),
              ),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final bool plus = estado.plus;
          final List<bool> avisos = estado.avisos;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              if (!plus)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    'Recordar a mano es gratis: toca «Recordar» en el san. Con MiSan Plus, MiSan les escribe solo a los miembros del San de la oficina.',
                    style: t.textTheme.bodyMedium,
                  ),
                ),
              Grupo(
                titulo: 'MiSan Plus',
                hijos: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text('RD\$199 al mes por san', style: t.textTheme.bodyLarge),
                        const SizedBox(height: 12),
                        if (plus)
                          OutlinedButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('Plus activo'),
                          )
                        else
                          FilledButton(
                            onPressed: () {
                              estado.activarPlus();
                              avisar(context, 'MiSan Plus activo en el San de la oficina');
                            },
                            child: const Text('Activar Plus'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              Grupo(
                hijos: <Widget>[
                  for (int i = 0; i < _opciones.length; i++)
                    MergeSemantics(
                      child: Fila(
                      titulo: _opciones[i],
                      fin: Switch(
                        value: avisos[i],
                        onChanged: plus ? (bool v) => estado.ponerAviso(i, v) : null,
                      ),
                    ),
                    ),
                ],
              ),
              if (!plus)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    'Incluido en MiSan Plus',
                    style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
              Grupo(
                titulo: 'Vista previa',
                hijos: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: const BurbujaMensaje(
                      texto:
                          'Hola, Darío. Te recordamos que la cuota del San de la oficina (RD\$2,000) vence el 15 dic. Este turno recibe Yokasta Rodríguez. — MiSan',
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(
                  'Cada miembro debe aceptar recibir mensajes. $aceptaron de ${oficina.numeros} ya aceptaron.',
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
