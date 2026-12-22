import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../real/cambios_reales.dart';
import '../../real/pagos_reales.dart' show LibroReal;
import '../../real/sanes_reales.dart';
import '../../servidor/modo.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import 'pagos_real.dart' show fechaIdReal;

/// El primer nombre.
String _corto(String n) => n.trim().split(' ').first;

/// «vie 18 dic».
String _dia(DateTime? d) => d == null ? '' : fechaCorta(d);

/// «Viernes 18 de diciembre de 2026».
String _diaLargo(DateTime d) => '${fechaLarga(d)} de ${d.year}';

/// Qué pasa después de «Pedir el cambio» con [b]: [otro] y [organiza] son como se nombran esas dos personas.
String explicacionDeCambio(String sanId, TurnoParaCambiar b, {required String otro, required String organiza}) {
  final LibroReal l = sanesReales.libro;
  final String? fila = l.filaOrganiza(sanId);
  if (l.esSinAppFila(b.miembroId)) return '$otro no tiene la app: lo aprueba quien organiza ($organiza).';
  final bool soyYo = fila != null && l.misFilas.contains(fila);
  if (soyYo || fila == b.miembroId) return 'Le pediremos a $otro que acepte.';
  return 'Le pediremos a $otro que acepte. Después lo aprueba quien organiza ($organiza).';
}

/// Los turnos míos que todavía no llegan: sus posiciones en la lista de fechas del san.
List<int> misTurnosPorVenir(San san) {
  final DateTime h = DateTime(hoy.year, hoy.month, hoy.day);
  final List<DateTime> fechas = san.fechasCobro;
  final List<int> r = <int>[];
  for (int i = 0; i < fechas.length && i < san.cobros.length; i++) {
    final DateTime f = DateTime(fechas[i].year, fechas[i].month, fechas[i].day);
    if (f.isAfter(h) && san.cobros[i].any((Cobro c) => c.miembro == yo)) r.add(i);
  }
  return r;
}

/// Las entradas de «Cambiar mi turno» salen solo si el san anda y el servidor tiene las funciones.
bool puedoOfrecerCambio(San san) =>
    modoReal && cambiosReales.disponible == true && sanesReales.estadoDe[san.id] == 'activo' && misTurnosPorVenir(san).isNotEmpty;

/// «Cambiar mi turno» en la tarjeta de mi cobro de la fecha [indice].
class EnlaceCambiarMiTurno extends StatelessWidget {
  const EnlaceCambiarMiTurno({super.key, required this.san, required this.indice});

  final San san;
  final int indice;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cambiosReales,
      builder: (BuildContext context, Widget? _) {
        if (!puedoOfrecerCambio(san) || !misTurnosPorVenir(san).contains(indice)) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => mostrarCambiarTurno(context, san, indice),
            child: const Text('Cambiar mi turno'),
          ),
        );
      },
    );
  }
}

/// «Tu fecha de cobro» en la tarjeta de mi cobro de la fecha [indice]: el camino de vuelta a lo que salió en la
/// rifa mientras el san (por números, con sorteo) se arma y todavía no hay «Cambiar mi turno».
class EnlaceTuFechaDeCobro extends StatelessWidget {
  const EnlaceTuFechaDeCobro({super.key, required this.san, required this.indice});

  final San san;
  final int indice;

  @override
  Widget build(BuildContext context) {
    final bool sale = modoReal &&
        san.porNumeros &&
        san.orden == OrdenSan.sorteo &&
        sanesReales.estadoDe[san.id] == 'formando' &&
        indice < san.cobros.length &&
        san.cobros[indice].any((Cobro c) => c.miembro == yo);
    if (!sale) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: () => Navigator.of(context).pushNamed('/mi-fecha/${san.id}'),
        child: const Text('Tu fecha de cobro'),
      ),
    );
  }
}

/// «Cambiar de turno» del menú ⋮: si tengo un solo turno por venir va directo; si tengo varios, primero elijo.
Future<void> cambiarDeTurnoDesdeMenu(BuildContext context, San san) async {
  final List<int> mios = misTurnosPorVenir(san);
  if (mios.isEmpty) return;
  if (mios.length == 1) return mostrarCambiarTurno(context, san, mios.first);
  final int? i = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext hoja) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Semantics(header: true, child: Text('¿Cuál turno quieres cambiar?', style: Theme.of(hoja).textTheme.titleLarge)),
          const SizedBox(height: 8),
          Grupo(margen: EdgeInsets.zero, hijos: <Widget>[
            for (final int k in mios)
              Fila(
                titulo: _diaLargo(san.fechasCobro[k]),
                flecha: true,
                alTocar: () => cerrarUnaVez(hoja, k),
              ),
          ]),
        ],
      ),
    ),
  );
  if (i != null && context.mounted) await mostrarCambiarTurno(context, san, i);
}

/// La hoja «Cambiar tu turno» de la fecha [indice].
Future<void> mostrarCambiarTurno(BuildContext context, San san, int indice) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaCambiarTurno(san: san, indice: indice, avisarEn: context),
  );
}

class _HojaCambiarTurno extends StatefulWidget {
  const _HojaCambiarTurno({required this.san, required this.indice, required this.avisarEn});

  final San san;
  final int indice;
  final BuildContext avisarEn;

  @override
  State<_HojaCambiarTurno> createState() => _EstadoHojaCambiar();
}

class _EstadoHojaCambiar extends State<_HojaCambiarTurno> {
  List<TurnoParaCambiar>? _turnos;
  String? _error;
  TurnoParaCambiar? _elegido;

  String? get _miFechaId => fechaIdReal(widget.san.id, widget.indice);

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final String? id = _miFechaId;
    if (id == null) {
      setState(() => _turnos = const <TurnoParaCambiar>[]);
      return;
    }
    try {
      final List<TurnoParaCambiar> t = await turnosParaCambiarReal(id);
      if (mounted) setState(() => _turnos = t);
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    }
  }

  /// Quién organiza (su nombre) y si soy yo.
  ({String nombre, bool soyYo}) get _organiza {
    final LibroReal l = sanesReales.libro;
    final String? fila = l.filaOrganiza(widget.san.id);
    return (nombre: fila == null ? 'quien organiza' : _corto(l.nombreDe(fila)), soyYo: fila != null && l.misFilas.contains(fila));
  }

  String _explicacion(TurnoParaCambiar b) => explicacionDeCambio(widget.san.id, b, otro: b.nombre, organiza: _organiza.nombre);

  /// La clave de [unaVez] de «Pedir el cambio» (la misma apaga el botón mientras envía).
  String get _clavePedir => 'pedir-cambio-${widget.san.id}';

  Future<void> _pedir() async {
    final TurnoParaCambiar? b = _elegido;
    final String? mia = _miFechaId;
    if (b == null || mia == null) return;
    await unaVez(_clavePedir, () async {
      try {
        await pedirCambioReal(widget.san.id, mia, b.miembroId, b.fechaId);
        if (!mounted) return;
        final BuildContext donde = widget.avisarEn;
        if (!cerrarUnaVez(context)) return;
        if (donde.mounted) avisar(donde, conPunto('Listo: le avisamos a ${b.nombre}'));
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
      }
    });
  }

  /// Sin turnos para cambiar: si es porque ya hay un pedido mío esperando, se dice cuál y se puede retirar.
  List<Widget> _sinTurnos(ThemeData t) {
    final CambioReal? mio = cambiosReales
        .de(widget.san.id)
        .where((CambioReal c) => c.puedoCancelar && c.miPapel == 'pido')
        .firstOrNull;
    final String texto = mio == null
        ? 'No hay turnos con los que puedas cambiar. Solo se cambia con fechas que no han llegado y que no tienen pagos.'
        : 'Ya pediste cambiar con ${mio.conNombre} (${_dia(mio.fechaCon)}). Espera a que '
            '${mio.estado == 'por_aprobar' ? _organiza.nombre : mio.conNombre} lo ${mio.estado == 'por_aprobar' ? 'apruebe' : 'acepte'} o retira el pedido.';
    // La clave de [unaVez] de «Retirar el pedido» (la misma apaga el botón mientras envía).
    final String claveRetira = 'retira-hoja-${mio?.id}';
    return <Widget>[
      Text(texto, style: t.textTheme.bodyMedium),
      const SizedBox(height: 12),
      if (mio != null)
        MientrasUnaVez(
          clave: claveRetira,
          builder: (BuildContext _, bool ocupado) => OutlinedButton(
            onPressed: ocupado
                ? null
                : () async {
                    await unaVez(claveRetira, () async {
                      try {
                        await cancelarCambioReal(mio);
                        if (mounted) cerrarUnaVez(context);
                      } on ErrorDeServidor catch (e) {
                        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
                      }
                    });
                  },
            child: const Text('Retirar el pedido'),
          ),
        ),
      if (mio != null) const SizedBox(height: 8),
      FilledButton(onPressed: () => cerrarUnaVez(context), child: const Text('Cerrar')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final DateTime mia = widget.san.fechasCobro[widget.indice];
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Semantics(header: true, child: Text('Cambiar tu turno', style: t.textTheme.titleLarge)),
          const SizedBox(height: 4),
          Text('Tu turno: ${_diaLargo(mia)}', style: t.textTheme.bodyLarge),
          const SizedBox(height: 16),
          Text('¿Con quién quieres cambiar?', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_turnos == null && _error == null)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(semanticsLabel: 'Cargando')))
          else if (_turnos != null && _turnos!.isEmpty)
            ..._sinTurnos(t)
          else if (_turnos != null)
            Grupo(margen: EdgeInsets.zero, hijos: <Widget>[
              for (final TurnoParaCambiar x in _turnos!)
                Fila(
                  titulo: '${x.nombre} · ${_dia(x.fecha)}',
                  marca: identical(x, _elegido) ? 'Elegido' : null,
                  alTocar: () => setState(() {
                    _elegido = x;
                    _error = null;
                  }),
                ),
            ]),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            ErrorConIcono(_error!),
          ],
          if (_elegido != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(_explicacion(_elegido!), style: t.textTheme.bodyMedium),
            const SizedBox(height: 12),
            MientrasUnaVez(
              clave: _clavePedir,
              builder: (BuildContext _, bool ocupado) =>
                  FilledButton(onPressed: ocupado ? null : _pedir, child: const Text('Pedir el cambio')),
            ),
          ],
        ],
      ),
    );
  }
}

/// «Cambios de turno» en la pantalla del san: una fila por cambio, con los botones que el servidor permite.
class TarjetaCambiosDeTurno extends StatelessWidget {
  const TarjetaCambiosDeTurno({super.key, required this.san, this.margen = const EdgeInsets.fromLTRB(16, 16, 16, 0)});

  final San san;

  /// En computadora va arriba a la derecha, sin el margen del teléfono.
  final EdgeInsets margen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cambiosReales,
      builder: (BuildContext context, Widget? _) {
        final List<CambioReal> lista = cambiosReales.de(san.id);
        if (cambiosReales.disponible != true || lista.isEmpty) return const SizedBox.shrink();
        return Grupo(titulo: 'Cambios de turno', margen: margen, borde: margen == EdgeInsets.zero, hijos: <Widget>[
          for (final CambioReal c in lista) _FilaCambio(key: ValueKey<String>('cambio-${c.id}'), cambio: c),
        ]);
      },
    );
  }
}

class _FilaCambio extends StatelessWidget {
  const _FilaCambio({super.key, required this.cambio});

  final CambioReal cambio;

  String get _organiza {
    final LibroReal l = sanesReales.libro;
    final String? fila = l.filaOrganiza(cambio.sanId);
    return fila == null ? 'quien organiza' : _corto(l.nombreDe(fila));
  }

  String get _texto {
    final CambioReal c = cambio;
    final String a = _dia(c.fechaDe);
    final String b = _dia(c.fechaCon);
    switch (c.estado) {
      case 'pedido':
        if (c.puedoResponder) return '${c.deNombre} quiere cambiar su turno del $a por el tuyo del $b.';
        if (c.miPapel == 'pido') {
          return 'Pediste cambiar tu $a por el $b de ${c.conNombre}. Esperando a que ${c.conNombre} acepte.';
        }
        return '${c.deNombre} pidió cambiar su turno del $a por el de ${c.conNombre} del $b. Falta que ${c.conNombre} acepte.';
      case 'por_aprobar':
        if (c.puedoAprobar) return '${c.deNombre} ($a) y ${c.conNombre} ($b) quieren cambiar sus turnos.';
        if (c.miPapel == 'pido') {
          return 'Pediste cambiar tu $a por el $b de ${c.conNombre}. Esperando a que $_organiza lo apruebe.';
        }
        return 'Esperando a que $_organiza lo apruebe.';
      case 'aceptado':
        if (c.miPapel == 'pido') return 'Cambio aprobado: ahora cobras el $b.';
        if (c.miPapel == 'me_piden') return 'Cambio aprobado: ahora cobras el $a.';
        return 'Cambio aprobado: ${c.deNombre} cobra el $b y ${c.conNombre} el $a.';
      case 'rechazado':
        return 'No se aceptó el cambio.';
      case 'cancelado':
        return c.miPapel == 'pido' ? 'Retiraste el pedido.' : '${c.deNombre} retiró el pedido.';
    }
    return '';
  }

  /// La clave de [unaVez] de cada botón de la fila (la misma apaga el botón mientras envía).
  String _claveDe(String clave) => 'cambio-$clave-${cambio.id}';

  Future<void> _accion(BuildContext context, String clave, Future<void> Function() hacer) async {
    await unaVez(_claveDe(clave), () async {
      try {
        await hacer();
      } on ErrorDeServidor catch (e) {
        if (context.mounted && !e.sesionVencida) avisar(context, e.mensaje);
      }
    });
  }

  Future<bool> _confirmar(BuildContext context, String texto, String boton) async {
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        content: Text(texto),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(boton)),
        ],
      ),
    );
    return si == true;
  }

  @override
  Widget build(BuildContext context) {
    final CambioReal c = cambio;
    final String a = _dia(c.fechaDe);
    final String b = _dia(c.fechaCon);
    final List<Widget> botones = <Widget>[
      if (c.puedoResponder) ...<Widget>[
        MientrasUnaVez(
          clave: _claveDe('acepta'),
          builder: (BuildContext _, bool ocupado) => FilledButton.tonal(
            onPressed: ocupado
                ? null
                : () async {
                    if (!await _confirmar(context, 'Si aceptas, pasas a cobrar el $a en vez del $b.', 'Aceptar')) return;
                    if (!context.mounted) return;
                    await _accion(context, 'acepta', () async {
                      final String? r = await responderCambioReal(c, true);
                      if (!context.mounted) return;
                      if (r == 'por_aprobar') {
                        avisar(context, 'Listo: falta que $_organiza lo apruebe.');
                      } else if (r == 'aceptado') {
                        avisar(context, 'Listo: ya se cambiaron los turnos.');
                      }
                    });
                  },
            child: const Text('Aceptar'),
          ),
        ),
        MientrasUnaVez(
          clave: _claveDe('noacepta'),
          builder: (BuildContext _, bool ocupado) => TextButton(
            onPressed: ocupado ? null : () => _accion(context, 'noacepta', () => responderCambioReal(c, false)),
            child: const Text('No aceptar'),
          ),
        ),
      ],
      if (c.puedoAprobar) ...<Widget>[
        MientrasUnaVez(
          clave: _claveDe('aprueba'),
          builder: (BuildContext _, bool ocupado) => FilledButton.tonal(
            onPressed: ocupado
                ? null
                : () async {
                    if (!await _confirmar(context, '${c.deNombre} cobrará el $b y ${c.conNombre} el $a.', 'Aprobar')) {
                      return;
                    }
                    if (context.mounted) await _accion(context, 'aprueba', () => resolverCambioReal(c, true));
                  },
            child: const Text('Aprobar el cambio'),
          ),
        ),
        MientrasUnaVez(
          clave: _claveDe('noaprueba'),
          builder: (BuildContext _, bool ocupado) => OutlinedButton(
            onPressed: ocupado ? null : () => _accion(context, 'noaprueba', () => resolverCambioReal(c, false)),
            child: const Text('No aprobar'),
          ),
        ),
      ],
      if (c.puedoCancelar)
        MientrasUnaVez(
          clave: _claveDe('retira'),
          builder: (BuildContext _, bool ocupado) => TextButton(
            onPressed: ocupado ? null : () => _accion(context, 'retira', () => cancelarCambioReal(c)),
            child: const Text('Retirar el pedido'),
          ),
        ),
    ];
    return Fila(
      inicio: const CuadritoIcono(IconoMiSan.ronda),
      titulo: _texto,
      pie: botones.isEmpty ? null : Wrap(spacing: 8, runSpacing: 4, children: botones),
    );
  }
}
