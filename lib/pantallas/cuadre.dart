import 'package:flutter/material.dart';

import '../archivos/archivos.dart';
import '../ayudas.dart';
import '../datos.dart';
import '../libro.dart';
import '../tema.dart';
import '../widgets/ayuda.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import 'solo_organiza.dart';

/// «Cuadre del san» (quien organiza: todas las personas) o «Mi cuadre» (quien solo participa:
/// solo su fila y sus movimientos). Todo sale del libro de movimientos.
class PantallaCuadre extends StatelessWidget {
  const PantallaCuadre({super.key, required this.sanId});

  final String sanId;

  void _detalle(BuildContext context, Cuadre c, FilaCuadre f) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) {
        final ThemeData t = Theme.of(hoja);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(header: true, child: Text(f.miembro.nombre, style: t.textTheme.titleLarge)),
                const SizedBox(height: 4),
                Text(f.textoSaldo, style: t.textTheme.titleMedium),
                const SizedBox(height: 12),
                Text('Ha pagado ${rd(f.pagado)} (confirmado)', style: t.textTheme.bodyLarge),
                Text('Ha cobrado ${rd(f.cobrado)} (confirmado)', style: t.textTheme.bodyLarge),
                const SizedBox(height: 16),
                Semantics(header: true, child: Text('Movimientos', style: t.textTheme.titleMedium)),
                const SizedBox(height: 8),
                if (f.movimientos.isEmpty)
                  Text('Todavía no hay movimientos.', style: t.textTheme.bodyMedium),
                for (final Movimiento x in f.movimientos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${fechaCorta(x.cuando)} · ${textoDeMovimiento(x, f.miembro)}',
                        style: t.textTheme.bodyMedium),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(hoja).pop(),
                  child: const Text('Entendido'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final San? san = sanPorId(sanId);
    if (san == null) return const PantallaSanNoExiste();
    final bool admin = puedeOrganizar(san);
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(admin ? 'Cuadre del san' : 'Mi cuadre'),
        leading: BotonVolver(rutaDeSan(san)),
        actions: const <Widget>[
          BotonAyuda(Ayudas.cuadre, etiqueta: 'Qué es el cuadre'),
        ],
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final Cuadre c = cuadreDe(san);
          final List<FilaCuadre> filas = <FilaCuadre>[
            for (final FilaCuadre f in c.filas)
              if (admin || f.miembro == Gente.yokasta) f,
          ];
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(san.nombre, style: t.textTheme.titleMedium),
              ),
              if (admin)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(c.linea, style: t.textTheme.bodyLarge),
                ),
              Grupo(
                hijos: <Widget>[
                  for (final FilaCuadre f in filas)
                    Fila(
                      titulo: f.miembro.nombre,
                      fin: Text(f.textoSaldo,
                          style: t.textTheme.bodyMedium!
                              .copyWith(color: t.colorScheme.onSurfaceVariant)),
                      flecha: true,
                      alTocar: () => _detalle(context, c, f),
                    ),
                ],
              ),
              if (admin)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: OutlinedButton(
                    onPressed: () {
                      final String nombre = 'Cuadre de ${san.nombre}.xlsx';
                      descargarBytes(nombre, cuadreXlsx(c),
                          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
                      avisar(context, 'Descargamos $nombre');
                    },
                    child: const Text('Descargar el cuadre'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
