import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Una acción de demostración que una pantalla ofrece mientras está abierta.
class AccionDemo {
  const AccionDemo({required this.id, required this.titulo, required this.detalle, required this.alTocar});

  final String id;
  final String titulo;
  final String detalle;
  final VoidCallback alTocar;
}

/// Las acciones de demostración de las pantallas abiertas. Solo existen en la maqueta y se ven
/// únicamente en Perfil › Demostración; ninguna pantalla real las dibuja.
final ValueNotifier<List<AccionDemo>> accionesDemo = ValueNotifier<List<AccionDemo>>(<AccionDemo>[]);

/// No dibuja nada: mientras está montado, ofrece su acción en Perfil › Demostración.
class DemoDePantalla extends StatefulWidget {
  const DemoDePantalla({
    super.key,
    required this.id,
    required this.titulo,
    required this.detalle,
    required this.alTocar,
  });

  final String id;
  final String titulo;
  final String detalle;
  final VoidCallback alTocar;

  @override
  State<DemoDePantalla> createState() => _EstadoDemoDePantalla();
}

class _EstadoDemoDePantalla extends State<DemoDePantalla> {
  AccionDemo? _puesta;

  @override
  void initState() {
    super.initState();
    _poner();
  }

  /// Se ofrece al terminar el cuadro: avisar a Demostración durante la construcción no se puede.
  void _poner() {
    final AccionDemo nueva = AccionDemo(
      id: widget.id,
      titulo: widget.titulo,
      detalle: widget.detalle,
      alTocar: widget.alTocar,
    );
    final AccionDemo? vieja = _puesta;
    _puesta = nueva;
    scheduleMicrotask(() {
      accionesDemo.value = <AccionDemo>[
        ...accionesDemo.value.where((AccionDemo a) => a.id != nueva.id && a != vieja),
        nueva,
      ];
    });
  }

  @override
  void didUpdateWidget(covariant DemoDePantalla viejo) {
    super.didUpdateWidget(viejo);
    _poner();
  }

  @override
  void dispose() {
    final AccionDemo? puesta = _puesta;
    scheduleMicrotask(() {
      accionesDemo.value = accionesDemo.value.where((AccionDemo a) => a != puesta).toList();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
