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

  static const SystemUiOverlayStyle _iconosClaros = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final double arriba = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[Paleta.bandaInicio, Paleta.bandaFin],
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
                        style: tt.headlineSmall!.copyWith(color: Paleta.blanco),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitulo,
                      style: tt.bodyMedium!.copyWith(color: Paleta.sobreLarimar),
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
