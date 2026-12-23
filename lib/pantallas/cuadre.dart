import '../archivos/descarga.dart';
import 'package:flutter/material.dart';

import '../ayudas.dart';
import '../datos.dart';
import '../idioma.dart';
import '../libro.dart';
import '../salidas.dart';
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

  void _detalle(BuildContext context, Cuadre c, FilaCuadre f, {required bool admin}) {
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
                if (f.nota.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(f.nota, style: t.textTheme.bodyMedium),
                ],
                if (f.deudas.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  for (final DeudaDeCuota d in f.deudas) ...<Widget>[
                    Text(d.texto, style: t.textTheme.bodyLarge),
                    if (admin && f.miembro != c.san.organizadora)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: d.cubierta == null
                            ? TextButton(
                                onPressed: () {
                                  estado.cubrirCuota(c.san, d.entrega, f.miembro);
                                  Navigator.of(hoja).pop();
                                  avisar(context,
                                      tr('Cubriste la cuota de {corto} del {fechaSinDia}.', {'corto': f.miembro.corto, 'fechaSinDia': fechaSinDia(d.fecha)}));
                                },
                                child: Text(tr('La cubro yo')),
                              )
                            : TextButton(
                                onPressed: () {
                                  estado.cubiertaPagada(d.cubierta!.id);
                                  Navigator.of(hoja).pop();
                                },
                                child: Text(tr('Ya me la pagó')),
                              ),
                      ),
                  ],
                ],
                const SizedBox(height: 12),
                Text(tr('Ha pagado {dinero} (confirmado)', {'dinero': c.san.dinero(f.pagado)}), style: t.textTheme.bodyLarge),
                Text(tr('Ha cobrado {dinero} (confirmado)', {'dinero': c.san.dinero(f.cobrado)}), style: t.textTheme.bodyLarge),
                const SizedBox(height: 16),
                Semantics(header: true, child: Text(tr('Movimientos'), style: t.textTheme.titleMedium)),
                const SizedBox(height: 8),
                if (f.movimientos.isEmpty)
                  Text(tr('Todavía no hay movimientos.'), style: t.textTheme.bodyMedium),
                for (final Movimiento x in f.movimientos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${fechaCorta(x.cuando)} · ${textoDeMovimiento(x, f.miembro, moneda: c.san.moneda)}',
                        style: t.textTheme.bodyMedium),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(hoja).pop(),
                  child: Text(tr('Entendido')),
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
        title: Text(admin ? tr('Cuadre del san') : tr('Mi cuadre')),
        leading: BotonVolver(rutaDeSan(san)),
        actions: <Widget>[
          BotonAyuda(Ayudas.cuadre, etiqueta: tr('¿Qué es el cuadre?')),
        ],
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final Cuadre c = cuadreDe(san);
          final List<FilaCuadre> filas = <FilaCuadre>[
            for (final FilaCuadre f in c.filas)
              if (admin || f.miembro == yo) f,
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
                      subtitulo: f.nota.isEmpty ? null : f.nota,
                      fin: Text(f.textoSaldo,
                          style: t.textTheme.bodyMedium!
                              .copyWith(color: t.colorScheme.onSurfaceVariant)),
                      flecha: true,
                      alTocar: () => _detalle(context, c, f, admin: admin),
                    ),
                ],
              ),
              if (admin)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: OutlinedButton(
                    onPressed: () {
                      final String nombre = tr('Cuadre de {nombre}.xlsx', {'nombre': san.nombre});
                      descargarConAviso(context, nombre, cuadreXlsx(c));
                    },
                    child: Text(tr('Descargar este cuadre (Excel)')),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
