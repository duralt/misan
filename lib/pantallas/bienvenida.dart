import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../idioma.dart';
import '../tema.dart';
import '../widgets/marca.dart';

/// Primera pantalla: el único momento de marca a pantalla completa.
class PantallaBienvenida extends StatelessWidget {
  /// Alto de los botones y la nota de abajo; el splash reserva lo mismo para que
  /// la marca quede en el mismo lugar y el fundido solo haga aparecer los botones.
  static const double altoAbajo = 204;

  const PantallaBienvenida({super.key, this.claveMarca});

  /// Para que el splash mida dónde cae la marca aquí (la copia que dibuja fuera de pantalla).
  final Key? claveMarca;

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
    final ColoresMiSan k = context.col;
    final ButtonStyle principal = FilledButton.styleFrom(
      backgroundColor: k.sobreBanda,
      foregroundColor: k.secundario,
    );
    final ButtonStyle secundario = OutlinedButton.styleFrom(
      foregroundColor: k.sobreBanda,
      side: BorderSide(color: k.sobreBandaSuave),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros,
      child: Scaffold(
        backgroundColor: k.bandaDe,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[k.bandaDe, k.bandaA],
            ),
          ),
          child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: Center(child: BloqueMarca(key: claveMarca, tam: 120))),
                const SizedBox(height: 16),
                FilledButton(
                  style: principal,
                  onPressed: () => Navigator.of(context).pushNamed('/registro'),
                  child: Text(tr('Crear mi cuenta')),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: secundario,
                  onPressed: () => Navigator.of(context).pushNamed('/entrar'),
                  child: Text(tr('Ya tengo cuenta')),
                ),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: k.sobreBanda),
                  onPressed: () => Navigator.of(context).pushNamed('/unirme'),
                  child: Text(tr('Tengo una invitación')),
                ),
                const SizedBox(height: 4),
                const SizedBox(height: 8),
                Text(
                  tr('Sin contraseñas: entras con Google, Apple o tu correo.'),
                  textAlign: TextAlign.center,
                  style: tt.labelMedium!.copyWith(color: k.sobreBandaSuave),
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
            child: Text('MiSan', style: estiloTitulo(44, color: context.col.sobreBanda)),
          ),
          const SizedBox(height: 8),
          Text(
            lemaMiSan,
            textAlign: TextAlign.center,
            style: tt.bodyLarge!.copyWith(color: context.col.sobreBandaSuave, fontSize: 18),
          ),
        ],
      ),
    );
  }
}
