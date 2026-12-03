import 'package:flutter/material.dart';
import '../tema.dart';
import 'vidrio.dart';

class BarraPestanas extends StatelessWidget {
  const BarraPestanas({super.key, this.activa = 0, this.onTap});

  final int activa;
  final void Function(int)? onTap;

  static const List<String> _nombres = <String>['Inicio', 'Sanes', 'Pagos', 'Perfil'];
  static const List<IconData> _iconos = <IconData>[
    Icons.home_rounded,
    Icons.groups_outlined,
    Icons.payments_outlined,
    Icons.person_outline_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    return Vidrio(
      radio: BorderRadius.circular(32),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < _nombres.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                label: _nombres[i],
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap?.call(i),
                  child: Container(
                    height: 56,
                    decoration: BoxDecoration(
                      color: i == activa ? const Color(0x1F0B6E4F) : const Color(0x00000000),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(_iconos[i], size: 24, color: i == activa ? Paleta.esmeralda : Paleta.secundario),
                        const SizedBox(height: 2),
                        Text(
                          _nombres[i],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: i == activa ? Paleta.esmeralda : Paleta.secundario,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
