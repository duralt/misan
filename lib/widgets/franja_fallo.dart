import 'dart:async';

import 'package:flutter/material.dart';

import '../idioma.dart';
import '../real/acciones_reales.dart';
import '../real/fallos.dart';
import '../real/sesion_real.dart';
import '../version/version.dart';
import '../tema.dart';

/// El navegador de la app (para abrir pantallas desde fuera de ella, como la franja de fallo).
final GlobalKey<NavigatorState> claveNavegador = GlobalKey<NavigatorState>();

/// Lo que lleva «/reportar» cuando se abre desde la franja de un fallo.
class ArgumentosReportar {
  const ArgumentosReportar({required this.pantalla, this.fallo});

  final String pantalla;
  final FalloApp? fallo;
}

/// En qué va el envío del fallo de quien todavía no ha entrado.
enum _Envio { ninguno, enviando, enviado, fallo, tope }

/// Pone abajo, sin tapar nada, la franja «Parece que algo falló…» cuando hay un fallo.
/// Con sesión: «¿Quieres reportarlo?» y abre «/reportar». Sin sesión (pantalla «Entrar»): «¿Nos mandas el
/// error?» y «Enviar» lo manda ahí mismo, sin navegar, para no perder lo que la persona estaba escribiendo.
class ConFranjaDeFallo extends StatefulWidget {
  const ConFranjaDeFallo({super.key, required this.child});

  final Widget child;

  @override
  State<ConFranjaDeFallo> createState() => _EstadoConFranja();
}

class _EstadoConFranja extends State<ConFranjaDeFallo> {
  /// Cuánto se queda el «Enviado» o el «No se pudo enviar».
  static const Duration duraResultado = Duration(seconds: 4);

  _Envio _envio = _Envio.ninguno;
  Timer? _reloj;

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_envio == _Envio.enviando) return;
    final FalloApp? f = fallos.tomar();
    if (f == null) return;
    setState(() => _envio = _Envio.enviando);
    _Envio resultado = _Envio.enviado;
    try {
      final bool recibido = await fallos.sinRegistrar(
          () => reportarFalloSinSesionReal(f.detalleSinSesion(versionCompilada), f.pantalla, versionCompilada));
      if (!recibido) resultado = _Envio.tope;
    } catch (_) {
      resultado = _Envio.fallo;
    }
    if (!mounted) return;
    setState(() => _envio = resultado);
    _reloj?.cancel();
    _reloj = Timer(duraResultado, () {
      if (mounted) setState(() => _envio = _Envio.ninguno);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[fallos, sesionReal]),
      builder: (BuildContext context, Widget? _) {
        final FalloApp? f = fallos.pendiente;
        final bool haySesion = sesionReal.actual != null;
        final Widget? franja;
        if (_envio != _Envio.ninguno) {
          franja = _FranjaEnvio(envio: _envio);
        } else if (f != null) {
          franja = _Franja(key: ObjectKey(f), haySesion: haySesion, alEnviar: _enviar);
        } else {
          franja = null;
        }
        if (franja == null) return widget.child;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[Expanded(child: widget.child), franja],
        );
      },
    );
  }
}

/// El marco de la franja: texto (que se lee en voz alta al aparecer) y los botones de la derecha.
class _Marco extends StatelessWidget {
  const _Marco({required this.texto, required this.botones});

  final String texto;
  final List<Widget> botones;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    return Material(
      color: Color.alphaBlend(col.acento.withAlpha(64), col.tarjeta),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(texto, style: t.textTheme.bodyMedium!.copyWith(color: col.tinta)),
                ),
              ),
              ...botones,
            ],
          ),
        ),
      ),
    );
  }
}

const Size _minimoTactil = Size(44, 44);

class _Franja extends StatefulWidget {
  const _Franja({super.key, required this.haySesion, required this.alEnviar});

  final bool haySesion;
  final VoidCallback alEnviar;

  @override
  State<_Franja> createState() => _EstadoFranja();
}

class _EstadoFranja extends State<_Franja> {
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    // Si nadie la toca, se va sola (sin contar como «No»).
    _reloj = Timer(Fallos.duraFranja, fallos.alIrseSola);
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan col = context.col;
    final ButtonStyle tactil = ButtonStyle(minimumSize: WidgetStateProperty.all(_minimoTactil));
    return _Marco(
      texto: widget.haySesion
          ? tr('Parece que algo falló. ¿Quieres reportarlo?')
          : tr('Parece que algo falló. ¿Nos mandas el error?'),
      botones: <Widget>[
        TextButton(
          style: tactil,
          onPressed: fallos.descartar,
          child: Text(tr('No'), style: TextStyle(color: col.tinta)),
        ),
        if (widget.haySesion)
          FilledButton(
            style: tactil,
            onPressed: () {
              final FalloApp? f = fallos.tomar();
              if (f == null) return;
              claveNavegador.currentState?.pushNamed(
                '/reportar',
                arguments: ArgumentosReportar(pantalla: f.pantalla, fallo: f),
              );
            },
            child: Text(tr('Reportar')),
          )
        else
          FilledButton(style: tactil, onPressed: widget.alEnviar, child: Text(tr('Enviar'))),
      ],
    );
  }
}

/// La franja mientras se manda el fallo sin sesión y los 4 segundos después.
class _FranjaEnvio extends StatelessWidget {
  const _FranjaEnvio({required this.envio});

  final _Envio envio;

  @override
  Widget build(BuildContext context) {
    switch (envio) {
      case _Envio.enviado:
        return _Marco(texto: tr('Enviado. Gracias por avisar.'), botones: const <Widget>[SizedBox(height: 44)]);
      case _Envio.fallo:
        return _Marco(texto: tr('No se pudo enviar. Prueba más tarde.'), botones: const <Widget>[SizedBox(height: 44)]);
      case _Envio.tope:
        return _Marco(texto: tr('No se pudo enviar ahora. Inténtalo más tarde.'), botones: const <Widget>[SizedBox(height: 44)]);
      case _Envio.enviando:
      case _Envio.ninguno:
        return _Marco(
          texto: tr('Parece que algo falló. ¿Nos mandas el error?'),
          botones: <Widget>[
            FilledButton(
              style: ButtonStyle(minimumSize: WidgetStateProperty.all(_minimoTactil)),
              onPressed: null,
              child: Text(tr('Enviando…')),
            ),
          ],
        );
    }
  }
}
