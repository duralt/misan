import 'package:flutter/material.dart';

/// Selector de secciones a lo ancho que usan los cuatro detalles de un san (oficina, familiar,
/// Contabilidad y barrio): AppBar, resumen, este selector y después el contenido.
class SelectorSecciones extends StatelessWidget {
  const SelectorSecciones({
    super.key,
    required this.etiquetas,
    required this.actual,
    required this.alElegir,
  });

  final List<String> etiquetas;
  final int actual;
  final ValueChanged<int> alElegir;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: SegmentedButton<int>(
        segments: <ButtonSegment<int>>[
          for (int i = 0; i < etiquetas.length; i++)
            ButtonSegment<int>(value: i, label: Text(etiquetas[i])),
        ],
        selected: <int>{actual},
        showSelectedIcon: false,
        onSelectionChanged: (Set<int> s) => alElegir(s.first),
      ),
    );
  }
}
