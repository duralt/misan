import 'package:flutter/material.dart';

import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/barra_pestanas.dart';
import 'inicio.dart';
import 'pagos.dart';
import 'perfil.dart';
import 'sanes.dart';

/// Pantalla con la barra de navegación inferior: Inicio, Sanes, Pagos y Perfil.
class PantallaPrincipal extends StatefulWidget {
  const PantallaPrincipal({super.key, this.pestana = 0});

  final int pestana;

  @override
  State<PantallaPrincipal> createState() => _EstadoPantallaPrincipal();
}

class _EstadoPantallaPrincipal extends State<PantallaPrincipal> {
  late int _actual;

  @override
  void initState() {
    super.initState();
    _actual = widget.pestana.clamp(0, 3).toInt();
    // Si un san sin terminar guardado no se pudo abrir, se dice una vez.
    final String? descartado = sinTerminar.tomarAvisoDeDescarte();
    if (descartado != null) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) avisar(context, descartado);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _actual,
        children: <Widget>[
          PantallaInicio(alPerfil: () {
            ocultarAviso();
            setState(() => _actual = 3);
          }),
          const PantallaSanes(),
          const PantallaPagos(),
          const PantallaPerfil(),
        ],
      ),
      bottomNavigationBar: BarraPestanas(
        seleccionada: _actual,
        alElegir: (int i) {
          ocultarAviso();
          setState(() => _actual = i);
        },
      ),
    );
  }
}
