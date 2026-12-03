import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import '../widgets/marca.dart';

/// Primera pantalla: el único momento de marca a pantalla completa.
class PantallaBienvenida extends StatelessWidget {
  /// Alto de los botones y la nota de abajo; el splash reserva lo mismo para que
  /// la marca quede en el mismo lugar y el fundido solo haga aparecer los botones.
  static const double altoAbajo = 204;

  const PantallaBienvenida({super.key});

  static const SystemUiOverlayStyle _iconosClaros = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final ButtonStyle principal = FilledButton.styleFrom(
      backgroundColor: Paleta.blanco,
      foregroundColor: Paleta.larimar,
    );
    final ButtonStyle secundario = OutlinedButton.styleFrom(
      foregroundColor: Paleta.blanco,
      side: const BorderSide(color: Paleta.sobreLarimar),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros,
      child: Scaffold(
        backgroundColor: Paleta.larimar,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[Paleta.bandaInicio, Paleta.bandaFin],
            ),
          ),
          child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Expanded(child: Center(child: BloqueMarca(tam: 120))),
                const SizedBox(height: 16),
                FilledButton(
                  style: principal,
                  onPressed: () => Navigator.of(context).pushNamed('/registro/telefono'),
                  child: const Text('Crear mi cuenta'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: secundario,
                  onPressed: () => Navigator.of(context).pushNamed('/entrar'),
                  child: const Text('Ya tengo cuenta'),
                ),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Paleta.blanco),
                  onPressed: () => Navigator.of(context).pushNamed('/unirme'),
                  child: const Text('Tengo una invitación'),
                ),
                const SizedBox(height: 4),
                const SizedBox(height: 8),
                Text(
                  'Sin contraseñas: entras con tu número y un PIN.',
                  textAlign: TextAlign.center,
                  style: tt.labelMedium!.copyWith(color: Paleta.sobreLarimar),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// Marca, «MiSan» y lema, centrados. La bienvenida y el splash dibujan lo mismo.
class BloqueMarca extends StatelessWidget {
  const BloqueMarca({super.key, this.tam = 120, this.giro});

  final double tam;

  /// Para girar los asientos en el splash.
  final Animation<double>? giro;

  @override
  Widget build(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    // clipBehavior none: el gorrito de la marca sale del cuadro y no debe recortarse.
    return SingleChildScrollView(
      clipBehavior: Clip.none,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MarcaMiSan(tam: tam, navidad: temporadaNavidad, giro: giro),
          const SizedBox(height: 24),
          Semantics(
            header: true,
            child: Text('MiSan', style: estiloTitulo(44, color: Paleta.blanco)),
          ),
          const SizedBox(height: 8),
          Text(
            lemaMiSan,
            textAlign: TextAlign.center,
            style: tt.bodyLarge!.copyWith(color: Paleta.sobreLarimar, fontSize: 18),
          ),
        ],
      ),
    );
  }
}
