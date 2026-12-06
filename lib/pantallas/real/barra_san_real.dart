import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../real/acciones_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../comprobar.dart';

/// Modo real: lo que hace quien organiza con un san que se está armando, debajo de la pantalla
/// del san: «Armar» (por números), «Sortear» (si se sortea en la app) y «Empezar el san».
/// Cada botón es UNA llamada al servidor; si se niega, se enseña su mensaje. Nulo si no toca.
Widget? barraDeSanReal(San san) {
  if (!puedeOrganizar(san) || sanesReales.estadoDe[san.id] != 'formando') return null;
  return _BarraSanReal(san: san);
}

class _BarraSanReal extends StatefulWidget {
  const _BarraSanReal({required this.san});

  final San san;

  @override
  State<_BarraSanReal> createState() => _EstadoBarraSanReal();
}

class _EstadoBarraSanReal extends State<_BarraSanReal> {
  bool _ocupado = false;

  Future<void> _hacer(Future<String?> Function() accion) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final String? aviso = await accion();
      if (mounted && aviso != null) avisar(context, aviso);
    } on ErrorDeServidor catch (e) {
      if (mounted) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _empezar() async {
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('¿Empezar el san?'),
        content: const Text('Ya no se podrá armar ni sortear otra vez.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Empezar')),
        ],
      ),
    );
    if (si != true) return;
    await _hacer(() async {
      await activarSanReal(widget.san.id);
      return 'El san empezó';
    });
  }

  @override
  Widget build(BuildContext context) {
    final San san = widget.san;
    final bool armar = san.porNumeros && !san.seRifa;
    final bool sortear = san.orden == OrdenSan.sorteo;
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (armar || sortear)
                Row(
                  children: <Widget>[
                    if (armar)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _ocupado ? null : () => Navigator.of(context).pushNamed('/armar', arguments: san),
                          child: const Text('Armar'),
                        ),
                      ),
                    if (armar && sortear) const SizedBox(width: 8),
                    if (sortear)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _ocupado
                              ? null
                              : () => _hacer(() async {
                                    final String clave = await sortearReal(san.id);
                                    return 'Listo: se sortearon las fechas · clave $clave';
                                  }),
                          child: const Text('Sortear'),
                        ),
                      ),
                  ],
                ),
              if (armar || sortear) const SizedBox(height: 8),
              FilledButton(
                onPressed: _ocupado ? null : _empezar,
                child: const Text('Empezar el san'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// «Cómo se comprueba» en el modo real: lo que guarda el servidor (`ver_sorteo` y `repetir_sorteo`).
Future<void> comprobarSorteoDeSanReal(BuildContext context, String sanId) async {
  try {
    final ({String clave, int entraron, int fuera, RepeticionSorteo repeticion}) c = await comprobarSorteoReal(sanId);
    if (!context.mounted) return;
    await mostrarComoSeComprueba(
      context,
      clave: c.clave,
      cifras: cifrasDelSorteo(c.entraron, c.fuera),
      repetir: () => c.repeticion,
    );
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
}
