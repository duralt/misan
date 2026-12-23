import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/cargando.dart';
import '../widgets/entrada.dart';
import '../widgets/registro.dart';
import '../widgets/teclado.dart';
import 'bloqueo.dart' show olvidarPin, textoPinIncorrecto;

/// «Ya tengo cuenta»: las mismas tres formas de entrar que al crear la cuenta. No pide el celular.
class PantallaEntrar extends StatelessWidget {
  const PantallaEntrar({super.key});

  void _elegir(BuildContext context, String via) {
    if (via == 'Correo') {
      estado.registro.via = 'Correo'; // idiomas: no
      Navigator.of(context).pushNamed('/entrar/correo');
      return;
    }
    entrarConProveedor(via);
    Navigator.of(context).pushNamed('/entrar/pin');
  }

  void _cambieDeCelular(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                tr('Entra con Google, Apple o tu correo, y después confirma tu número nuevo en Perfil.'),
                style: Theme.of(ctx).textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(tr('Entendido')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.entrada),
      total: estado.registro.totalPasos,
      progreso: false,
      titulo: tr('¿Cómo quieres entrar?'),
      detalle: tr('Elige una. Con cualquiera entras sin contraseña.'),
      boton: null,
      alBoton: null,
      hijos: <Widget>[
        OpcionesEntrada(alElegir: (String via) => _elegir(context, via)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _cambieDeCelular(context),
            child: Text(tr('Cambié de celular')),
          ),
        ),
      ],
    );
  }
}

/// Entrar con cuenta, paso 3: el PIN. No hay contraseñas. Cualquier PIN de 6 dígitos
/// menos 000000 entra a Inicio.
class PantallaEntrarPin extends StatefulWidget {
  const PantallaEntrarPin({super.key});

  @override
  State<PantallaEntrarPin> createState() => _EstadoEntrarPin();
}

class _EstadoEntrarPin extends State<PantallaEntrarPin> {
  String _pin = '';
  String? _error;

  /// Mientras entra, los botones quedan apagados: un doble toque no abre dos sesiones.
  bool _entrando = false;

  /// PIN equivocados. Con 5 se acaban los intentos.
  int _errores = 0;
  static const int _intentos = 5;

  bool get _sinIntentos => _errores >= _intentos;

  void _digito(String d) {
    if (_entrando || _sinIntentos || _pin.length >= 6) return;
    setState(() {
      _error = null;
      _pin += d;
    });
  }

  void _borrar() {
    if (_entrando || _pin.isEmpty) return;
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _entrar() async {
    if (_entrando) return;
    if (_pin == '000000') {
      HapticFeedback.mediumImpact();
      setState(() {
        _pin = '';
        _errores++;
        _error = textoPinIncorrecto(_intentos - _errores);
      });
      return;
    }
    setState(() => _entrando = true);
    estado.abrirSesion();
    final NavigatorState nav = Navigator.of(context);
    await cargarCon(context,
        mensaje: tr('Entrando…'), duracion: const Duration(milliseconds: 800));
    if (!mounted) return;
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    avisar(context, tr('Hola de nuevo, {nombre}', {'nombre': yo.nombre.split(' ').first}));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.pin),
      total: estado.registro.totalPasos,
      progreso: false,
      titulo: tr('Escribe tu PIN'),
      boton: _sinIntentos ? tr('Recibir un código') : tr('Entrar'),
      alBoton: _entrando
          ? null
          : (_sinIntentos
              ? () => olvidarPin(context)
              : (_pin.length == 6 ? _entrar : null)),
      hijos: <Widget>[
        Center(child: PuntosPin(llenos: _pin.length, color: c.onSurface)),
        if (_error != null)
          Semantics(liveRegion: true, child: ErrorConIcono(_error!)),
        const SizedBox(height: 16),
        Center(
          child: TecladoPin(
            activo: !_sinIntentos && !_entrando,
            alDigito: _digito,
            alBorrar: _borrar,
            color: c.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        if (!_sinIntentos)
          Align(
            alignment: Alignment.center,
            child: _errores >= 2
                ? FilledButton.tonal(
                    onPressed: _entrando ? null : () => olvidarPin(context),
                    child: Text(tr('¿Olvidaste tu PIN?')),
                  )
                : TextButton(
                    onPressed: _entrando ? null : () => olvidarPin(context),
                    child: Text(tr('¿Olvidaste tu PIN?')),
                  ),
          ),
      ],
    );
  }
}

/// «Olvidé mi PIN»: después de entrar otra vez (código al correo, Google o Apple) se crea otro PIN.
class PantallaPinNuevo extends StatefulWidget {
  const PantallaPinNuevo({super.key});

  @override
  State<PantallaPinNuevo> createState() => _EstadoPinNuevo();
}

class _EstadoPinNuevo extends State<PantallaPinNuevo> {
  /// 0 = crear el PIN, 1 = repetirlo.
  int _fase = 0;
  String _pin = '';
  String _primero = '';
  String? _error;

  void _digito(String d) {
    if (_pin.length >= 6) return;
    setState(() {
      _error = null;
      _pin += d;
    });
  }

  void _borrar() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _seguir() {
    if (_fase == 0) {
      setState(() {
        _primero = _pin;
        _pin = '';
        _fase = 1;
      });
    } else if (_pin == _primero) {
      estado.abrirSesion();
      Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
      avisar(context, tr('Tu PIN nuevo está listo'));
    } else {
      setState(() {
        _fase = 0;
        _pin = '';
        _primero = '';
        _error = tr('Los PIN no coinciden. Vuelve a crearlo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.pin),
      total: estado.registro.totalPasos,
      progreso: false,
      titulo: _fase == 0 ? tr('Crea tu PIN de 6 dígitos') : tr('Repítelo'),
      detalle: tr('Lo usarás para abrir MiSan. No se lo des a nadie.'),
      boton: _fase == 1 ? tr('Listo') : tr('Seguir'),
      alBoton: _pin.length == 6 ? _seguir : null,
      hijos: <Widget>[
        Center(child: PuntosPin(llenos: _pin.length, color: c.onSurface)),
        if (_error != null) Semantics(liveRegion: true, child: ErrorConIcono(_error!)),
        const SizedBox(height: 16),
        Center(
          child: TecladoPin(alDigito: _digito, alBorrar: _borrar, color: c.onSurface),
        ),
      ],
    );
  }
}
