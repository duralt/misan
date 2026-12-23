import '../widgets/abrir_una_vez.dart';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../real/detalle_cobro.dart';
import '../real/pagos_reales.dart' show loQueTeLlegaReal;
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../tema.dart';
import '../paises.dart' show urlWhatsApp;
import '../real/acciones_reales.dart' show anotarPagoPorReal;
import '../real/mensajes.dart';
import '../real/avisos_reales.dart' show cuandoTexto;
import '../real/pagos_reales.dart' show CuotaReal, EstadoComision, PagoReal, estadoDeComision, pagoDeComision;
import 'real/pagos_real.dart' show BotonEnviarComision, RevisarPagoTarjeta, fechaIdReal;
import 'real/comprobante_real.dart' show verComprobanteReal;
import 'real/recibo_real.dart' show BotonVerRecibo;
import '../widgets/cerrar_hoja.dart';

/// «Luis G. cobra RD$7,000 el lun 17 may 2027.» (con el san formándose); en primera persona, «Cobras …».
String textoCobroFormando(String nombre, bool mio, int bruto, DateTime fecha, {required Moneda moneda}) =>
    '${mio ? 'Cobras' : '$nombre cobra'} ${moneda.escribe(bruto)} el ${fechaCorta(fecha).toLowerCase()} ${fecha.year}.';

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
Future<void> mostrarDetalleCobro(BuildContext context, ArgsDetalleCobro args) async {
  final ValueNotifier<bool> cambio = ValueNotifier<bool>(false);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext c) => HojaDetalleCobro(args: args, cambio: cambio),
  );
  // Si se confirmó algo desde la hoja, la pantalla del san y los contadores se leen otra vez.
  if (cambio.value && modoReal) await recargarTrasGuardar();
}

class HojaDetalleCobro extends StatefulWidget {
  const HojaDetalleCobro({super.key, required this.args, this.cambio});

  final ArgsDetalleCobro args;

  /// Se pone en verdadero cuando desde la hoja se confirmó o se marcó un pago.
  final ValueNotifier<bool>? cambio;

  @override
  State<HojaDetalleCobro> createState() => _EstadoHojaDetalleCobro();
}

class _EstadoHojaDetalleCobro extends State<HojaDetalleCobro> {
  List<FilaDetalleCobro>? _filas;
  ({int neto, int ganancia, int? recibido, int? porConfirmar})? _llega;
  bool _cargando = false;
  bool _sinLista = false;
  String? _error;

  /// Las filas a las que ya se les recordó hoy, las que no tienen la app y las que están mandando el recordatorio.
  final Set<String> _recordados = <String>{};
  final Set<String> _sinApp = <String>{};
  final Set<String> _recordando = <String>{};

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

  Future<void> _leer({bool silencioso = false}) async {
    final String? fecha = fechaIdReal(_a.san.id, _a.indice);
    final String? fila = sanesReales.filaDe[_a.san.id]?[_a.cobrador.id];
    if (fecha == null || fila == null) {
      if (mounted) setState(() => _cargando = false);
      return;
    }
    if (!silencioso && mounted) setState(() => _cargando = true);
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

  /// Primer renglón del título; el nombre del san va debajo, más pequeño.
  String get _titulo {
    final String dia = fechaCorta(_a.fecha);
    return _esMio ? 'Tu cobro del $dia' : 'Cobro de ${_a.cobrador.corto} del ${fechaSinDia(_a.fecha)}';
  }

  String get _fechaId => fechaIdReal(_a.san.id, _a.indice) ?? '';

  Future<void> _recordar(FilaDetalleCobro f) async {
    final String? id = f.miembroId;
    if (id == null || _recordando.contains(id)) return;
    setState(() => _recordando.add(id));
    try {
      final String r = await recordarPagoReal(_fechaId, id);
      if (!mounted) return;
      setState(() {
        if (r == 'sin_app') {
          _sinApp.add(id);
        } else {
          _recordados.add(id);
        }
      });
      if (r != 'sin_app') avisar(context, conPunto('Le recordamos a ${f.nombre}'));
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _recordando.remove(id));
    }
  }

  /// El recordatorio por WhatsApp a quien tiene la app (`mensajes.dart`): con su cuota de este cobro o,
  /// si debe varias de este san, con todas juntas. Va al celular si se tiene; si no, WhatsApp deja elegir.
  void _recordarPorWhatsApp(FilaDetalleCobro f) {
    final String dia = fechaSinDia(_a.fecha);
    int cuotas = 0;
    int total = 0;
    if (modoReal && f.miembroId != null) {
      for (final CuotaReal c in sanesReales.libro.cuotas) {
        if (c.sanId != _a.san.id || c.miembroId != f.miembroId) continue;
        if (c.porMandar > 0 && !c.fecha.isAfter(_a.fecha)) {
          cuotas++;
          total += c.porMandar;
        }
      }
    }
    final bool varias = cuotas > 1;
    abrirEnlaceUnaVez(urlWhatsApp(f.telefono ?? '',
        texto: mensajeRecordatorioDePago(
          nombre: f.nombre,
          san: _a.san.nombre,
          monto: f.monto,
          fecha: dia,
          cuotas: varias ? cuotas : 1,
          total: varias ? total : null,
          enlace: enlaceDeLaApp('pagos'),
          moneda: _a.san.moneda,
        )));
  }

  /// «Recordarle»: siempre a la vista; abre una ventana que explica y, si se puede, pide confirmar.
  Future<void> _tocarRecordarle(FilaDetalleCobro f) async {
    final String id = f.miembroId ?? f.nombre;
    final String dia = fechaSinDia(_a.fecha);
    final bool sinApp = f.sinApp || _sinApp.contains(id);
    final bool yaRecordado = _recordados.contains(id);
    if ((!f.puedeRecordar && !_sinApp.contains(id)) || f.miembroId == null || yaRecordado) {
      final String motivo = yaRecordado
          ? conPunto('Ya le recordaste hoy a ${f.nombre}')
          : ((f.porqueNo ?? '').trim().isEmpty ? 'Todavía no se le puede enviar un recordatorio.' : f.porqueNo!);
      await showDialog<void>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: const Text('Todavía no se le puede recordar'),
          content: Text(motivo),
          actions: <Widget>[
            FilledButton(onPressed: () => cerrarUnaVez(d), child: const Text('Entendido')),
          ],
        ),
      );
      return;
    }
    if (sinApp) {
      final bool? escribir = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text('Recordarle a ${f.nombre}'),
          content: Text('${f.nombre} no tiene la app: no le llega el aviso. Escríbele tú.'),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('Cancelar')),
            if (f.telefono != null)
              FilledButton(onPressed: () => cerrarUnaVez(d, true), child: const Text('Escribirle por WhatsApp')),
          ],
        ),
      );
      if (escribir == true && f.telefono != null) {
        abrirEnlaceUnaVez(urlWhatsApp(f.telefono!,
            texto: mensajeDeRecordatorio(nombre: f.nombre, monto: f.monto, san: _a.san.nombre, dia: dia, moneda: _a.san.moneda)));
      }
      return;
    }
    final String? eleccion = await showDialog<String>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text('Recordarle a ${f.nombre}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Le llegará un aviso en MiSan: le falta enviarte ${_a.san.dinero(f.monto)} de tu cobro del $dia.'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => cerrarUnaVez(d, 'whatsapp'),
              child: const Text('Recordarle por WhatsApp'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, 'no'), child: const Text('Cancelar')),
          FilledButton(onPressed: () => cerrarUnaVez(d, 'enviar'), child: const Text('Enviar recordatorio')),
        ],
      ),
    );
    if (eleccion == 'whatsapp' && mounted) _recordarPorWhatsApp(f);
    if (eleccion == 'enviar' && mounted) await _recordar(f);
  }

  PagoReal _pagoDe(FilaDetalleCobro f) {
    for (final PagoReal p in sanesReales.libro.pagos) {
      if (p.id == f.pagoId) return p;
    }
    return PagoReal(
      id: f.pagoId!,
      fechaId: _fechaId,
      de: f.miembroId ?? '',
      para: '',
      tipo: 'cuota',
      monto: f.monto,
      estado: 'enviado',
      comprobante: f.capturaPath,
      enviadoTexto: f.enviado,
    );
  }

  /// «Anotar que X pagó»: quien organiza anota el pago de una persona sin la app (`anotar_pago_por`).
  Future<void> _anotarQuePago(FilaDetalleCobro f) async {
    final String? id = f.miembroId;
    if (id == null) return;
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text('¿${f.nombre} ya pagó ${_a.san.dinero(f.monto)}?'),
        content: const Text('Queda anotado a tu nombre y lo ve todo el san.'),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('Todavía no')),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: const Text('Sí, ya pagó')),
        ],
      ),
    );
    if (si != true || !mounted) return;
    await unaVez('anotar-pago-$_fechaId-$id', () async {
      try {
        await anotarPagoPorReal(_fechaId, id);
        widget.cambio?.value = true;
        if (mounted) avisar(context, conPunto('Anotamos el pago de ${f.nombre}'));
        await _leer(silencioso: true);
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
      }
    });
  }

  /// Un estado con su icono y su color propio (no es una acción): «Falta» en `error`, «Por confirmar» en
  /// `pendiente` y «Confirmado» en `tintaSuave` con candado.
  Widget _estadoDeAporte(BuildContext context, FilaDetalleCobro f, String texto) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    final (IconData, Color) v = switch (f.estado) {
      EstadoDeAporte.falta || EstadoDeAporte.noLlego => (Icons.error_outline_rounded, col.error),
      EstadoDeAporte.porConfirmar => (Icons.schedule_rounded, col.pendiente),
      EstadoDeAporte.confirmado => (Icons.lock_outline_rounded, col.tintaSuave),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(v.$1, size: 16, color: v.$2)),
        const SizedBox(width: 4),
        Expanded(child: Text(texto, style: t.textTheme.bodyMedium!.copyWith(color: v.$2, fontWeight: FontWeight.w500))),
      ],
    );
  }

  /// Las acciones de una fila son botones de texto en `secundario` (no se confunden con los estados).
  ButtonStyle _estiloAccion(BuildContext context) => TextButton.styleFrom(foregroundColor: context.col.secundario);

  int _confirmados(List<FilaDetalleCobro> filas) =>
      filas.where((FilaDetalleCobro f) => f.estado == EstadoDeAporte.confirmado).length;

  /// Una fila de «Quién te ha pagado» con lo que se puede hacer ahí mismo.
  Widget _filaDeAporte(BuildContext context, FilaDetalleCobro f) {
    final ThemeData t = Theme.of(context);
    final String id = f.miembroId ?? f.nombre;
    final bool faltaOno = f.estado == EstadoDeAporte.falta || f.estado == EstadoDeAporte.noLlego;
    final bool porConfirmar = f.estado == EstadoDeAporte.porConfirmar;
    final bool puedeConfirmar = porConfirmar && _esMio && f.puedoRevisar == true && f.pagoId != null;
    String estadoTexto = f.texto(propio: _esMio);
    if (porConfirmar && f.puedoRevisar == false) estadoTexto = 'Falta que lo confirme ${_a.cobrador.corto}';
    if (faltaOno && _recordados.contains(id)) estadoTexto = 'Le recordaste hoy';
    final TextStyle tenue = t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant);
    // Sin la app: el estado del pago va SIEMPRE en la primera línea; debajo, quién lo anota.
    final bool sinApp = f.sinApp || _sinApp.contains(id);
    final bool yoOrganizo = puedeOrganizar(_a.san);
    final String? notaSinApp = sinApp
        ? (yoOrganizo ? 'Sin la app: lo anotas tú' : 'Sin la app: lo anota ${_organiza()}')
        : null;
    // «Recordarle» no se ofrece a quien no tiene la app, ni se repite si ya se le recordó hoy.
    final bool puedeRec = faltaOno &&
        _esMio &&
        f.miembroId != null &&
        !sinApp &&
        !_recordados.contains(id) &&
        (!modoReal || f.puedeRecordar);
    final bool puedeWhatsApp = faltaOno && _esMio && sinApp && f.telefono != null;
    final bool puedeAnotar = faltaOno && sinApp && yoOrganizo && modoReal && f.miembroId != null;
    final String dia = fechaSinDia(_a.fecha);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(f.nombre, style: t.textTheme.bodyLarge),
                    _estadoDeAporte(context, f, estadoTexto),
                    if (notaSinApp != null) Text(notaSinApp, style: tenue),
                  ],
                ),
              ),
              Text(_a.san.dinero(f.monto), style: t.textTheme.bodyLarge!.copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()])),
            ],
          ),
          if (faltaOno && f.ultimoRecordatorio != null)
            Text('Último recordatorio: ${cuandoTexto(f.ultimoRecordatorio!, DateTime.now())}', style: tenue),
          if (faltaOno && _esMio && !sinApp && !f.puedeRecordar && f.porqueNo != null && !_recordados.contains(id))
            Text(f.porqueNo!, style: tenue),
          if (puedeRec)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: _estiloAccion(context),
                onPressed: _recordando.contains(id) ? null : () => _tocarRecordarle(f),
                child: _recordando.contains(id)
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text('Recordarle a ${f.nombre}'),
              ),
            ),
          // Quien tiene la app y no se le puede (o ya no se le puede) recordar dentro de MiSan: WhatsApp siempre.
          if (modoReal && faltaOno && _esMio && f.miembroId != null && !sinApp && !puedeRec)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: _estiloAccion(context),
                onPressed: () => _recordarPorWhatsApp(f),
                child: const Text('Recordarle por WhatsApp'),
              ),
            ),
          if (puedeWhatsApp)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: _estiloAccion(context),
                onPressed: () => abrirEnlaceUnaVez(urlWhatsApp(f.telefono!,
                    texto: mensajeDeRecordatorio(nombre: f.nombre, monto: f.monto, san: _a.san.nombre, dia: dia, moneda: _a.san.moneda))),
                child: const Text('Escribirle por WhatsApp'),
              ),
            ),
          if (_sinApp.contains(id) && !f.sinApp) Text(conPunto('${f.nombre} no tiene la app'), style: t.textTheme.bodyMedium),
          if (puedeAnotar)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: _estiloAccion(context),
                onPressed: () => _anotarQuePago(f),
                child: Text('Anotar que ${f.nombre} pagó'),
              ),
            ),
          if (puedeConfirmar)
            RevisarPagoTarjeta(
              key: ValueKey<String>('pago-${f.pagoId}'),
              pago: _pagoDe(f),
              nombre: f.nombre,
              repetidoDonde: f.repetido ? (f.repetidoDonde ?? 'otro pago') : null,
              comprobante: f.capturaPath,
              conSinComprobante: true,
              alTerminar: () {
                widget.cambio?.value = true;
                _leer(silencioso: true);
              },
            )
          else if (f.estado == EstadoDeAporte.confirmado)
            // «Ver comprobante · Ver recibo» en una sola fila.
            Wrap(
              spacing: 8,
              children: <Widget>[
                if (f.capturaPath != null)
                  TextButton(
                    style: _estiloAccion(context),
                    onPressed: () => verComprobanteReal(context, nombre: f.nombre, ruta: f.capturaPath),
                    child: const Text('Ver comprobante'),
                  ),
                BotonVerRecibo(pagoId: f.pagoId),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _bloqueComision(ThemeData t, int ganancia) {
    if (!modoReal || ganancia <= 0 || _cargando) return const <Widget>[];
    // Quien cobra por medio de quien organiza no pasa comisión: ya está en la cuenta.
    if (_esMio && _a.san.recibeViaDe(_a.cobrador) == PagoVia.organizadora) return const <Widget>[];
    if (!_esMio && !puedeOrganizar(_a.san)) return const <Widget>[];
    final String? fila = sanesReales.filaDe[_a.san.id]?[_a.cobrador.id];
    if (fila == null) return const <Widget>[];
    final PagoReal? pago = pagoDeComision(sanesReales.libro, _fechaId, fila);
    final EstadoComision estado = estadoDeComision(fecha: _a.fecha, hoy: hoy, pago: pago);
    final List<String> l = textosDeComision(
      estado: estado,
      propio: _esMio,
      organiza: _organiza(),
      cobrador: _a.cobrador.corto,
      monto: _a.san.dinero(ganancia),
      fecha: _a.fecha,
      enviada: pago?.enviado,
      confirmada: pago?.revisado,
    ).map(montoPegado).toList();
    final bool conBoton = _esMio && (estado == EstadoComision.pendiente || estado == EstadoComision.noLlego);
    return <Widget>[
      const SizedBox(height: 20),
      Text('La comisión', style: t.textTheme.titleSmall),
      const SizedBox(height: 4),
      Text(l.first, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
      for (final String x in l.skip(1)) Text(x, style: t.textTheme.bodyMedium),
      if (conBoton)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: BotonEnviarComision(
            fechaId: _fechaId,
            monto: ganancia,
            alTerminar: () {
              widget.cambio?.value = true;
              if (mounted) setState(() {});
              _leer(silencioso: true);
            },
          ),
        ),
    ];
  }

  /// Quién organiza el san, con su nombre corto.
  String _organiza() => _a.san.organizadora.corto;

  /// Las frases de arriba: sin ganancia, de dónde sale lo que llega; con ganancia, lo de los demás, lo que se
  /// le pasa a quien organiza y lo que queda.
  List<String> _frases(List<String> deDonde, int neto, int ganancia) {
    if (ganancia <= 0) return <String>[for (final String l in deDonde) _esMio ? '$l.' : _aTercera('$l.')];
    final String primera = deDonde.isEmpty ? 'Los demás te pagan ${_a.san.dinero(neto + ganancia)}' : deDonde.first;
    return <String>[
      _esMio ? '$primera.' : _aTercera('$primera.'),
      montoPegado('De ahí, ${_a.san.dinero(ganancia)} son la comisión de quien organiza (${_organiza()}).'),
      montoPegado('${_esMio ? 'Te quedan' : 'Le quedan'} ${_a.san.dinero(neto)}.'),
    ];
  }

  String _aTercera(String l) => l.replaceAll('te pagan', 'le pagan').replaceAll('te paga', 'le paga');

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    TextStyle cifras(TextStyle b, {FontWeight? peso}) => b.copyWith(
        fontWeight: peso, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
    final List<FilaDetalleCobro>? filas = _filas;
    final int ganancia = _llega?.ganancia ?? _a.ganancia;
    final CuentaDeCobro? cuenta = filas != null
        ? CuentaDeCobro.deFilas(filas)
        : (_llega != null
            ? CuentaDeCobro.deTotales(neto: _llega!.neto + ganancia, recibido: _llega!.recibido, porConfirmar: _llega!.porConfirmar)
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
            moneda: _a.san.moneda,
          );
    Widget linea(String texto, int monto, {bool fuerte = false, bool resta = false, VoidCallback? alTocar}) => InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(texto, style: fuerte ? t.textTheme.titleSmall : t.textTheme.bodyMedium)),
                Text(resta ? '− ${_a.san.dinero(monto)}' : _a.san.dinero(monto),
                    style: cifras(t.textTheme.bodyMedium!, peso: fuerte ? FontWeight.w700 : null)),
              ],
            ),
          ),
        );
    // Con el san todavía formándose no hay cuotas: nada de cuentas ni de RD$0, solo lo que cobra y cuándo.
    final bool formando = modoReal && sanesReales.estadoDe[_a.san.id] == 'formando';
    int brutoDeFecha = 0;
    if (_a.indice >= 0 && _a.indice < _a.san.cobros.length) {
      for (final Cobro c in _a.san.cobros[_a.indice]) {
        if (c.miembro == _a.cobrador) brutoDeFecha += _a.san.cobroDeUnidades(c.numeros);
      }
    }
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // El título es el encabezado de la hoja (así lo encuentra un lector de pantalla).
                  Semantics(header: true, child: Text(_titulo, style: t.textTheme.titleMedium)),
                  Text(_a.san.nombre, style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ]),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: formando
                  ? <Widget>[
                      Text(textoCobroFormando(_esMio ? 'Tú' : _a.cobrador.corto, _esMio, brutoDeFecha, _a.fecha, moneda: _a.san.moneda),
                          style: t.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text('Quién ${_esMio ? 'te' : 'le'} paga y cuánto sale cuando empiece el san.',
                          style: t.textTheme.bodyLarge),
                    ]
                  : <Widget>[
                if (_cargando) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: t.textTheme.bodyLarge)),
                if (cuenta != null && cuenta.todoLlego)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: t.colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(10)),
                    child: Text('Ya te llegó todo.', style: t.textTheme.bodyLarge),
                  ),
                // 1. Lo que te llega (o «te queda», si hay ganancia de quien organiza).
                if (neto != null) ...<Widget>[
                  Text(
                      ganancia > 0
                          ? (_esMio ? 'Lo que te queda' : 'Lo que le queda')
                          : (_esMio ? 'Lo que te llega' : 'Lo que le llega'),
                      style: t.textTheme.labelLarge),
                  Text(_a.san.dinero(neto), style: cifras(t.textTheme.headlineMedium!, peso: FontWeight.w700)),
                  const SizedBox(height: 4),
                  for (final String f in _frases(deDonde, neto, ganancia)) Text(f, style: t.textTheme.bodyLarge),
                  if (_esMio)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(notaCuotaPropia, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    ),
                  const SizedBox(height: 20),
                ],
                // 2. Quién te ha pagado.
                Text(
                    filas == null || filas.isEmpty
                        ? '¿Quién ${_esMio ? 'te' : 'le'} paga?'
                        : '¿Quién ${_esMio ? 'te' : 'le'} paga? (${_confirmados(filas)} de ${filas.length} '
                            '${_confirmados(filas) == 1 ? 'confirmado' : 'confirmados'})',
                    style: t.textTheme.titleSmall),
                const SizedBox(height: 4),
                if (_sinLista)
                  Text('La lista de quién ha pagado llega en un momento.', style: t.textTheme.bodyMedium)
                else if (filas != null && filas.isEmpty && !_cargando)
                  Text('Nadie tiene que pagar este cobro.', style: t.textTheme.bodyMedium)
                else if (filas != null)
                  for (final FilaDetalleCobro f in filas) _filaDeAporte(context, f),
                // 3. La cuenta.
                if (cuenta != null) ...<Widget>[
                  const SizedBox(height: 20),
                  Text('La cuenta', style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  linea('Ya te llegó', cuenta.llego),
                  if (cuenta.porConfirmar > 0) linea('Esperan que confirmes', cuenta.porConfirmar),
                  linea('Falta', cuenta.falta),
                  const Divider(height: 12),
                  if (ganancia > 0) ...<Widget>[
                    linea(_esMio ? 'Los demás te pagan' : 'Los demás le pagan', cuenta.total, fuerte: true),
                    linea('Comisión de quien organiza (${_organiza()})', ganancia, resta: true),
                    const Divider(height: 12, thickness: 2),
                    linea(_esMio ? 'Te quedan' : 'Le quedan', cuenta.total - ganancia, fuerte: true),
                  ] else
                    linea(_esMio ? 'Total que te toca' : 'Total que le toca', cuenta.total, fuerte: true),
                ],
                // 4. La comisión de quien organiza.
                ..._bloqueComision(t, ganancia),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lee quién ha pagado mi cobro de una fecha (una vez) y se lo da a [construir]; nulo mientras llega o si el
/// servidor no tiene la lista.
class ListaDeCobro extends StatefulWidget {
  const ListaDeCobro({super.key, required this.san, required this.indice, required this.cobrador, required this.construir});

  final San san;
  final int indice;
  final Miembro cobrador;
  final Widget Function(List<FilaDetalleCobro>? filas) construir;

  @override
  State<ListaDeCobro> createState() => _EstadoListaDeCobro();
}

class _EstadoListaDeCobro extends State<ListaDeCobro> {
  List<FilaDetalleCobro>? _filas;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leer());
  }

  Future<void> _leer() async {
    final String? fecha = fechaIdReal(widget.san.id, widget.indice);
    final String? fila = sanesReales.filaDe[widget.san.id]?[widget.cobrador.id];
    if (fecha == null || fila == null) return;
    try {
      final List<FilaDetalleCobro>? r =
          await detalleDeCobroReal(fecha, miembroId: widget.cobrador == yo ? null : fila);
      if (mounted) setState(() => _filas = r);
    } on ErrorDeServidor {
      // Es un dato de más: si no llega, el renglón dice el dinero.
    }
  }

  @override
  Widget build(BuildContext context) => widget.construir(_filas);
}

/// «RD$1,850 + RD$150 de comisión = RD$2,000»: lo que queda más la comisión es lo que pagan los demás.
String textoComprobacionComision(int neto, int comision, {required Moneda moneda}) =>
    montoPegado('${moneda.escribe(neto)} + ${moneda.escribe(comision)} de comisión = ${moneda.escribe(neto + comision)}');

String _d(DateTime d) => fechaSinDia(d);

/// Las líneas del bloque «La comisión»: los textos según en qué va (y el botón solo en «pendiente» y «no llegó»).
/// Sale solo si hay comisión y quien cobra la paga directo (o si quien mira es quien organiza).
List<String> textosDeComision({
  required EstadoComision estado,
  required bool propio,
  required String organiza,
  required String cobrador,
  required String monto,
  required DateTime fecha,
  DateTime? enviada,
  DateTime? confirmada,
}) {
  final String? env = enviada == null ? null : _d(enviada);
  final String? conf = confirmada == null ? null : _d(confirmada);
  if (propio) {
    return switch (estado) {
      EstadoComision.noLlega => <String>['Comisión de $organiza: $monto', 'Se la envías cuando llegue tu cobro, desde el ${_d(fecha)}.'],
      EstadoComision.pendiente => <String>['Te falta mandarle $monto de comisión a $organiza${organiza.endsWith('.') ? '' : '.'}'],
      EstadoComision.enviada => <String>[env == null ? 'Comisión enviada' : 'Comisión enviada el $env', 'Falta que $organiza confirme que le llegó.'],
      EstadoComision.confirmada => <String>[
          'Comisión entregada',
          conf == null ? '$organiza confirmó que le llegó $monto.' : '$organiza confirmó el $conf que le llegó $monto.',
        ],
      EstadoComision.noLlego => <String>['$organiza dice que no le llegó la comisión.'],
    };
  }
  return switch (estado) {
    EstadoComision.noLlega => <String>['Tu comisión: $monto', '$cobrador te la envía cuando llegue su cobro, desde el ${_d(fecha)}.'],
    EstadoComision.pendiente => <String>['A $cobrador le falta enviarte $monto de comisión.'],
    EstadoComision.enviada => <String>[
        env == null ? 'Comisión enviada' : 'Comisión enviada el $env',
        '$cobrador te la envió${env == null ? '' : ' el $env'}: confírmala en Confirmar pagos.',
      ],
    EstadoComision.confirmada => <String>[
        'Comisión entregada',
        conf == null ? 'Confirmaste que te llegó $monto.' : 'Confirmaste el $conf que te llegó $monto.',
      ],
    EstadoComision.noLlego => <String>[conPunto('Dijiste que no te llegó la comisión de $cobrador')],
  };
}

