import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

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
              TextButton.icon(
                onPressed: () => mostrarEnlaceReal(context, san),
                icon: const Icon(Icons.link_rounded),
                label: const Text('Invitar con el enlace'),
              ),
              if (armar || sortear)
                Row(
                  children: <Widget>[
                    if (armar)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _ocupado
                              ? null
                              : () => _hacer(() async {
                                    // Si quedó un armado a medias en el servidor, se sigue desde ahí.
                                    await buscarBorradorArmar(san);
                                    if (mounted) await Navigator.of(context).pushNamed('/armar', arguments: san);
                                    return null;
                                  }),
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

/// La hoja con el enlace de invitación de la versión conectada y «Copiar enlace».
Future<void> mostrarEnlaceReal(BuildContext context, San san) {
  final String enlace = enlaceDeInvitacion(sanesReales.claveDe[san.id] ?? '');
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext hoja) {
      final ThemeData t = Theme.of(hoja);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Invitar a ${san.nombre}', style: t.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('Mándale este enlace a cada persona. Con él ve el san y se une.',
                  style: t.textTheme.bodyMedium),
              const SizedBox(height: 12),
              Text(enlace, style: t.textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: enlace));
                  Navigator.of(hoja).pop();
                  avisar(context, 'Copiamos el enlace');
                },
                child: const Text('Copiar enlace'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Quien organiza quita a alguien que todavía no aceptó (`retirar_invitacion`).
Future<void> quitarInvitacionReal(BuildContext context, San san, Miembro m) async {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  if (fila == null) return;
  final bool? si = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text('¿Quitar a ${m.corto} del san?'),
      content: const Text('Todavía no aceptó la invitación.'),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Quitar')),
      ],
    ),
  );
  if (si != true) return;
  try {
    await retirarInvitacionReal(san.id, fila);
    if (context.mounted) avisar(context, 'Quitamos a ${m.corto}');
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
}

/// «Seguir» un san sin terminar del servidor: lo lee y abre /armar donde iba.
Future<void> seguirBorradorReal(BuildContext context, BorradorReal b) async {
  try {
    final String? sanId = await leerBorradorArmar(b.id);
    if (!context.mounted) return;
    final San? san = sanId == null ? null : sanPorId(sanId);
    if (san == null || sanesReales.estadoDe[san.id] != 'formando') {
      avisar(context, 'Ese san ya no se puede armar. Puedes borrarlo.');
      return;
    }
    await Navigator.of(context).pushNamed('/armar', arguments: san);
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
}

/// «Borrar» un san sin terminar del servidor.
Future<void> borrarBorradorConAviso(BuildContext context, BorradorReal b) async {
  try {
    await borrarBorradorReal(b.id);
    if (context.mounted) avisar(context, 'Borré “${b.nombre}”');
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
}
