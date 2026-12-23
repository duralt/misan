import 'package:flutter/material.dart';

import '../datos.dart' show Moneda;
import '../idioma.dart';

/// Lo que se dice al elegir dólares.
String get textoTodoEnDolares => tr('Todos pagan y cobran en dólares. MiSan no convierte monedas.');

/// Los montos que se sugieren para la cuota en cada moneda.
List<int> montosSugeridos(Moneda m) => m == Moneda.usd ? const <int>[50, 100, 200, 500] : const <int>[500, 1000, 2000, 5000];

/// «RD$ Pesos | US$ Dólares» (0.44.0): el mismo control en la pregunta de la cuota y en la calculadora. Para el lector
/// de pantalla cada opción se llama «Pesos» o «Dólares» y la marcada va como seleccionada.
class SelectorMoneda extends StatelessWidget {
  const SelectorMoneda({super.key, required this.moneda, required this.alCambiar});

  final Moneda moneda;
  final ValueChanged<Moneda> alCambiar;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          for (final Moneda m in Moneda.values) Expanded(child: _opcion(context, m)),
        ],
      ),
    );
  }

  Widget _opcion(BuildContext context, Moneda m) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool elegida = m == moneda;
    final Color letra = elegida ? c.surface : c.onSurface;
    final String nombre = '${m.palabra[0].toUpperCase()}${m.palabra.substring(1)}';
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: elegida,
      label: nombre,
      onTap: () => alCambiar(m),
      excludeSemantics: true,
      child: Material(
        key: ValueKey<String>('moneda-${m.codigo}'),
        color: elegida ? c.onSurface : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => alCambiar(m),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(m.simbolo, style: t.textTheme.titleMedium!.copyWith(color: letra, fontWeight: FontWeight.w700)),
                  Text(nombre, style: t.textTheme.bodySmall!.copyWith(color: letra)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «En dólares · US$», bajo el nombre del san donde lo lee alguien que todavía no está en él. En pesos no se pone.
class PastillaDolares extends StatelessWidget {
  const PastillaDolares({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: c.onSurface, borderRadius: BorderRadius.circular(999)),
        child: Text(tr('En dólares · {simbolo}', {'simbolo': Moneda.usd.simbolo}),
            style: t.textTheme.labelLarge!.copyWith(color: c.surface, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
