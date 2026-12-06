import 'package:flutter/material.dart';

import '../tema.dart';

/// Barra de abajo de las cuatro pestañas raíz: Inicio, Sanes, Pagos y Perfil.
/// La usan la maqueta y el modo real: así se ven igual.
class BarraPestanas extends StatelessWidget {
  const BarraPestanas({super.key, required this.seleccionada, required this.alElegir});

  final int seleccionada;
  final ValueChanged<int> alElegir;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.col.borde)),
      ),
      child: NavigationBar(
        selectedIndex: seleccionada,
        onDestinationSelected: alElegir,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups_rounded),
            label: 'Sanes',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Pagos',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }
}
