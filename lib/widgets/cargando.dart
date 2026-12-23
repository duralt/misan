import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../idioma.dart';
import 'marca.dart';

/// La ronda como animación de carga: los 10 asientos de la marca giran. Una «cabeza» de acento
/// avanza un asiento cada 100 ms y detrás van llenos los últimos 4, cada vez más tenues.
/// Con las animaciones desactivadas se ve la ronda quieta y completa.
class CargandoRonda extends StatefulWidget {
  const CargandoRonda({super.key, this.tam = 72, this.texto});

  final double tam;

  /// Texto opcional debajo de la ronda.
  final String? texto;

  @override
  State<CargandoRonda> createState() => _EstadoCargandoRonda();
}

class _EstadoCargandoRonda extends State<CargandoRonda> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  bool _iniciado = false;
  bool _quieta = false;

  @override
  void initState() {
    super.initState();
    // Una vuelta: 10 asientos x 100 ms.
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool quieta = MediaQuery.disableAnimationsOf(context);
    if (_iniciado && quieta == _quieta) return;
    _iniciado = true;
    _quieta = quieta;
    if (quieta) {
      _ctl.stop();
    } else {
      _ctl.repeat();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Semantics(
      liveRegion: true,
      label: widget.texto ?? tr('Cargando'),
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Espacio arriba para el gorrito, que sale del cuadro.
            SizedBox(height: temporadaNavidad ? widget.tam * 0.26 : 0),
            MarcaMiSan(
              tam: widget.tam,
              navidad: temporadaNavidad,
              giro: _quieta ? null : _ctl,
            ),
            if (widget.texto != null) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                widget.texto!,
                textAlign: TextAlign.center,
                style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurface),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Espera simulada con la ronda girando sobre la pantalla actual. La capa solo aparece si la
/// espera pasa de 300 ms; al terminar se desvanece en 200 ms sobre lo que venga después.
/// El futuro se completa cuando termina la espera: ahí se abre la pantalla siguiente.
Future<void> cargarCon(
  BuildContext context, {
  required String mensaje,
  required Duration duracion,
}) {
  const Duration umbral = Duration(milliseconds: 300);
  const Duration fundido = Duration(milliseconds: 200);
  final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
  final Completer<void> fin = Completer<void>();
  final ValueNotifier<bool> saliendo = ValueNotifier<bool>(false);
  OverlayEntry? capa;
  Timer? mostrar;
  if (overlay != null && duracion > umbral) {
    mostrar = Timer(umbral, () {
      capa = OverlayEntry(
        builder: (BuildContext c) => _CapaCarga(mensaje: mensaje, saliendo: saliendo),
      );
      overlay.insert(capa!);
    });
  }
  Timer(duracion, () {
    mostrar?.cancel();
    final OverlayEntry? visible = capa;
    if (visible == null) {
      saliendo.dispose();
    } else {
      saliendo.value = true;
      Timer(fundido, () {
        visible.remove();
        visible.dispose();
        saliendo.dispose();
      });
    }
    fin.complete();
  });
  return fin.future;
}

class _CapaCarga extends StatelessWidget {
  const _CapaCarga({required this.mensaje, required this.saliendo});

  final String mensaje;
  final ValueListenable<bool> saliendo;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: ValueListenableBuilder<bool>(
        valueListenable: saliendo,
        builder: (BuildContext context, bool sale, Widget? hijo) => AnimatedOpacity(
          opacity: sale ? 0 : 1,
          duration: const Duration(milliseconds: 200),
          child: hijo,
        ),
        child: AbsorbPointer(
          child: Material(
            color: c.surface.withAlpha(235),
            child: Center(child: CargandoRonda(tam: 72, texto: mensaje)),
          ),
        ),
      ),
    );
  }
}

/// Esperas que ya se mostraron en esta sesión (para las que solo van «la primera vez»).
final Set<String> _esperasVistas = <String>{};

/// Abre [ruta] después de una espera simulada con la ronda girando.
/// Con [soloLaPrimeraVez], la espera se hace una vez por sesión y después se abre directo.
Future<void> abrirConEspera(
  BuildContext context,
  String ruta, {
  Object? arguments,
  required String mensaje,
  required Duration duracion,
  bool soloLaPrimeraVez = false,
}) async {
  final NavigatorState nav = Navigator.of(context);
  if (!soloLaPrimeraVez || _esperasVistas.add(ruta)) {
    await cargarCon(context, mensaje: mensaje, duracion: duracion);
    if (!context.mounted) return;
  }
  nav.pushNamed(ruta, arguments: arguments);
}
