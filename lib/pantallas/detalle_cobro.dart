import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../real/detalle_cobro.dart';
import '../real/pagos_reales.dart' show loQueTeLlegaReal;
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../tema.dart';
import 'real/pagos_real.dart' show fechaIdReal;

/// Lo que necesita la hoja «Detalle de tu cobro».
class ArgsDetalleCobro {
  const ArgsDetalleCobro({
    required this.san,
    required this.indice,
    required this.fecha,
    required this.cobrador,
    this.neto,
    this.ganancia = 0,
    this.cuotaPropia,
    this.numeros = 1,
    this.parteDeNumeros = '',
  });

  final San san;
  final int indice;
  final DateTime fecha;
  final Miembro cobrador;

  /// Lo que ya se sabe de la fila (la hoja lo completa con el servidor).
  final int? neto;
  final int ganancia;
  final int? cuotaPropia;
  final int numeros;
  final String parteDeNumeros;
}

/// Quién me ha pagado mi cobro en la maqueta: lo que dice el libro local.
List<FilaDetalleCobro> detalleDeCobroMaqueta(San san, int indice, Miembro cobrador) {
  if (indice < 0 || indice >= san.cobros.length) return const <FilaDetalleCobro>[];
  final List<Transferencia> plan = planDePagos(san: san, cobranEsaFecha: san.cobros[indice]);
  int confirmadoQueQueda = indice < san.proximaFecha
      ? 1 << 30
      : (indice == san.proximaFecha ? (estado.avanceDe(san)?.confirmado ?? 0) : 0);
  final List<FilaDetalleCobro> r = <FilaDetalleCobro>[];
  for (final Transferencia t in plan) {
    if (t.para != cobrador) continue;
    final bool ok = confirmadoQueQueda >= t.monto;
    if (ok) confirmadoQueQueda -= t.monto;
    r.add(FilaDetalleCobro(
      nombre: t.de.corto,
      monto: t.monto,
      estado: ok ? EstadoDeAporte.confirmado : EstadoDeAporte.falta,
      sinApp: esSinApp(san, t.de),
    ));
  }
  return r;
}

/// Abre la hoja desde abajo.
Future<void> mostrarDetalleCobro(BuildContext context, ArgsDetalleCobro args) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext c) => HojaDetalleCobro(args: args),
  );
}

class HojaDetalleCobro extends StatefulWidget {
  const HojaDetalleCobro({super.key, required this.args});

  final ArgsDetalleCobro args;

  @override
  State<HojaDetalleCobro> createState() => _EstadoHojaDetalleCobro();
}

class _EstadoHojaDetalleCobro extends State<HojaDetalleCobro> {
  List<FilaDetalleCobro>? _filas;
  ({int neto, int ganancia, int? recibido, int? porConfirmar})? _llega;
  bool _cargando = false;
  bool _sinLista = false;
  String? _error;

  ArgsDetalleCobro get _a => widget.args;
  bool get _esMio => _a.cobrador == yo;

  @override
  void initState() {
    super.initState();
    if (modoReal) {
      _cargando = true;
      WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leer());
    } else {
      _filas = ordenarDetalleCobro(detalleDeCobroMaqueta(_a.san, _a.indice, _a.cobrador));
    }
  }

  Future<void> _leer() async {
    final String? fecha = fechaIdReal(_a.san.id, _a.indice);
    final String? fila = sanesReales.filaDe[_a.san.id]?[_a.cobrador.id];
    if (fecha == null || fila == null) {
      if (mounted) setState(() => _cargando = false);
      return;
    }
    try {
      final List<Object?> r = await Future.wait<Object?>(<Future<Object?>>[
        detalleDeCobroReal(fecha, miembroId: _esMio ? null : fila),
        loQueTeLlegaReal(fecha, fila),
      ]);
      if (!mounted) return;
      final List<FilaDetalleCobro>? filas = r[0] as List<FilaDetalleCobro>?;
      setState(() {
        _filas = filas == null ? null : ordenarDetalleCobro(filas);
        _sinLista = filas == null;
        _llega = r[1] as ({int neto, int ganancia, int? recibido, int? porConfirmar})?;
        _cargando = false;
      });
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) {
        setState(() {
          _cargando = false;
          _error = e.mensaje;
        });
      }
    }
  }

  String get _titulo {
    final String dia = fechaCorta(_a.fecha);
    return _esMio ? 'Tu cobro del $dia · ${_a.san.nombre}' : 'Cobro de ${_a.cobrador.corto} del ${dia.substring(4)}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    TextStyle cifras(TextStyle b, {FontWeight? peso}) => b.copyWith(
        fontWeight: peso, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
    final List<FilaDetalleCobro>? filas = _filas;
    final int ganancia = _llega?.ganancia ?? _a.ganancia;
    final CuentaDeCobro? cuenta = filas != null
        ? CuentaDeCobro.deFilas(filas)
        : (_llega != null
            ? CuentaDeCobro.deTotales(neto: _llega!.neto, recibido: _llega!.recibido, porConfirmar: _llega!.porConfirmar)
            : null);
    final int? neto = filas != null ? cuenta!.total - ganancia : (_llega?.neto ?? _a.neto);
    final int? cuotaPropia = _a.cuotaPropia;
    final bool simple = neto != null &&
        cuotaPropia != null &&
        cuotaPropia > 0 &&
        _a.numeros == _a.san.escala &&
        _a.parteDeNumeros.isEmpty;
    final List<String> deDonde = neto == null
        ? const <String>[]
        : textosDeDondeSale(
            neto: neto,
            ganancia: ganancia,
            personasQuePagan: simple ? (neto + ganancia) ~/ cuotaPropia : null,
            cuotaCadaUna: simple ? cuotaPropia : null,
          );
    Widget linea(String texto, int monto, {bool fuerte = false, VoidCallback? alTocar}) => InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(texto, style: fuerte ? t.textTheme.titleSmall : t.textTheme.bodyMedium)),
                Text(rd(monto), style: cifras(t.textTheme.bodyMedium!, peso: fuerte ? FontWeight.w700 : null)),
              ],
            ),
          ),
        );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(children: <Widget>[
            IconButton(
              tooltip: 'Volver',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).pop(),
            ),
            Expanded(child: Semantics(header: true, child: Text(_titulo, style: t.textTheme.titleMedium))),
            const SizedBox(width: 12),
          ]),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: <Widget>[
                if (_cargando) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: t.textTheme.bodyLarge)),
                if (cuenta != null && cuenta.todoLlego)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: const Color(0xFF2E7D32).withAlpha(30), borderRadius: BorderRadius.circular(10)),
                    child: Text('Ya te llegó todo.', style: t.textTheme.bodyLarge),
                  ),
                // 1. Lo que te llega.
                if (neto != null) ...<Widget>[
                  Text(_esMio ? 'Lo que te llega' : 'Lo que le llega', style: t.textTheme.labelLarge),
                  Text(rd(neto), style: cifras(t.textTheme.headlineMedium!, peso: FontWeight.w700)),
                  const SizedBox(height: 4),
                  for (final String l in deDonde)
                    Text(_esMio ? '$l.' : l.replaceAll('te pagan', 'le pagan').replaceAll('te paga', 'le paga').replaceAll('Te llegan', 'Le llegan') + '.',
                        style: t.textTheme.bodyLarge),
                  if (ganancia > 0) Text(montoPegado('${_esMio ? 'Te llegan' : 'Le llegan'} ${rd(neto)}.'), style: t.textTheme.bodyLarge),
                  if (_esMio)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(notaCuotaPropia, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    ),
                  const SizedBox(height: 20),
                ],
                // 2. Quién te ha pagado.
                Text('Quién ${_esMio ? 'te' : 'le'} ha pagado', style: t.textTheme.titleSmall),
                const SizedBox(height: 4),
                if (_sinLista)
                  Text('La lista de quién ha pagado llega en un momento.', style: t.textTheme.bodyMedium)
                else if (filas != null && filas.isEmpty && !_cargando)
                  Text('Nadie tiene que pagar este cobro.', style: t.textTheme.bodyMedium)
                else if (filas != null)
                  for (final FilaDetalleCobro f in filas)
                    InkWell(
                      onTap: modoReal && _esMio && f.estado == EstadoDeAporte.porConfirmar
                          ? () {
                              final NavigatorState nav = Navigator.of(context);
                              nav.pop();
                              nav.pushNamed('/validar');
                            }
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(f.nombre, style: t.textTheme.bodyLarge),
                                  Text(f.texto(propio: _esMio),
                                      style: t.textTheme.bodyMedium!.copyWith(
                                          color: f.estado == EstadoDeAporte.noLlego
                                              ? t.colorScheme.error
                                              : (f.estado == EstadoDeAporte.confirmado
                                                  ? t.colorScheme.onSurfaceVariant
                                                  : col.primario))),
                                ],
                              ),
                            ),
                            Text(rd(f.monto), style: cifras(t.textTheme.bodyLarge!)),
                          ],
                        ),
                      ),
                    ),
                // 3. La cuenta.
                if (cuenta != null) ...<Widget>[
                  const SizedBox(height: 20),
                  Text('La cuenta', style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  linea('Ya te llegó', cuenta.llego),
                  if (cuenta.porConfirmar > 0) linea('Esperan que confirmes', cuenta.porConfirmar),
                  linea('Falta', cuenta.falta),
                  const Divider(height: 12),
                  linea(ganancia > 0 ? 'Total de lo que pagan los demás' : (_esMio ? 'Total que te toca' : 'Total que le toca'), cuenta.total,
                      fuerte: true),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
