import 'package:flutter/material.dart';

import '../../real/acciones_reales.dart';
import '../../widgets/registro.dart';

/// «Unirme con un código» (modo real): se pega el código del san (con o sin guiones, en
/// mayúsculas o minúsculas), un código personal o el enlace completo, y se abre esa invitación.
class PantallaUnirmeReal extends StatefulWidget {
  const PantallaUnirmeReal({super.key});

  @override
  State<PantallaUnirmeReal> createState() => _EstadoUnirmeReal();
}

class _EstadoUnirmeReal extends State<PantallaUnirmeReal> {
  final TextEditingController _texto = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _buscar() {
    final String? codigo = codigoDeTexto(_texto.text);
    if (codigo == null) {
      setState(() => _error = 'Escribe o pega un código.');
      return;
    }
    // La pantalla de la invitación dice si el código no existe.
    Navigator.of(context).pushNamed('/u/$codigo');
  }

  @override
  Widget build(BuildContext context) {
    return PasoRegistro(
      paso: 1,
      progreso: false,
      titulo: 'Unirme con un código',
      detalle: 'Pega el código del san, tu código personal o el enlace que te mandaron.',
      boton: 'Buscar invitación',
      alBoton: _buscar,
      hijos: <Widget>[
        TextField(
          controller: _texto,
          autofocus: true,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: campoRegistro(context, 'Código o enlace', error: _error != null),
          textInputAction: TextInputAction.done,
          onSubmitted: (String _) => _buscar(),
          onChanged: (String _) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        if (_error != null) ErrorConIcono(_error!),
      ],
    );
  }
}
