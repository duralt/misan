import 'package:flutter/material.dart';

import '../datos.dart';
import '../real/whatsapp_real.dart';
import '../servidor/modo.dart';
import 'real/whatsapp_bloque.dart';
import '../tema.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/plus.dart';
import '../widgets/por_donde.dart';

class PantallaAvisos extends StatefulWidget {
  const PantallaAvisos({super.key});

  @override
  State<PantallaAvisos> createState() => _EstadoPantallaAvisos();
}

class _EstadoPantallaAvisos extends State<PantallaAvisos> {
  static const List<String> _tipos = <String>[
    'Cuando confirman tu pago',
    'Cuando alguien te envía una cuota',
    'Cuando alguien se atrasa',
    'Un día antes de que venza tu cuota',
  ];

  late final TextEditingController _correo;

  /// 0.35.0: el estado del WhatsApp en la versión conectada (en la maqueta no existe).
  final ControlWa _wa = ControlWa();

  @override
  void initState() {
    super.initState();
    _correo = TextEditingController(text: estado.correo);
    if (modoReal) _wa.cargar();
  }

  @override
  void dispose() {
    _correo.dispose();
    _wa.dispose();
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
        title: const Text('Avisos a ti'),
        leading: BotonVolver('/perfil'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[estado, _wa]),
        builder: (BuildContext context, Widget? _) {
          final ThemeData t = Theme.of(context);
          final List<bool> canales = estado.canales;
          final List<bool> tipos = estado.tipos;
          final bool ninguno = !canales.contains(true);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              GrupoPorDonde(
                paraTi: true,
                // Con el bloque «WhatsApp» disponible, WhatsApp deja de ser una casilla más (el servidor la ignora).
                sinWhatsApp: modoReal && (_wa.estado?.disponible ?? false),
                marcados: canales,
                alCambiar: (int i, bool v) {
                  // WhatsApp y SMS cuestan por mensaje: sin Plus en ningún san, se ofrece Plus.
                  if (v && i >= 2 && !estado.plus) {
                    ofrecerPlusParaTi(context);
                    return;
                  }
                  estado.ponerCanal(i, v);
                },
              ),
              if (canales[1])
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
                    // «Cuando alguien se atrasa» solo tiene sentido si organizas algún san.
                    if (i != 2 || sanesQueAdministras.isNotEmpty)
                    _interruptor(_tipos[i], tipos[i], (bool v) => estado.ponerTipo(i, v)),
                ],
              ),
              if (modoReal) BloqueWhatsApp(control: _wa),
            ],
          );
        },
      ),
    );
  }
}
