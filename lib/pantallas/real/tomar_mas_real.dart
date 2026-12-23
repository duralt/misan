import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/acciones_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

/// «Quedan 2 números libres» (/tomar-mas/<san>): quien ya está en el san toma más.
class PantallaTomarMasReal extends StatefulWidget {
  const PantallaTomarMasReal({super.key, required this.sanId});

  final String sanId;

  @override
  State<PantallaTomarMasReal> createState() => _EstadoTomarMas();
}

class _EstadoTomarMas extends State<PantallaTomarMasReal> {
  bool _cargando = true;
  bool _tomando = false;
  String? _error;
  int? _elegida;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leer());
  }

  Future<void> _leer() async {
    if (!mounted) return;
    setState(() => _cargando = true);
    await sanesReales.cargar();
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _error = sanesReales.error;
    });
  }

  int _libres(San san) => san.numeros - san.totalNumeros;

  /// Cuántos más se pueden pedir: lo que queda, sin pasar el tope por persona ni lo que cobra una fecha.
  List<int> _cantidades(San san) {
    final int tengo = san.numerosDe(yo);
    int maximo = _libres(san);
    if (san.topeNumeros - tengo < maximo) maximo = san.topeNumeros - tengo;
    if (san.numerosPorFecha - tengo < maximo) maximo = san.numerosPorFecha - tengo;
    final List<int> r = <int>[];
    // De número en número; con medio número, también los medios.
    for (int u = 1; u <= maximo; u++) {
      if (cantidadValida(tengo + u, san.escala)) r.add(u);
    }
    return r;
  }

  Future<void> _tomar(San san, int unidades) async {
    if (_tomando) return;
    setState(() {
      _tomando = true;
      _error = null;
    });
    final NavigatorState nav = Navigator.of(context);
    final int total = san.numerosDe(yo) + unidades;
    try {
      await tomarMasReal(san.id, unidades, san.escala);
      if (!mounted) return;
      nav.pushReplacementNamed('/san/${san.id}');
      avisar(context, tr('Listo: ahora llevas {cantidadTexto}.', {'cantidadTexto': cantidadTexto(total, san.escala)}));
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      // Puede haber cambiado lo que queda.
      await sanesReales.cargar();
      if (!mounted) return;
      setState(() {
        _tomando = false;
        _elegida = null;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final San? san = sanPorId(widget.sanId);
    final bool abierto = san != null && san.porNumeros && sanesReales.estadoDe[san.id] == 'formando';
    final int libres = abierto ? _libres(san) : 0;
    final List<int> cantidades = abierto ? _cantidades(san) : const <int>[];
    final int? elegida = cantidades.length == 1 ? cantidades.first : (cantidades.contains(_elegida) ? _elegida : null);
    final List<Widget> hijos = <Widget>[];
    if (_cargando) {
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 48),
        child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
      ));
    } else if (san == null) {
      hijos.add(Text(tr('No encontramos este san.'), style: t.textTheme.bodyLarge));
    } else if (libres <= 0) {
      hijos.add(Text(tr('Ya no quedan números libres en este san.'), style: t.textTheme.bodyLarge));
    } else {
      hijos.addAll(<Widget>[
        Semantics(
          header: true,
          child: Text(
            libres <= san.escala
                ? tr('Queda {cantidadTexto} libre', {'cantidadTexto': cantidadTexto(libres, san.escala)})
                : tr('Quedan {cantidadTexto} libres', {'cantidadTexto': cantidadTexto(libres, san.escala)}),
            style: t.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        if (cantidades.isEmpty)
          Text(tr('Ya llevas lo más que se puede.'), style: t.textTheme.bodyLarge)
        else ...<Widget>[
          Text(tr('¿Cuántos más quieres?'), style: t.textTheme.bodyLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final int u in cantidades)
                ChoiceChip(
                  label: Text(cantidadSola(u, san.escala)),
                  selected: elegida == u,
                  onSelected: (bool _) => setState(() => _elegida = u),
                ),
            ],
          ),
        ],
      ]);
    }
    if (_error != null && !_cargando) {
      hijos.addAll(<Widget>[const SizedBox(height: 12), ErrorConIcono(_error!)]);
    }
    return Scaffold(
      appBar: AppBar(title: Text(san?.nombre ?? 'San'), leading: BotonVolver('/san/${widget.sanId}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: hijos),
      bottomNavigationBar: _cargando || cantidades.isEmpty
          ? null
          : BarraInferior(hijos: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: elegida == null || _tomando ? null : () => _tomar(san!, elegida),
                  child: Text(tr('Tomar')),
                ),
              ),
            ]),
    );
  }
}
