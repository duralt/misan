import 'package:flutter/material.dart';

import '../idioma.dart';
import '../tema.dart';

/// Barra de abajo de las cuatro pestañas raíz: Inicio, Sanes, Pagos y Perfil.
/// La usan la maqueta y el modo real: así se ven igual.
class BarraPestanas extends StatelessWidget {
  const BarraPestanas({super.key, required this.seleccionada, required this.alElegir, this.puntoEnPerfil = false});

  final int seleccionada;

  /// Un punto pequeño sobre el ícono de Perfil (hay algo pendiente que revisar).
  final bool puntoEnPerfil;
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
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: tr('Inicio'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.groups_outlined),
            selectedIcon: const Icon(Icons.groups_rounded),
            label: tr('Sanes'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long_rounded),
            label: tr('Pagos'),
          ),
          NavigationDestination(
            icon: _conPunto(context, const Icon(Icons.person_outline_rounded)),
            selectedIcon: _conPunto(context, const Icon(Icons.person_rounded)),
            label: tr('Perfil'),
          ),
        ],
      ),
    );
  }

  Widget _conPunto(BuildContext context, Widget icono) {
    if (!puntoEnPerfil) return icono;
    return Semantics(
      label: tr('Hay algo pendiente en Administración'),
      child: Stack(clipBehavior: Clip.none, children: <Widget>[
        icono,
        Positioned(
          top: -2,
          right: -3,
          child: Container(
            key: const ValueKey<String>('punto-perfil'),
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: context.col.acento, shape: BoxShape.circle),
          ),
        ),
      ]),
    );
  }
}
