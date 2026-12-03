import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/captura.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/avatar.dart';
import 'barrio.dart';

/// Quien recibe confirma cada pago: «Me llegó» o «No me llegó».
class PantallaValidar extends StatefulWidget {
  const PantallaValidar({super.key, this.san = oficina});

  /// El san cuyos pagos se confirman.
  final San san;

  @override
  State<PantallaValidar> createState() => _EstadoPantallaValidar();
}

class _EstadoPantallaValidar extends State<PantallaValidar> {
  /// Pagos que estaban por confirmar al abrir la pantalla. Los ya resueltos
  /// se quedan en la lista, bloqueados, como en una libreta.
  late final List<Miembro> _pagos;

  @override
  void initState() {
    super.initState();
    _pagos = estado.cuotasOficina
        .where((CuotaMiembro c) => c.estado == EstadoCuota.porConfirmar)
        .map((CuotaMiembro c) => c.miembro)
        .toList();
  }

  CuotaMiembro _actual(Miembro m) =>
      estado.cuotasOficina.firstWhere((CuotaMiembro c) => c.miembro == m);

  String _envio(CuotaMiembro c) {
    final String d = c.detalle;
    final String minus = d.isEmpty ? d : '${d.substring(0, 1).toLowerCase()}${d.substring(1)}';
    return '${rd(oficina.cuota)} · $minus';
  }

  void _confirmar(Miembro m) {
    estado.confirmarPago(m);
    final String aviso = oficina.rol == Rol.administras
        ? 'Confirmaste el pago de ${conPunto(m.corto)} Le avisamos a ${conPunto(m.corto)}'
        : 'Confirmaste el pago de ${conPunto(m.corto)} Le avisamos a ella y a la administradora.';
    avisar(
      context,
      aviso,
      accion: 'Deshacer',
      alTocar: () => estado.deshacerConfirmacion(m),
    );
  }

  void _pedirOtra(Miembro m) {
    estado.pedirOtraCaptura(m);
    avisar(context, 'Le avisamos a ${m.corto}');
  }

  Future<void> _noLlego(Miembro m) async {
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('¿No te llegó el pago de ${m.corto}?'),
        content: Text(
          'Le avisamos a ${m.corto} para que revise la transferencia. Queda como «No llegó» hasta que lo resuelvan.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Marcar que no llegó'),
          ),
        ],
      ),
    );
    if (si == true) estado.marcarNoLlego(m);
  }

  void _verCaptura(Miembro m, CuotaMiembro c) {
    final String referencia = m == Gente.wanda ? '88412093' : '88377410';
    final String cuando = c.detalle.toLowerCase().startsWith('envió ')
        ? c.detalle.substring(6)
        : c.detalle;
    mostrarCaptura(
      context,
      monto: oficina.cuota,
      cuentaDestino: estado.cuenta.enmascarada,
      referencia: referencia,
      cuando: cuando,
    );
  }

  Widget _aviso(BuildContext context) {
    final TextStyle estilo = Theme.of(context)
        .textTheme
        .bodyMedium!
        .copyWith(color: context.col.pendiente);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.col.pendienteFondo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          IconoMS(IconoMiSan.verificado, tam: 20, color: context.col.pendiente),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Esta captura ya se usó en otro pago (cuota del 30 nov). Revisa bien en tu banco antes de confirmar.',
              style: estilo,
            ),
          ),
        ],
      ),
    );
  }

  bool get _puede => estado.puedeConfirmar(widget.san);

  /// Aviso de solo lectura cuando quien abre la pantalla no recibe el turno.
  Widget _soloLectura(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String quien = widget.san.turnoProximo.miembro.corto;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const IconoMS(IconoMiSan.candado, tam: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Solo $quien puede confirmar estos pagos, porque es quien los recibe.',
              style: t.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _acciones(BuildContext context, Miembro m, CuotaMiembro c) {
    final ThemeData t = Theme.of(context);
    if (c.estado == EstadoCuota.confirmado) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Row(
          children: <Widget>[
            IconoMS(IconoMiSan.candado, tam: 16, color: t.colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                c.detalle,
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }
    if (c.estado == EstadoCuota.noLlego) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const EstadoTexto.cuota(EstadoCuota.noLlego),
            const SizedBox(height: 8),
            Text(
              'Marcaste que no llegó. Si aparece en tu banco, confírmalo aquí.',
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            if (_puede)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton(
                  onPressed: () => _pedirOtra(m),
                  child: const Text('Pedir otra captura'),
                ),
                FilledButton(
                  onPressed: () => _confirmar(m),
                  child: const Text('Sí me llegó'),
                ),
              ],
            ),
          ],
        ),
      );
    }
    if (c.estado == EstadoCuota.pendiente) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const EstadoTexto.cuota(EstadoCuota.pendiente),
            const SizedBox(height: 8),
            Text(
              c.detalle,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    if (!_puede) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          TextButton(onPressed: () => _noLlego(m), child: const Text('No me llegó')),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => _confirmar(m), child: const Text('Me llegó')),
        ],
      ),
    );
  }

  Widget _grupoPago(BuildContext context, Miembro m) {
    final CuotaMiembro c = _actual(m);
    final CuotaMiembro base = oficina.cuotas.firstWhere((CuotaMiembro q) => q.miembro == m);
    return Grupo(
      margen: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      hijos: <Widget>[
        Fila(
          inicio: AvatarPersona(m),
          titulo: m.nombre,
          subtitulo: _envio(base),
        ),
        Fila(
          inicio: const MiniaturaCaptura(),
          titulo: 'Ver captura',
          flecha: true,
          alTocar: () => _verCaptura(m, base),
        ),
        SeparadorGrupo(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Divider(indent: 16, endIndent: 0),
              if (base.capturaRepetida && c.estado == EstadoCuota.porConfirmar)
                _aviso(context),
              _acciones(context, m, c),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.san.seRifa) return PantallaValidarRifa(san: widget.san);
    if (widget.san.porNumeros) return _ValidarNumeros(san: widget.san);
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirmar pagos'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          if (_pagos.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'No tienes pagos por confirmar.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cuando alguien te envíe su cuota, aparece aquí.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            );
          }
          final CuentaCobro cuenta = estado.cuenta;
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              if (!_puede)
                _soloLectura(context)
              else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Revisa en tu banco que llegó cada transferencia a tu cuenta ${cuenta.banco} ${cuenta.enmascarada}. Tienes unos segundos para deshacer; después queda en la libreta y no se borra. Al confirmar, le avisamos a quien pagó y a la administradora.',
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              for (final Miembro m in _pagos) _grupoPago(context, m),
            ],
          );
        },
      ),
    );
  }
}

/// Confirmar pagos en un san por números: cada quien ve solo los que le llegan a él.
class _ValidarNumeros extends StatefulWidget {
  const _ValidarNumeros({required this.san});

  final San san;

  @override
  State<_ValidarNumeros> createState() => _EstadoValidarNumeros();
}

class _EstadoValidarNumeros extends State<_ValidarNumeros> {
  final Set<Miembro> _confirmados = <Miembro>{};

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = widget.san;
    final bool puede = estado.puedeConfirmar(san);
    final List<Transferencia> mias = estado.transferenciasQueRecibe(san);
    final DateTime fecha = san.fechasCobro[san.proximaFecha];
    final String quienes = <String>[
      for (final Cobro x in san.cobros[san.proximaFecha]) x.miembro.corto,
    ].join(' y ');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirmar pagos'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              '${san.nombre} · ${fechaCorta(fecha)}',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          if (!puede)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const IconoMS(IconoMiSan.candado, tam: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Solo $quienes puede confirmar estos pagos, porque es quien los recibe.',
                      style: t.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            )
          else ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Estos son los pagos que te llegan a ti. Revisa en tu banco que cada transferencia llegó.',
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
              ),
            ),
            Grupo(
              hijos: <Widget>[
                for (final Transferencia x in mias)
                  Fila(
                    inicio: AvatarPersona(x.de),
                    titulo: x.de.nombre,
                    subtitulo: rd(x.monto),
                    fin: _confirmados.contains(x.de)
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconoMS(IconoMiSan.candado, tam: 16, color: c.onSurfaceVariant),
                              const SizedBox(width: 6),
                              Text('Confirmado', style: t.textTheme.bodyMedium),
                            ],
                          )
                        : FilledButton(
                            onPressed: () {
                              setState(() => _confirmados.add(x.de));
                              avisar(context, 'Confirmaste el pago de ${conPunto(x.de.corto)}');
                            },
                            child: const Text('Me llegó'),
                          ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
