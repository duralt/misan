import 'package:flutter/material.dart';

import '../../real/persona_real.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/registro.dart';

/// Lo escrito en «Tus datos». Vive fuera de la pantalla: si la sesión vence a mitad de camino y la
/// persona vuelve a entrar, no pierde lo que había escrito.
class BorradorDatos {
  String nombre = '';
  String apellido = '';

  void borrar() {
    nombre = '';
    apellido = '';
  }
}

final BorradorDatos borradorDatos = BorradorDatos();

/// «Tus datos»: nombre y apellido antes de dejar pasar a una persona nueva.
class PantallaDatosReal extends StatefulWidget {
  const PantallaDatosReal({super.key, this.persona});

  /// Con una persona, la pantalla sirve para cambiar su nombre desde Perfil (con flecha de volver).
  final PersonaReal? persona;

  @override
  State<PantallaDatosReal> createState() => _EstadoDatosReal();
}

class _EstadoDatosReal extends State<PantallaDatosReal> {
  bool get _cambiando => widget.persona != null;
  late final TextEditingController _nombre =
      TextEditingController(text: widget.persona?.nombre ?? borradorDatos.nombre);
  late final TextEditingController _apellido =
      TextEditingController(text: widget.persona?.apellido ?? borradorDatos.apellido);
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _apellido.dispose();
    super.dispose();
  }

  bool get _valido => nombreValido(_nombre.text) && nombreValido(_apellido.text);

  Future<void> _guardar() async {
    // Doble toque: una sola llamada.
    if (_guardando || !_valido) return;
    final NavigatorState nav = Navigator.of(context);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await guardarNombre(_nombre.text, _apellido.text);
      if (_cambiando) {
        if (mounted) nav.pop(true);
        return;
      }
      borradorDatos.borrar();
      if (mounted) nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
    } on ErrorDeServidor catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = e.mensaje;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PasoRegistro(
      paso: 1,
      progreso: false,
      conVolver: _cambiando,
      titulo: 'Tus datos',
      detalle: 'Así te van a ver quienes organizan un san contigo.',
      boton: _cambiando ? 'Guardar' : 'Continuar',
      alBoton: _valido && !_guardando ? _guardar : null,
      hijos: <Widget>[
        TextField(
          controller: _nombre,
          textCapitalization: TextCapitalization.words,
          autofillHints: const <String>[AutofillHints.givenName],
          decoration: campoRegistro(context, 'Nombre'),
          textInputAction: TextInputAction.next,
          onChanged: (String v) {
            if (!_cambiando) borradorDatos.nombre = v;
            setState(() => _error = null);
          },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _apellido,
          textCapitalization: TextCapitalization.words,
          autofillHints: const <String>[AutofillHints.familyName],
          decoration: campoRegistro(context, 'Apellido'),
          textInputAction: TextInputAction.done,
          onSubmitted: (String _) => _guardar(),
          onChanged: (String v) {
            if (!_cambiando) borradorDatos.apellido = v;
            setState(() => _error = null);
          },
        ),
        if (_nombre.text.trim().length > 60 || _apellido.text.trim().length > 60)
          const ErrorConIcono('Escribe máximo 60 letras en el nombre y en el apellido.'),
        if (_error != null) ErrorConIcono(_error!),
      ],
    );
  }
}
