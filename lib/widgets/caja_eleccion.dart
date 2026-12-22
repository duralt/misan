import 'package:flutter/material.dart';

import '../tema.dart';

/// Una caja que se elige (0.42.0, maquetas 5 y 6): borde de color y marca cuando está elegida.
class CajaEleccion extends StatelessWidget {
  const CajaEleccion({
    super.key,
    required this.titulo,
    required this.detalle,
    required this.elegida,
    required this.alTocar,
    this.resaltado = false,
  });

  final String titulo;
  final String detalle;
  final bool elegida;

  /// El detalle en color (una fecha muy pedida).
  final bool resaltado;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: k.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: elegida ? k.primario : k.borde, width: elegida ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(titulo, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                        Text(detalle,
                            style: t.textTheme.bodySmall!.copyWith(color: resaltado ? k.primario : k.tintaSuave)),
                      ],
                    ),
                  ),
                  if (elegida) ...<Widget>[
                    const SizedBox(width: 6),
                    Icon(Icons.check_circle_rounded, color: k.primario),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
