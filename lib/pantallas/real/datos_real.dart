import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../real/celular_propio.dart';
import '../../real/idioma_cuenta.dart';
import '../../real/persona_real.dart';
import '../../real/textos_legales.dart' show versionDeTerminos;
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/campo_celular.dart';
import '../../widgets/registro.dart';
import '../../widgets/selector_idioma.dart';
import '../../widgets/cerrar_hoja.dart';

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
  final ControladorCelular _celular = ControladorCelular();

  /// Ya se preguntó al servidor si esta persona tiene celular (hasta entonces no se puede seguir).
  bool _celularLeido = false;

  /// Una cuenta nueva da su celular aquí; quien ya lo tiene no lo ve otra vez.
  bool get _pideCelular => !_cambiando && celularPropio.servidorLoDa && celularPropio.telefono == null;

  @override
  void initState() {
    super.initState();
    if (_cambiando) {
      _celularLeido = true;
    } else {
      celularPropio.cargar().whenComplete(() {
        if (mounted) setState(() => _celularLeido = true);
      });
    }
  }

  /// Al crear la cuenta: «Acepto los términos de uso y el aviso de privacidad».
  bool _acepto = false;
  late final TapGestureRecognizer _verTerminos = TapGestureRecognizer()
    ..onTap = () => Navigator.of(context).pushNamed('/terminos');
  late final TapGestureRecognizer _verPrivacidad = TapGestureRecognizer()
    ..onTap = () => Navigator.of(context).pushNamed('/privacidad');

  @override
  void dispose() {
    _verTerminos.dispose();
    _verPrivacidad.dispose();
    _nombre.dispose();
    _apellido.dispose();
    _celular.dispose();
    super.dispose();
  }

  bool get _valido =>
      nombreValido(_nombre.text) &&
      nombreValido(_apellido.text) &&
      (_cambiando || _acepto) &&
      _celularLeido &&
      (!_pideCelular || _celular.e164 != null);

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
      // El celular es obligatorio al crear la cuenta; no se pide banco, cuenta ni cédula aquí.
      if (_pideCelular) {
        final String? e = await celularPropio.guardar(_celular.e164!);
        if (e != null) {
          if (mounted) {
            setState(() {
              _guardando = false;
              _error = e;
            });
          }
          return;
        }
      }
      // Cuenta nueva: después de guardar el nombre se registra la aceptación (si el servidor ya la maneja).
      if (!_cambiando) await aceptarTerminosReal(versionDeTerminos);
      if (_cambiando) {
        if (mounted) cerrarUnaVez(context, true);
        return;
      }
      borradorDatos.borrar();
      // La cuenta nueva aprende el idioma con que se creó.
      unawaited(contarIdiomaALaCuenta());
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
      // 0.45.0: al crear la cuenta también se puede cambiar el idioma.
      acciones: _cambiando
          ? null
          : const <Widget>[Padding(padding: EdgeInsets.only(right: 16), child: PastillaIdioma(sobreMarca: false))],
      titulo: tr('Tus datos'),
      detalle: tr('Así te van a ver quienes organizan un san contigo.'),
      boton: _cambiando ? tr('Guardar') : tr('Continuar'),
      alBoton: _valido && !_guardando ? _guardar : null,
      ocupado: _guardando,
      hijos: <Widget>[
        TextField(
          controller: _nombre,
          textCapitalization: TextCapitalization.words,
          autofillHints: const <String>[AutofillHints.givenName],
          // El nombre de pila: «Nombre» a secas es, en otros idiomas, el nombre completo o el apellido.
          decoration: campoRegistro(context, trx('de pila', 'Nombre')),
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
          decoration: campoRegistro(context, tr('Apellido')),
          textInputAction: TextInputAction.done,
          onSubmitted: (String _) => _guardar(),
          onChanged: (String v) {
            if (!_cambiando) borradorDatos.apellido = v;
            setState(() => _error = null);
          },
        ),
        if (_pideCelular) ...<Widget>[
          const SizedBox(height: 16),
          CampoCelular(
            controlador: _celular,
            decoracion: campoRegistro(context, tr('Tu celular personal'), error: _celular.malo),
            alCambiar: (String _) => setState(() => _error = null),
          ),
          if (_celular.malo)
            ErrorConIcono(_celular.textoDeError)
          else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('El que usas con WhatsApp. Con él te encuentran quienes te invitan.'),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
        ],
        if (!_cambiando) ...<Widget>[
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                label: tr('Acepto los términos de uso y el aviso de privacidad'),
                child: Checkbox(value: _acepto, onChanged: (bool? v) => setState(() => _acepto = v ?? false)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text.rich(TextSpan(
                    text: tr('Acepto los '),
                    style: Theme.of(context).textTheme.bodyMedium,
                    children: <InlineSpan>[
                      TextSpan(
                        text: tr('términos de uso'),
                        recognizer: _verTerminos,
                        style: TextStyle(decoration: TextDecoration.underline, color: Theme.of(context).colorScheme.primary),
                      ),
                      TextSpan(text: tr(' y el ')),
                      TextSpan(
                        text: tr('aviso de privacidad'),
                        recognizer: _verPrivacidad,
                        style: TextStyle(decoration: TextDecoration.underline, color: Theme.of(context).colorScheme.primary),
                      ),
                    ],
                  )),
                ),
              ),
            ],
          ),
          if (!_acepto)
            Text(tr('Marca la casilla para seguir.'),
                style: Theme.of(context).textTheme.bodySmall!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
        if (_nombre.text.trim().length > 60 || _apellido.text.trim().length > 60)
          ErrorConIcono(tr('Escribe máximo 60 letras en el nombre y en el apellido.')),
        if (_error != null) ErrorConIcono(_error!),
      ],
    );
  }
}
