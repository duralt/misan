import 'package:flutter/material.dart';
import '../tema.dart';

enum TipoChip { exito, aviso, peligro, neutro, solido }

class ChipEstado extends StatelessWidget {
  const ChipEstado(this.texto, {super.key, this.tipo = TipoChip.neutro});

  final String texto;
  final TipoChip tipo;

  @override
  Widget build(BuildContext context) {
    Color fondo = Paleta.neutroFondo;
    Color fg = Paleta.neutroTexto;
    switch (tipo) {
      case TipoChip.exito:
        fondo = Paleta.exitoFondo;
        fg = Paleta.esmeralda;
        break;
      case TipoChip.aviso:
        fondo = Paleta.avisoFondo;
        fg = Paleta.avisoTexto;
        break;
      case TipoChip.peligro:
        fondo = Paleta.peligroFondo;
        fg = Paleta.peligroTexto;
        break;
      case TipoChip.solido:
        fondo = Paleta.esmeralda;
        fg = Colors.white;
        break;
      case TipoChip.neutro:
        fondo = Paleta.neutroFondo;
        fg = Paleta.neutroTexto;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Text(
        texto,
        maxLines: 1,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
