import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/grupo.dart';

class PantallaAvisos extends StatefulWidget {
  const PantallaAvisos({super.key});

  @override
  State<PantallaAvisos> createState() => _EstadoPantallaAvisos();
}

class _EstadoPantallaAvisos extends State<PantallaAvisos> {
  static const List<String> _canales = <String>[
    'Notificaciones en el teléfono',
    'WhatsApp',
    'SMS',
    'Correo',
  ];
  static const List<String> _tipos = <String>[
    'Cuando confirman tu pago',
    'Cuando alguien te envía una cuota',
    'Cuando alguien se atrasa (si administras)',
    'Un día antes de que venza tu cuota',
  ];

  late final TextEditingController _correo;

  @override
  void initState() {
    super.initState();
    _correo = TextEditingController(text: estado.correo);
  }

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  String? _validarCorreo(String? v) {
    final String d = (v ?? '').trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(d)) return 'Escribe un correo válido';
    return null;
  }

  Widget _interruptor(String titulo, bool valor, ValueChanged<bool> alCambiar) {
    return MergeSemantics(
      child: Fila(
        titulo: titulo,
        fin: Switch(value: valor, onChanged: alCambiar),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos'),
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
          final ThemeData t = Theme.of(context);
          final List<bool> canales = estado.canales;
          final List<bool> tipos = estado.tipos;
          final bool ninguno = !canales.contains(true);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Grupo(
                titulo: 'Cómo te avisamos',
                hijos: <Widget>[
                  for (int i = 0; i < _canales.length; i++)
                    _interruptor(_canales[i], canales[i], (bool v) => estado.ponerCanal(i, v)),
                  if (canales[3])
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        child: TextFormField(
                          controller: _correo,
                          keyboardType: TextInputType.emailAddress,
                          decoration: campo('Correo'),
                          validator: _validarCorreo,
                          onChanged: estado.ponerCorreo,
                        ),
                      ),
                    ),
                ],
              ),
              if (ninguno)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.col.pendienteFondo,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Sin ningún canal no te enteras cuando confirman tus pagos.',
                    style: t.textTheme.bodyMedium!.copyWith(color: context.col.pendiente),
                  ),
                ),
              Grupo(
                titulo: 'Qué te avisamos',
                hijos: <Widget>[
                  for (int i = 0; i < _tipos.length; i++)
                    _interruptor(_tipos[i], tipos[i], (bool v) => estado.ponerTipo(i, v)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
