import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../datos.dart';
import '../../real/acciones_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/grupo.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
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

/// La hoja «Invitar» de quien organiza: el enlace personal de cada persona invitada (con
/// `invitaciones_del_san`), cómo va cada quien y el enlace general para los sanes de entrar solos.
Future<void> mostrarEnlaceReal(BuildContext context, San san) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaInvitar(san: san, avisarEn: context),
  );
}

void _copiar(BuildContext context, String enlace, String aviso) {
  Clipboard.setData(ClipboardData(text: enlace));
  avisar(context, aviso);
}

class _HojaInvitar extends StatefulWidget {
  const _HojaInvitar({required this.san, required this.avisarEn});

  final San san;
  final BuildContext avisarEn;

  @override
  State<_HojaInvitar> createState() => _EstadoHojaInvitar();
}

class _EstadoHojaInvitar extends State<_HojaInvitar> {
  Map<String, String>? _codigos;
  String? _error;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    try {
      final Map<String, String> c = await codigosDelSan(widget.san.id);
      if (mounted) setState(() => _codigos = c);
    } on ErrorDeServidor catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  static String _estadoTexto(String estado) {
    switch (estado) {
      case 'activo':
        return 'Aceptó';
      case 'rechazo':
        return 'No aceptó';
      case 'salio':
        return 'Salió';
      default:
        return 'Invitación sin responder';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final San san = widget.san;
    final List<({String fila, String nombre, String estado})> gente = sanesReales.genteDe(san.id);
    final String general = enlaceDeInvitacion(sanesReales.claveDe[san.id] ?? '');
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Text('Invitar a ${san.nombre}', style: t.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('Cada persona invitada tiene su enlace: mándaselo solo a ella.', style: t.textTheme.bodyMedium),
          if (_error != null) ErrorConIcono(_error!),
          if (_codigos == null && _error == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          Grupo(margen: const EdgeInsets.only(top: 12), hijos: <Widget>[
            if (gente.isEmpty)
              const Fila(titulo: 'Todavía no hay nadie invitado', subtitulo: 'Agrega a la gente en «Armar».'),
            for (final ({String fila, String nombre, String estado}) g in gente)
              Fila(
                titulo: g.nombre,
                subtitulo: _estadoTexto(g.estado),
                pie: g.estado == 'invitado' && _codigos?[g.fila] != null
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: const Icon(Icons.link_rounded),
                          label: const Text('Compartir su enlace'),
                          onPressed: () {
                            final String enlace = enlacePersonal(_codigos![g.fila]!);
                            Navigator.of(context).pop();
                            _copiar(widget.avisarEn, enlace, 'Copiamos el enlace de ${g.nombre}');
                          },
                        ),
                      )
                    : null,
              ),
          ]),
          const SizedBox(height: 16),
          Text('Enlace general (solo si el san deja entrar con la clave):', style: t.textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(general, style: t.textTheme.bodyMedium),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _copiar(widget.avisarEn, general, 'Copiamos el enlace');
            },
            child: const Text('Copiar enlace general'),
          ),
        ],
      ),
    );
  }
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
