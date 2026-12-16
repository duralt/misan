import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../real/sesion_real.dart';
import '../../tema.dart';
import '../../widgets/registro.dart';

/// «Tu correo»: el primer paso del modo real. Sin Google ni Apple hasta la fase C5.
class PantallaEntrarReal extends StatefulWidget {
  const PantallaEntrarReal({super.key});

  @override
  State<PantallaEntrarReal> createState() => _EstadoEntrarReal();
}

class _EstadoEntrarReal extends State<PantallaEntrarReal> {
  final TextEditingController _correo = TextEditingController();

  @override
  void initState() {
    super.initState();
    sesionReal.olvidarError(avisar: false);
  }

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final NavigatorState nav = Navigator.of(context);
    final bool ok = await sesionReal.pedir(_correo.text);
    if (ok && mounted) await nav.pushNamed('/entrar/codigo');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sesionReal,
      builder: (BuildContext context, Widget? _) {
        final String? error = sesionReal.error;
        return PasoRegistro(
          paso: 1,
          progreso: false,
          conVolver: false,
          titulo: 'Tu correo',
          detalle: 'Te enviaremos un código de 6 cifras para confirmar que el correo es tuyo.',
          boton: 'Enviarme el código',
          alBoton: sesionReal.cargando ? null : _enviar,
          ocupado: sesionReal.cargando,
          hijos: <Widget>[
            TextField(
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const <String>[AutofillHints.email],
              decoration: campoRegistro(context, 'Correo', error: error != null),
              textInputAction: TextInputAction.done,
              onSubmitted: (String _) {
                if (!sesionReal.cargando) _enviar();
              },
              onChanged: (String _) => sesionReal.olvidarError(),
            ),
            if (error != null) ErrorConIcono(error),
            if (sesionReal.aviso != null) ErrorConIcono(sesionReal.aviso!),
          ],
        );
      },
    );
  }
}

/// «Escribe el código de 6 cifras que te mandamos a {correo}».
class PantallaCodigoReal extends StatefulWidget {
  const PantallaCodigoReal({super.key});

  @override
  State<PantallaCodigoReal> createState() => _EstadoCodigoReal();
}

class _EstadoCodigoReal extends State<PantallaCodigoReal> {
  /// Segundos de espera antes de poder pedir otro código.
  static const int espera = 60;

  final TextEditingController _codigo = TextEditingController();
  Timer? _reloj;
  int _segundos = espera;

  @override
  void initState() {
    super.initState();
    sesionReal.olvidarError(avisar: false);
    _arrancarReloj();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    _segundos = espera;
    _reloj = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _segundos--);
      if (_segundos <= 0) t.cancel();
    });
  }

  bool get _completo => _codigo.text.length == 6;

  Future<void> _entrar() async {
    if (!_completo) return;
    final bool ok = await sesionReal.entrar(_codigo.text);
    // Si falló, la persona sigue aquí con el mensaje del servidor; si entró, VigilaSesion la lleva a Inicio.
    if (!ok && mounted) _codigo.clear();
  }

  Future<void> _otro() async {
    final String? correo = sesionReal.correoPedido;
    if (correo == null) return;
    final bool ok = await sesionReal.pedir(correo);
    if (ok && mounted) {
      _codigo.clear();
      _arrancarReloj();
      avisar(context, 'Te mandamos otro código.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ListenableBuilder(
      listenable: sesionReal,
      builder: (BuildContext context, Widget? _) {
        final String? error = sesionReal.error;
        final String correo = sesionReal.correoPedido ?? '';
        return PasoRegistro(
          paso: 1,
          progreso: false,
          titulo: 'Escribe el código de 6 cifras que te mandamos a $correo',
          boton: 'Entrar',
          alBoton: _completo && !sesionReal.cargando ? _entrar : null,
          ocupado: sesionReal.cargando,
          hijos: <Widget>[
            TextField(
              controller: _codigo,
              autofocus: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              autofillHints: const <String>[AutofillHints.oneTimeCode],
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
              decoration: campoRegistro(context, 'Código de 6 cifras', error: error != null)
                  .copyWith(counterText: ''),
              textInputAction: TextInputAction.done,
              onSubmitted: (String _) {
                if (_completo && !sesionReal.cargando) _entrar();
              },
              onChanged: (String _) {
                sesionReal.olvidarError();
                setState(() {});
              },
            ),
            if (error != null) ErrorConIcono(error),
            const SizedBox(height: 24),
            if (_segundos > 0)
              Text(
                'Pedir otro código en $_segundos s',
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: sesionReal.cargando ? null : _otro,
                  child: const Text('Pedir otro código'),
                ),
              ),
          ],
        );
      },
    );
  }
}
