import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';

/// Banda larimar hondo de las cuatro pestañas raíz: título 28 y una línea secundaria.
class BandaPestana extends StatelessWidget {
  const BandaPestana({
    super.key,
    required this.titulo,
    required this.subtitulo,
    this.acciones = const <Widget>[],
    this.inicio,
  });

  final String titulo;
  final String subtitulo;
  final List<Widget> acciones;

  /// Pieza a la izquierda del título (la marca de MiSan en Inicio), alineada arriba.
  final Widget? inicio;

  /// Iconos claros arriba (la banda siempre es oscura); abajo, según el modo.
  static SystemUiOverlayStyle _iconosClaros(Brightness modo) => SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: const Color(0x00000000),
        systemNavigationBarIconBrightness:
            modo == Brightness.dark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      );

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final ColoresMiSan k = context.col;
    final double arriba = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros(Theme.of(context).brightness),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[k.bandaDe, k.bandaA],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, arriba + 16, 16, 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (inicio != null) ...<Widget>[
                inicio!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(
                        titulo,
                        style: tt.headlineSmall!.copyWith(color: k.sobreBanda),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitulo,
                      style: tt.bodyMedium!.copyWith(color: k.sobreBandaSuave),
                    ),
                  ],
                ),
              ),
              ...acciones,
            ],
          ),
        ),
      ),
    );
  }
}
