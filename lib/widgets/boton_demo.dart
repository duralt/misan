import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Una acción de demostración que una pantalla ofrece mientras está abierta.
class AccionDemo {
  const AccionDemo({
    required this.id,
    required this.titulo,
    required this.detalle,
    required this.alTocar,
    this.ruta,
  });

  /// La ruta de la pantalla que la ofrece: solo se lista si esa pantalla está de verdad al frente.
  final Route<dynamic>? ruta;

  final String id;
  final String titulo;
  final String detalle;
  final VoidCallback alTocar;
}

/// Las rutas abiertas, de abajo hacia arriba (lo llena el observador de la app).
class RastroDeRutas extends NavigatorObserver {
  final List<Route<dynamic>> pila = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pila.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pila.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => pila.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final int i = oldRoute == null ? -1 : pila.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      pila[i] = newRoute;
    } else if (newRoute != null) {
      pila.add(newRoute);
    }
  }

  /// Si [ruta] es la pantalla que está justo debajo de [demostracion] (o la de arriba si Demostración
  /// no está abierta). Sin rastro (pruebas sueltas) se muestra todo.
  bool alFrente(Route<dynamic>? ruta, Route<dynamic>? demostracion) {
    if (ruta == null || pila.isEmpty || !pila.contains(ruta)) return true;
    final int d = demostracion == null ? -1 : pila.indexOf(demostracion);
    final int debajo = d > 0 ? d - 1 : (d == 0 ? -1 : pila.length - 1);
    return debajo >= 0 && pila[debajo] == ruta;
  }
}

/// El rastro de la app.
final RastroDeRutas rastroDeRutas = RastroDeRutas();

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

  Route<dynamic>? _ruta;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ruta = ModalRoute.of(context);
    // Una pestaña escondida (IndexedStack apaga sus relojes) no ofrece su acción. Si la pantalla
    // entera quedó tapada por otra (Demostración, por ejemplo), se deja como estaba.
    if (TickerMode.of(context)) {
      _poner();
    } else if (_ruta?.isCurrent ?? true) {
      _quitar();
    }
  }

  void _quitar() {
    final AccionDemo? puesta = _puesta;
    _puesta = null;
    scheduleMicrotask(() {
      accionesDemo.value = accionesDemo.value.where((AccionDemo a) => a != puesta).toList();
    });
  }

  /// Se ofrece al terminar el cuadro: avisar a Demostración durante la construcción no se puede.
  void _poner() {
    final AccionDemo nueva = AccionDemo(
      id: widget.id,
      titulo: widget.titulo,
      detalle: widget.detalle,
      alTocar: widget.alTocar,
      ruta: _ruta,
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
    if (_puesta != null) _poner();
  }

  @override
  void dispose() {
    _quitar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
