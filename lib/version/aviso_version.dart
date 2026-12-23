import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../idioma.dart';
import 'pagina.dart';
import 'version.dart';

/// Avisa cuando hay una versión nueva publicada. Lee `ahora.json` (al lado de index.html) al
/// arrancar, cada 5 minutos y cada vez que la pestaña vuelve a estar a la vista, siempre con
/// `?t=<milisegundos>` para que no venga de una caché. Si la versión publicada no es la
/// compilada, sale la banda «Hay una versión nueva de MiSan.» con «Actualizar». Nunca recarga
/// sola. Si no se puede leer (sin red, 404 o mal escrito), no enseña nada.
class AvisoDeVersion extends ChangeNotifier {
  Future<String?> Function(String ruta) _leer = leerTextoFresco;
  void Function() _recargar = recargarPagina;
  Timer? _reloj;
  bool _hayNueva = false;

  /// La banda está a la vista.
  bool get hayNueva => _hayNueva;

  /// Para las pruebas: otro lector y otra forma de recargar, y sin banda.
  void usarParaPruebas({
    required Future<String?> Function(String ruta) leer,
    void Function()? recargar,
  }) {
    _leer = leer;
    _recargar = recargar ?? () {};
    _hayNueva = false;
    notifyListeners();
  }

  /// Arranca: lee ya, cada 5 minutos y al volver a la pestaña. Lo llama `main()`.
  void empezar() {
    revisar();
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(minutes: 5), (_) => revisar());
    alVolverALaVista(revisar);
  }

  /// Lee la versión publicada una vez.
  Future<void> revisar() async {
    final String ruta = 'ahora.json?t=${DateTime.now().millisecondsSinceEpoch}';
    String? texto;
    try {
      texto = await _leer(ruta);
    } catch (_) {
      return;
    }
    if (texto == null) return;
    Object? datos;
    try {
      datos = jsonDecode(texto);
    } catch (_) {
      return;
    }
    if (datos is! Map) return;
    final Object? publicada = datos['version'];
    if (publicada is! String || publicada.trim().isEmpty) return;
    final bool nueva = publicada.trim() != versionCompilada;
    if (nueva != _hayNueva) {
      _hayNueva = nueva;
      notifyListeners();
    }
  }

  /// El botón «Actualizar».
  void actualizar() => _recargar();
}

/// El aviso de versión de la app (maqueta y versión conectada).
final AvisoDeVersion avisoDeVersion = AvisoDeVersion();

/// Pone la banda de versión nueva arriba de [child], empujándolo hacia abajo (no tapa nada).
class ConBandaDeVersion extends StatelessWidget {
  const ConBandaDeVersion({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: avisoDeVersion,
      builder: (BuildContext context, Widget? _) {
        if (!avisoDeVersion.hayNueva) return child;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const BandaDeVersion(),
            Expanded(
              child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
            ),
          ],
        );
      },
    );
  }
}

/// «Hay una versión nueva de MiSan.» con el botón «Actualizar».
class BandaDeVersion extends StatelessWidget {
  const BandaDeVersion({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    return Material(
      color: c.inverseSurface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    tr('Hay una versión nueva de MiSan.'),
                    style: tt.bodyMedium!.copyWith(color: c.onInverseSurface),
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: c.inversePrimary),
                onPressed: avisoDeVersion.actualizar,
                child: Text(tr('Actualizar')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
