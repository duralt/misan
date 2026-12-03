import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tema.dart';
import '../widgets/marca.dart';

/// Primera pantalla: el único momento de marca a pantalla completa.
class PantallaBienvenida extends StatelessWidget {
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
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          MarcaMiSan(tam: 72, navidad: temporadaNavidad),
                          const SizedBox(height: 24),
                          const _RondaClara(),
                          const SizedBox(height: 24),
                          Semantics(
                            header: true,
                            child: Text(
                              'MiSan',
                              style: tt.headlineSmall!.copyWith(
                                color: Paleta.blanco,
                                fontSize: 44,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.8,
                                height: 1.1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'La libreta de tu san. El dinero va de banco a banco; aquí queda constancia.',
                            style: tt.bodyLarge!.copyWith(
                              color: Paleta.sobreLarimar,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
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
                Text(
                  'Entras con tu número y un PIN; no hay contraseñas que recordar.',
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

/// La ronda sobre larimar: seis asientos claros que se llenan de izquierda a derecha.
class _RondaClara extends StatefulWidget {
  const _RondaClara();

  @override
  State<_RondaClara> createState() => _EstadoRondaClara();
}

class _EstadoRondaClara extends State<_RondaClara> with SingleTickerProviderStateMixin {
  static const int _n = 6;
  late final AnimationController _ctl;
  bool _iniciado = false;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: Duration(milliseconds: 300 + 25 * _n));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctl.value = 1;
    } else {
      _ctl.forward();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  double _avance(int i) {
    const double total = 300 + 25.0 * _n;
    return Interval(25.0 * i / total, (25.0 * i + 300) / total, curve: Curves.easeOutExpo)
        .transform(_ctl.value);
  }

  Widget _asiento(int numero, double t) {
    // 1 y 2 ya recibieron (claro lleno), 3 es el próximo (coral), el resto aún espera.
    Color relleno;
    Color borde;
    Color texto;
    if (numero <= 2) {
      relleno = Paleta.sobreLarimar;
      borde = Paleta.sobreLarimar;
      texto = Paleta.larimarClaroTexto;
    } else if (numero == 3) {
      relleno = Paleta.coralFondo;
      borde = Paleta.coralFondo;
      texto = Paleta.coral;
    } else {
      relleno = Paleta.larimar;
      borde = Paleta.sobreLarimar;
      texto = Paleta.sobreLarimar;
    }
    final Color vacio = Paleta.larimarBanda;
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(vacio, relleno, t),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Color.lerp(Paleta.contorno, borde, t)!, width: numero == 3 ? 2 : 1.5),
      ),
      child: Text(
        '$numero',
        softWrap: false,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Color.lerp(Paleta.sobreLarimar, texto, t),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'La ronda de un san: seis turnos',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints cons) {
            final double hueco = ((cons.maxWidth - _n * 40) / (_n - 1)).clamp(4.0, 12.0).toDouble();
            return AnimatedBuilder(
              animation: _ctl,
              builder: (BuildContext context, Widget? _) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (int i = 0; i < _n; i++) ...<Widget>[
                      if (i > 0)
                        Container(width: hueco, height: 1.5, color: Paleta.larimarBanda),
                      _asiento(i + 1, _avance(i)),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
