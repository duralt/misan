import '../../archivos/descarga.dart';
import 'package:flutter/material.dart';
import '../../idioma.dart';
import '../../real/exportar_real.dart' show nombreDeCuadreReal;

import '../../ayudas.dart';
import '../../datos.dart';
import '../../real/pagos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/ayuda.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/grupo.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../../xlsx/escribir_xlsx.dart';
import '../../widgets/cerrar_hoja.dart';

/// El texto del saldo que da el servidor: positivo debe, negativo se le debe.
String textoSaldoReal(int saldo, {required Moneda? moneda}) {
  if (saldo == 0) return tr('Al día');
  if (saldo < 0) return tr('Se le debe {escribirDinero}', {'escribirDinero': escribirDinero(-saldo, moneda)});
  return tr('Debe {escribirDinero}', {'escribirDinero': escribirDinero(saldo, moneda)});
}

/// Las filas del Excel del cuadre, tal cual las da el servidor (sin cuentas de la app).
List<List<String>> filasDelCuadreReal(List<FilaCuadreReal> filas, {required Moneda? moneda}) => <List<String>>[
      <String>[
        tr('Persona'),
        for (final String t in <String>[tr('Pagado'), tr('Cobrado'), tr('Debía pagar'), tr('Debía cobrar'), tr('Debe'), tr('Se le debe')])
          conMoneda(t, moneda),
      ],
      for (final FilaCuadreReal f in filas)
        <String>[
          f.nombre,
          celdaNumerica(f.pagado),
          celdaNumerica(f.cobrado),
          celdaNumerica(f.debiaPagar),
          celdaNumerica(f.debiaCobrar),
          celdaNumerica(f.saldo > 0 ? f.saldo : 0),
          celdaNumerica(f.saldo < 0 ? -f.saldo : 0),
        ],
    ];

/// «Cuadre del san» (quien organiza: `cuadre_san`) o «Mi cuadre» (los demás: `mi_cuadre`).
/// Las cifras son las del servidor.
class PantallaCuadreReal extends StatefulWidget {
  const PantallaCuadreReal({super.key, required this.sanId});

  final String sanId;

  @override
  State<PantallaCuadreReal> createState() => _EstadoCuadreReal();
}

class _EstadoCuadreReal extends State<PantallaCuadreReal> {
  List<FilaCuadreReal>? _filas;
  String? _error;
  bool _leyendo = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _empezar());
  }

  Future<void> _empezar() async {
    if (!mounted) return;
    if (!sanesReales.cargado) await sanesReales.cargar();
    await _leer();
  }

  Future<void> _leer() async {
    final San? san = sanPorId(widget.sanId);
    if (san == null || _leyendo || !mounted) {
      if (mounted) setState(() {});
      return;
    }
    setState(() {
      _leyendo = true;
      _error = null;
    });
    try {
      final List<FilaCuadreReal> f = await cuadreReal(san.id, completo: puedeOrganizar(san));
      if (mounted) setState(() => _filas = f);
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  void _detalle(FilaCuadreReal f) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) {
        final ThemeData t = Theme.of(hoja);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(header: true, child: Text(f.nombre, style: t.textTheme.titleLarge)),
                const SizedBox(height: 4),
                Text(textoSaldoReal(f.saldo, moneda: monedaDe(widget.sanId)), style: t.textTheme.titleMedium),
                const SizedBox(height: 12),
                Text(tr('Ha pagado {dineroDe} (confirmado)', {'dineroDe': dineroDe(widget.sanId, f.pagado)}), style: t.textTheme.bodyLarge),
                Text(tr('Ha cobrado {dineroDe} (confirmado)', {'dineroDe': dineroDe(widget.sanId, f.cobrado)}), style: t.textTheme.bodyLarge),
                Text(tr('Le tocaba pagar {dineroDe}', {'dineroDe': dineroDe(widget.sanId, f.debiaPagar)}), style: t.textTheme.bodyLarge),
                Text(tr('Le tocaba cobrar {dineroDe}', {'dineroDe': dineroDe(widget.sanId, f.debiaCobrar)}), style: t.textTheme.bodyLarge),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => cerrarUnaVez(hoja), child: Text(tr('Entendido'))),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final San? san = sanPorId(widget.sanId);
        final bool admin = san != null && puedeOrganizar(san);
        final ThemeData t = Theme.of(context);
        final List<FilaCuadreReal>? filas = _filas;
        return Scaffold(
          appBar: AppBar(
            title: Text(admin ? tr('Cuadre del san') : tr('Mi cuadre')),
            leading: BotonVolver(san == null ? '/sanes' : rutaDeSan(san)),
            actions: <Widget>[BotonAyuda(Ayudas.cuadre, etiqueta: tr('¿Qué es el cuadre?'))],
          ),
          body: san == null
              ? Center(
                  child: sanesReales.cargado
                      ? Text(tr('Ese san no está en tu lista.'))
                      : CircularProgressIndicator(semanticsLabel: tr('Cargando')),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(san.nombre, style: t.textTheme.titleMedium),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: ErrorConIcono(_error!),
                      ),
                    if (filas == null && _error == null)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: OutlinedButton(
                          onPressed: _leyendo ? null : _leer,
                          child: Text(tr('Intentar otra vez')),
                        ),
                      ),
                    if (filas != null)
                      Grupo(hijos: <Widget>[
                        if (filas.isEmpty) Fila(titulo: tr('Todavía no hay movimientos')),
                        for (final FilaCuadreReal f in filas)
                          Fila(
                            titulo: f.nombre,
                            fin: Text(textoSaldoReal(f.saldo, moneda: monedaDe(widget.sanId)),
                                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                            flecha: true,
                            alTocar: () => _detalle(f),
                          ),
                      ]),
                    if (admin && filas != null && filas.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: OutlinedButton(
                          onPressed: () {
                            final String nombre = nombreDeCuadreReal(san, DateTime.now());
                            descargarConAviso(context, nombre, escribirXlsx(filasDelCuadreReal(filas, moneda: monedaDe(widget.sanId)), hoja: tr('Cuadre')));
                          },
                          child: Text(tr('Descargar este cuadre (Excel)')),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}
