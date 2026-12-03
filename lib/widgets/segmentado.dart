import 'package:flutter/material.dart';
import '../tema.dart';

class Segmentado extends StatelessWidget {
  const Segmentado({super.key, required this.opciones, required this.indice, required this.onCambio});

  final List<String> opciones;
  final int indice;
  final void Function(int) onCambio;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: Paleta.pista, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < opciones.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onCambio(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == indice ? Colors.white : const Color(0x00FFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: i == indice
                        ? const <BoxShadow>[
                            BoxShadow(color: Color(0x14111418), blurRadius: 4, offset: Offset(0, 1)),
                          ]
                        : const <BoxShadow>[],
                  ),
                  child: Text(
                    opciones[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: i == indice ? FontWeight.w600 : FontWeight.w500,
                      color: Paleta.texto,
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
