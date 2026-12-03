import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/captura.dart';
import '../widgets/estado.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/iniciales.dart';
import '../widgets/monto.dart';

/// Quien recibe confirma cada pago: «Me llegó» o «No me llegó».
class PantallaValidar extends StatefulWidget {
  const PantallaValidar({super.key});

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
        ? 'Confirmaste el pago de ${m.corto}. Le avisamos a ${m.corto}.'
        : 'Confirmaste el pago de ${m.corto}. Le avisamos a ella y a la administradora.';
    avisar(
      context,
      aviso,
      accion: 'Deshacer',
      alTocar: () => estado.deshacerConfirmacion(m),
    );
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
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        final ThemeData t = Theme.of(ctx);
        final ColorScheme cs = t.colorScheme;
        Widget dato(String etiqueta, String valor) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Text(etiqueta,
                        style: t.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                  ),
                  Text(valor, style: t.textTheme.bodyMedium),
                ],
              ),
            );
        return Dialog(
          backgroundColor: cs.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconoMS(IconoMiSan.verificado, tam: 22, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Transferencia realizada', style: t.textTheme.titleMedium)),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    MontoRD(oficina.cuota, tam: 28),
                    Text('.00', style: t.textTheme.titleLarge),
                  ],
                ),
                dato('Cuenta destino', estado.cuenta.enmascarada),
                dato('Referencia', referencia),
                dato('Fecha y hora', cuando),
                const SizedBox(height: 12),
                Text('Captura de ejemplo',
                    style: t.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cerrar'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _aviso(BuildContext context) {
    final TextStyle estilo = Theme.of(context)
        .textTheme
        .bodyMedium!
        .copyWith(color: Paleta.pendiente);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Paleta.pendienteFondo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const IconoMS(IconoMiSan.verificado, tam: 20, color: Paleta.pendiente),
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
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: EstadoTexto.cuota(EstadoCuota.noLlego),
        ),
      );
    }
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
          inicio: Iniciales(m.iniciales),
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
                onPressed: () => volver(context, '/'),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Revisa en tu banco que llegó cada transferencia a tu cuenta ${cuenta.banco} ${cuenta.enmascarada}. Lo que confirmes queda anotado y no se puede borrar. Al confirmar, le avisamos a quien pagó y a la administradora.',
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
