import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../real/whatsapp_real.dart';
import '../../widgets/boton_volver.dart';
import 'whatsapp_bloque.dart';

/// «Avisos por WhatsApp» (antes «Avisos a ti») en la versión conectada (0.35.0): por ahora, conectar o quitar los avisos por WhatsApp.
class PantallaAvisosTiReal extends StatefulWidget {
  const PantallaAvisosTiReal({super.key});

  @override
  State<PantallaAvisosTiReal> createState() => _EstadoAvisosTiReal();
}

class _EstadoAvisosTiReal extends State<PantallaAvisosTiReal> {
  final ControlWa _wa = ControlWa();

  @override
  void initState() {
    super.initState();
    _wa.cargar();
  }

  @override
  void dispose() {
    _wa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Avisos por WhatsApp')), leading: BotonVolver('/perfil')),
      body: ListenableBuilder(
        listenable: _wa,
        builder: (BuildContext context, Widget? _) {
          final ThemeData t = Theme.of(context);
          final bool noDisponible = _wa.estado != null && !_wa.estado!.disponible;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              BloqueWhatsApp(control: _wa),
              if (noDisponible)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(tr('Los avisos por WhatsApp todavía no están disponibles.'),
                      style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
            ],
          );
        },
      ),
    );
  }
}
