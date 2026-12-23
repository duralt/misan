import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../idioma.dart';
import '../widgets/cargando.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/entrada.dart' show correoDeMuestra, mostrarHojaProveedor;
import '../widgets/teclado.dart';

/// Cómo entró la persona. Si no se sabe, la maqueta supone Google (igual que Perfil).
String viaDeEntrada() => estado.registro.via.isEmpty ? 'Google' : estado.registro.via;

/// El mensaje de un PIN equivocado con los [quedan] intentos que sobran (0 = sin intentos).
/// Sin intentos, el camino depende de cómo se registró la persona: nada de SMS.
String textoPinIncorrecto(int quedan, {String? via}) {
  if (quedan <= 0) {
    switch (via ?? viaDeEntrada()) {
      case 'Correo':
        return tr('Por seguridad, entra con un código que te llega a tu correo.');
      case 'Apple':
        return tr('Por seguridad, entra otra vez con Apple.');
      default:
        return tr('Por seguridad, entra otra vez con Google.');
    }
  }
  if (quedan == 1) return tr('Ese PIN no es. Te queda 1 intento.');
  return tr('Ese PIN no es. Te quedan {quedan} intentos.', {'quedan': quedan});
}

/// «¿Olvidaste tu PIN?» y «Recibir un código»: el mismo camino que cuando se acaban los intentos
/// (código al correo, o entrar otra vez con Google o Apple) y después se crea un PIN nuevo.
Future<void> olvidarPin(BuildContext context) async {
  final NavigatorState nav = Navigator.of(context);
  final String via = viaDeEntrada();
  if (via == 'Correo') {
    if (estado.registro.correoEntrada.isEmpty) {
      estado.registro.correoEntrada = correoDeMuestra('Correo'); // idiomas: no
    }
    await nav.pushNamed('/entrar/olvide');
    return;
  }
  final bool? sigue = await mostrarHojaProveedor(context, via);
  if (sigue == true) await nav.pushNamed('/entrar/pin-nuevo');
}

/// Pantalla de bloqueo: PIN de 6 dígitos o huella. En la maqueta cualquier PIN abre,
/// salvo 000000.
class PantallaBloqueo extends StatefulWidget {
  const PantallaBloqueo({super.key, this.entrando = false});

  /// Viene de «Ya tengo cuenta»: al abrir se va a Inicio. Si no, vuelve a donde estaba.
  final bool entrando;

  @override
  State<PantallaBloqueo> createState() => _EstadoPantallaBloqueo();
}

class _EstadoPantallaBloqueo extends State<PantallaBloqueo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _temblor;
  Timer? _huella;
  String _pin = '';
  bool _verificando = false;
  bool _incorrecto = false;

  /// PIN equivocados. Con 5 se acaban los intentos.
  int _errores = 0;
  static const int _intentos = 5;

  bool get _sinIntentos => _errores >= _intentos;

  Miembro get _yo => yo;

  @override
  void initState() {
    super.initState();
    _temblor = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  }

  @override
  void dispose() {
    _huella?.cancel();
    _temblor.dispose();
    super.dispose();
  }

  Future<void> _abrir() async {
    final NavigatorState nav = Navigator.of(context);
    if (!_verificando) setState(() => _verificando = true);
    await cargarCon(context,
        mensaje: tr('Entrando…'), duracion: const Duration(milliseconds: 800));
    if (!mounted) return;
    if (widget.entrando || !nav.canPop()) {
      nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    } else {
      nav.pop();
    }
  }

  void _digito(String d) {
    if (_verificando || _sinIntentos || _pin.length >= 6) return;
    setState(() {
      _incorrecto = false;
      _pin += d;
    });
    if (_pin.length < 6) return;
    if (_pin == '000000') {
      setState(() {
        _pin = '';
        _incorrecto = true;
        _errores++;
      });
      if (MediaQuery.disableAnimationsOf(context)) {
        _temblor.value = 0;
      } else {
        _temblor.forward(from: 0);
      }
      HapticFeedback.mediumImpact();
    } else {
      _abrir();
    }
  }

  void _borrar() {
    if (_verificando || _pin.isEmpty) return;
    setState(() {
      _incorrecto = false;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  void _usarHuella() {
    if (_verificando) return;
    setState(() {
      _verificando = true;
      _incorrecto = false;
      _pin = '';
    });
    _huella = Timer(const Duration(milliseconds: 600), () {
      if (mounted) _abrir();
    });
  }

  void _olvido() => olvidarPin(context);

  Widget _mensaje(TextTheme tt) {
    final ColoresMiSan k = context.col;
    if (_verificando) {
      return Text(tr('Verificando…'), style: tt.bodyMedium!.copyWith(color: k.sobreBandaSuave));
    }
    if (_incorrecto || _sinIntentos) {
      return Semantics(
        liveRegion: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline_rounded, size: 18, color: k.sobreBanda),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                textoPinIncorrecto(_intentos - _errores),
                textAlign: TextAlign.center,
                style: tt.bodyMedium!
                    .copyWith(color: k.sobreBanda, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    return Text(tr('Escribe tu PIN'), style: tt.bodyMedium!.copyWith(color: k.sobreBandaSuave));
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final String nombre = _yo.nombre.split(' ').first;
    final ColoresMiSan k = context.col;
    return PopScope(
      canPop: widget.entrando,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Color(0x00000000),
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Color(0x00000000),
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarContrastEnforced: false,
        ),
        child: Scaffold(
          backgroundColor: k.bandaDe,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (estado.avatarYo != null)
                      AvatarGlifo(estado.avatarYo!, tam: 64)
                    else
                    ExcludeSemantics(
                      child: Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: k.bandaA,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _yo.iniciales,
                          style: tt.titleLarge!.copyWith(fontFamily: familiaLetra, color: k.sobreBanda, fontSize: 22),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(
                        tr('Hola, {nombre}', {'nombre': nombre}),
                        style: tt.titleLarge!.copyWith(color: k.sobreBanda),
                      ),
                    ),
                    const SizedBox(height: 16),
                    AnimatedBuilder(
                      animation: _temblor,
                      builder: (BuildContext context, Widget? hijo) {
                        // Tiembla de lado a lado y se aquieta al terminar.
                        final double dx =
                            math.sin(_temblor.value * math.pi * 6) * 12 * (1 - _temblor.value);
                        return Transform.translate(offset: Offset(dx, 0), child: hijo);
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          PuntosPin(llenos: _pin.length),
                          const SizedBox(height: 12),
                          SizedBox(height: 40, child: Center(child: _mensaje(tt))),
                          const SizedBox(height: 8),
                          TecladoPin(
                            activo: !_sinIntentos,
                            alDigito: _digito,
                            alBorrar: _borrar,
                            alHuella: _usarHuella,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_sinIntentos)
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: k.sobreBanda,
                          foregroundColor: k.bandaDe,
                        ),
                        onPressed: _olvido,
                        child: Text(tr('Recibir un código')),
                      )
                    else if (_errores >= 2)
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: k.bandaA,
                          foregroundColor: k.sobreBanda,
                        ),
                        onPressed: _olvido,
                        child: Text(tr('¿Olvidaste tu PIN?')),
                      )
                    else
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: k.sobreBanda),
                        onPressed: _olvido,
                        child: Text(tr('¿Olvidaste tu PIN?')),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
