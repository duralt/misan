import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/cargando.dart';
import '../widgets/entrada.dart';
import '../widgets/registro.dart';
import '../widgets/teclado.dart';
import 'bloqueo.dart' show textoPinIncorrecto;

/// «Ya tengo cuenta»: las mismas tres formas de entrar que al crear la cuenta. No pide el celular.
class PantallaEntrar extends StatelessWidget {
  const PantallaEntrar({super.key});

  void _elegir(BuildContext context, String via) {
    if (via == 'Correo') {
      estado.registro.via = 'Correo';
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
                'Entra con Google, Apple o tu correo, y después confirma tu número nuevo en Perfil.',
                style: Theme.of(ctx).textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Entendido'),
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
      paso: 1,
      progreso: false,
      titulo: '¿Cómo quieres entrar?',
      detalle: 'Elige una. Con cualquiera entras sin contraseña.',
      boton: null,
      alBoton: null,
      hijos: <Widget>[
        OpcionesEntrada(alElegir: (String via) => _elegir(context, via)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _cambieDeCelular(context),
            child: const Text('Cambié de celular'),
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

  /// PIN equivocados. Con 5 se acaban los intentos.
  int _errores = 0;
  static const int _intentos = 5;

  bool get _sinIntentos => _errores >= _intentos;

  void _digito(String d) {
    if (_sinIntentos || _pin.length >= 6) return;
    setState(() {
      _error = null;
      _pin += d;
    });
  }

  void _borrar() {
    if (_pin.isEmpty) return;
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _entrar() async {
    if (_pin == '000000') {
      HapticFeedback.mediumImpact();
      setState(() {
        _pin = '';
        _errores++;
        _error = textoPinIncorrecto(_intentos - _errores);
      });
      return;
    }
    estado.abrirSesion();
    final NavigatorState nav = Navigator.of(context);
    await cargarCon(context,
        mensaje: 'Entrando…', duracion: const Duration(milliseconds: 800));
    if (!mounted) return;
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    avisar(context, 'Hola de nuevo, ${Gente.yokasta.nombre.split(' ').first}');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return PasoRegistro(
      paso: 3,
      progreso: false,
      titulo: 'Escribe tu PIN',
      boton: _sinIntentos ? 'Recibir un código' : 'Entrar',
      alBoton: _sinIntentos
          ? () => Navigator.of(context).pushNamed('/entrar/pin-nuevo')
          : (_pin.length == 6 ? _entrar : null),
      hijos: <Widget>[
        Center(child: PuntosPin(llenos: _pin.length, color: c.onSurface)),
        if (_error != null)
          Semantics(liveRegion: true, child: ErrorConIcono(_error!)),
        const SizedBox(height: 16),
        Center(
          child: TecladoPin(
            activo: !_sinIntentos,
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
                    onPressed: () => Navigator.of(context).pushNamed('/entrar/pin-nuevo'),
                    child: const Text('¿Olvidaste tu PIN?'),
                  )
                : TextButton(
                    onPressed: () => Navigator.of(context).pushNamed('/entrar/pin-nuevo'),
                    child: const Text('¿Olvidaste tu PIN?'),
                  ),
          ),
      ],
    );
  }
}

/// «Olvidé mi PIN»: se confirman los últimos 4 dígitos de la cédula y se crea otro PIN.
class PantallaPinNuevo extends StatefulWidget {
  const PantallaPinNuevo({super.key});

  @override
  State<PantallaPinNuevo> createState() => _EstadoPinNuevo();
}

class _EstadoPinNuevo extends State<PantallaPinNuevo> {
  /// 0 = últimos 4 de la cédula, 1 = crear el PIN, 2 = repetirlo.
  int _fase = 0;
  final TextEditingController _cedula = TextEditingController();
  final FocusNode _foco = FocusNode();
  String _pin = '';
  String _primero = '';
  String? _error;

  /// Los últimos 4 dígitos de la cédula de muestra.
  String get _ultimos4 {
    final String d = Gente.yokasta.cuenta.documento;
    return d.substring(d.length - 4);
  }

  @override
  void initState() {
    super.initState();
    _foco.addListener(_refrescar);
  }

  void _refrescar() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _foco.removeListener(_refrescar);
    _cedula.dispose();
    _foco.dispose();
    super.dispose();
  }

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
      if (_cedula.text != _ultimos4) {
        setState(() {
          _error = 'Esos dígitos no coinciden con tu cédula';
          _cedula.clear();
        });
        return;
      }
      setState(() {
        _fase = 1;
        _error = null;
      });
    } else if (_fase == 1) {
      setState(() {
        _primero = _pin;
        _pin = '';
        _fase = 2;
      });
    } else if (_pin == _primero) {
      estado.abrirSesion();
      Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
      avisar(context, 'Tu PIN nuevo está listo');
    } else {
      setState(() {
        _fase = 1;
        _pin = '';
        _primero = '';
        _error = 'Los PIN no coinciden. Vuelve a crearlo.';
      });
    }
  }

  Widget _caja(int i) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String texto = _cedula.text;
    final bool lleno = i < texto.length;
    final bool activa = _foco.hasFocus && i == texto.length.clamp(0, 3);
    return Container(
      width: 48,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _error != null ? c.error : (activa ? c.secondary : c.outline),
          width: activa || _error != null ? 2 : 1,
        ),
      ),
      child: Text(
        lleno ? texto[i] : '',
        style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra, fontSize: 24),
      ),
    );
  }

  List<Widget> _cuerpoCedula() {
    return <Widget>[
      Semantics(
        label: 'Últimos 4 dígitos de la cédula',
        textField: true,
        child: SizedBox(
          height: 56,
          child: Stack(
            children: <Widget>[
              ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    for (int i = 0; i < 4; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 12),
                      _caja(i),
                    ],
                  ],
                ),
              ),
              Positioned.fill(
                child: TextField(
                  controller: _cedula,
                  focusNode: _foco,
                  autofocus: true,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  enableInteractiveSelection: false,
                  showCursor: false,
                  inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(color: Color(0x00000000), fontSize: 1),
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                  onChanged: (String _) => setState(() => _error = null),
                ),
              ),
            ],
          ),
        ),
      ),
      if (_error != null) Semantics(liveRegion: true, child: ErrorConIcono(_error!)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final String titulo = _fase == 0
        ? 'Para crear otro PIN, confirma los últimos 4 dígitos de tu cédula'
        : (_fase == 1 ? 'Crea tu PIN de 6 dígitos' : 'Repítelo');
    return PasoRegistro(
      paso: 3,
      progreso: false,
      titulo: titulo,
      detalle: _fase == 0 ? null : 'Lo usarás para abrir MiSan. No se lo des a nadie.',
      boton: _fase == 2 ? 'Listo' : 'Seguir',
      alBoton: _fase == 0
          ? (_cedula.text.length == 4 ? _seguir : null)
          : (_pin.length == 6 ? _seguir : null),
      hijos: _fase == 0
          ? _cuerpoCedula()
          : <Widget>[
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
