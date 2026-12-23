import 'package:flutter/material.dart';

import '../../datos.dart' show dineroDe, fechaCorta, hoy, monedaDe, sanPorId;
import '../../idioma.dart';
import '../../real/pagos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../tema.dart';
import '../../widgets/grupo.dart';
import 'comprobante_real.dart' show verComprobanteReal;
import 'pagos_real.dart';
import 'principal_real.dart' show textoPagosLuego;
import 'recibo_real.dart' show BotonVerRecibo;

/// Pagos en computadora, como la maqueta aprobada: el título con «N pagos por confirmar» a la derecha; una tabla
/// (Fecha · San · A quién · Monto · Estado · Comprobante) con «Para ahora», «Más adelante» y «Ya pagados»; y a la
/// derecha el panel «Pagar mi cuota» de la fila elegida (el mismo contenido de la pantalla del teléfono). Las cuotas
/// salen de las mismas funciones que alimentan las filas del teléfono.
class PagosEscritorio extends StatefulWidget {
  const PagosEscritorio({super.key, required this.otras});

  /// Lo demás que el teléfono pone en «Para ahora» y no es una cuota (salidas, cuotas cubiertas, comisiones): con
  /// sus filas y acciones de siempre, debajo de las cuotas.
  final List<Widget> otras;

  @override
  State<PagosEscritorio> createState() => _EstadoPagosEscritorio();
}

class _EstadoPagosEscritorio extends State<PagosEscritorio> {
  /// La fila elegida: «c:<fecha>:<miembro>» (una cuota) o «p:<pago>» (un pago ya confirmado).
  String? _elegida;
  int _limite = 20;

  /// F48: los sanes cuyo grupo de pagos «de antes de MiSan» está abierto.
  final Set<String> _abiertos = <String>{};

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: sanesReales, builder: (BuildContext context, Widget? _) => _contenido(context));

  Widget _contenido(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final LibroReal l = sanesReales.libro;
    final DateTime h = hoy;
    final List<CuotaReal> ahora = cuotasParaAhoraReal();
    final List<({CuotaReal cuota, bool cobro})> adelante = masAdelanteReal();
    final List<PagoReal> pagados = misPagosConfirmadosReal();
    final List<PagoReal> confirmar = l.porConfirmar();
    final String? linea = lineaMasAdelanteReal();

    String claveCuota(CuotaReal c) => 'c:${c.fechaId}:${c.miembroId}';
    String clavePago(PagoReal p) => 'p:${p.id}';
    final Map<String, ArgumentosPagarReal> elegibles = <String, ArgumentosPagarReal>{
      for (final CuotaReal c in ahora) claveCuota(c): ArgumentosPagarReal(c.sanId, c.fechaId),
      for (final ({CuotaReal cuota, bool cobro}) x in adelante)
        if (!x.cobro) claveCuota(x.cuota): ArgumentosPagarReal(x.cuota.sanId, x.cuota.fechaId),
      for (final PagoReal p in pagados)
        if (l.sanDeFecha(p.fechaId) != null) clavePago(p): ArgumentosPagarReal(l.sanDeFecha(p.fechaId)!, p.fechaId),
    };
    // Sin elegir (o si la elegida ya no está): el primer pago de «Para ahora».
    final String? elegida = elegibles.containsKey(_elegida)
        ? _elegida
        : (ahora.isEmpty ? null : claveCuota(ahora.first));
    final ArgumentosPagarReal? args = elegida == null ? null : elegibles[elegida];

    // F48: lo pagado antes de MiSan va en una sola fila por san (donde saldría el primero), que se abre.
    final Map<String, List<PagoReal>> deAntes = <String, List<PagoReal>>{};
    for (final PagoReal p in pagados) {
      final String? sanId = l.sanDeFecha(p.fechaId);
      if (p.antesDeMisan && sanId != null) deAntes.putIfAbsent(sanId, () => pagosDeAntesDe(pagados, sanId));
    }
    deAntes.removeWhere((String _, List<PagoReal> v) => v.length < 2);
    int totalDe(List<PagoReal> g) => g.fold(0, (int a, PagoReal x) => a + x.monto);

    final double anchoMonto = anchoDeLaColumnaMonto(
      context,
      <String>[
        for (final CuotaReal c in ahora) dineroDe(c.sanId, c.montoAPagar),
        for (final ({CuotaReal cuota, bool cobro}) x in adelante)
          x.cobro
              ? (montoQueTeLlega(x.cuota.neto, moneda: monedaDe(x.cuota.sanId)) ?? '')
              : dineroDe(x.cuota.sanId, x.cuota.debe),
        for (final PagoReal p in pagados.take(_limite)) dineroDe(l.sanDeFecha(p.fechaId), p.monto),
        for (final List<PagoReal> g in deAntes.values) dineroDe(l.sanDeFecha(g.first.fechaId), totalDe(g)),
      ],
      conEncima: adelante.any((({CuotaReal cuota, bool cobro}) x) => x.cobro && montoQueTeLlega(x.cuota.neto, moneda: monedaDe(x.cuota.sanId)) != null),
    );

    Widget filaCuota(CuotaReal c) {
      final ({bool atrasada, bool soloFaltaConfirmar}) e = estadoDeMiCuota(c, h);
      final String? rutaEnviada = e.soloFaltaConfirmar ? comprobanteEnviadoReal(c) : null;
      final String quien = quienCobraReal(c.sanId, c.fechaId);
      return FilaTablaPago(
        anchoMonto: anchoMonto,
        key: ValueKey<String>(claveCuota(c)),
        fecha: c.fecha,
        san: sanPorId(c.sanId)?.nombre ?? '',
        aQuien: quien,
        monto: dineroDe(c.sanId, c.montoAPagar),
        // F17: una deuda de antes de MiSan dice de dónde viene, no «Atrasada».
        estado: e.atrasada
            ? (esDeudaDeAntes(c) ? EstadoEnTabla.deAntesDeMisan : EstadoEnTabla.atrasada)
            : (e.soloFaltaConfirmar ? EstadoEnTabla.porConfirmar : EstadoEnTabla.pendiente),
        comprobante: rutaEnviada == null
            ? null
            : TextButton(
                onPressed: () => verComprobanteReal(context, nombre: quien.isEmpty ? '' : tr('a {quien}', {'quien': quien}), ruta: rutaEnviada),
                child: Text(tr('Ver comprobante')),
              ),
        elegida: elegida == claveCuota(c),
        alElegir: () => setState(() => _elegida = claveCuota(c)),
      );
    }

    Widget filaAdelante(({CuotaReal cuota, bool cobro}) x) {
      if (!x.cobro) {
        final CuotaReal c = x.cuota;
        return FilaTablaPago(
          anchoMonto: anchoMonto,
          key: ValueKey<String>(claveCuota(c)),
          fecha: c.fecha,
          san: sanPorId(c.sanId)?.nombre ?? '',
          aQuien: quienCobraReal(c.sanId, c.fechaId),
          monto: dineroDe(c.sanId, c.debe),
          elegida: elegida == claveCuota(c),
          alElegir: () => setState(() => _elegida = claveCuota(c)),
        );
      }
      final CuotaReal c = x.cuota;
      return FilaTablaPago(
        anchoMonto: anchoMonto,
        key: ValueKey<String>('cobro:${c.fechaId}'),
        fecha: c.fecha,
        san: sanPorId(c.sanId)?.nombre ?? '',
        aQuien: '',
        monto: montoQueTeLlega(c.neto, moneda: monedaDe(c.sanId)) ?? '',
        encimaDelMonto: montoQueTeLlega(c.neto, moneda: monedaDe(c.sanId)) == null ? null : tr('Te llegan'),
        estado: EstadoEnTabla.cobras,
      );
    }

    Widget filaPagado(PagoReal p) {
      final DateTime? dia = l.diaDeFecha(p.fechaId);
      final String? sanId = l.sanDeFecha(p.fechaId);
      return FilaTablaPago(
        anchoMonto: anchoMonto,
        key: ValueKey<String>(clavePago(p)),
        fecha: dia,
        san: sanId == null ? '' : (sanPorId(sanId)?.nombre ?? ''),
        aQuien: l.nombreDe(p.para),
        monto: dineroDe(sanId, p.monto),
        estado: p.antesDeMisan ? EstadoEnTabla.antesDeMisan : EstadoEnTabla.confirmado,
        comprobante: BotonVerRecibo(pagoId: p.id),
        elegida: elegida == clavePago(p),
        alElegir: sanId == null ? null : () => setState(() => _elegida = clavePago(p)),
      );
    }

    List<Widget> filasPagadas() {
      final Set<String> puestos = <String>{};
      final List<Widget> r = <Widget>[];
      for (final PagoReal p in pagados.take(_limite)) {
        final String? sanId = l.sanDeFecha(p.fechaId);
        final List<PagoReal>? grupo = sanId == null ? null : deAntes[sanId];
        if (sanId == null || grupo == null || !p.antesDeMisan) {
          r.add(filaPagado(p));
          continue;
        }
        if (!puestos.add(sanId)) continue;
        final bool abierto = _abiertos.contains(sanId);
        r.add(FilaTablaPago(
          anchoMonto: anchoMonto,
          key: ValueKey<String>('antes:$sanId'),
          fecha: null,
          fechaTexto: textoRangoDeAntes(grupo),
          san: sanPorId(sanId)?.nombre ?? '',
          aQuien: tr('{grupo} cuotas', {'grupo': grupo.length}),
          monto: dineroDe(sanId, totalDe(grupo)),
          estado: EstadoEnTabla.antesDeMisan,
          comprobante: TextButton(
            onPressed: () => setState(() => abierto ? _abiertos.remove(sanId) : _abiertos.add(sanId)),
            child: Text(abierto ? tr('Ocultar') : tr('Ver las {grupo}', {'grupo': grupo.length})),
          ),
        ));
        if (abierto) {
          for (final PagoReal x in grupo) {
            r.add(filaPagado(x));
          }
        }
      }
      return r;
    }

    final Widget tabla = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _EncabezadoTabla(anchoMonto: anchoMonto),
        _Seccion(titulo: tr('Para ahora')),
        if (ahora.isEmpty && widget.otras.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(tr('Nada por ahora'), style: t.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(textoPagosLuego, style: t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
              ],
            ),
          ),
        for (final CuotaReal c in ahora) filaCuota(c),
        if (widget.otras.isNotEmpty)
          Grupo(margen: const EdgeInsets.only(top: 12), borde: true, sangria: 72, hijos: widget.otras),
        if (adelante.isNotEmpty) ...<Widget>[
          _Seccion(titulo: tr('Más adelante'), nota: linea),
          for (final ({CuotaReal cuota, bool cobro}) x in adelante) filaAdelante(x),
        ],
        if (pagados.isNotEmpty) ...<Widget>[
          _Seccion(titulo: tr('Ya pagados')),
          ...filasPagadas(),
          if (pagados.length > _limite)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => setState(() => _limite += 20), child: Text(tr('Ver más'))),
            ),
        ],
      ],
    );

    final Widget panel = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: k.tarjeta,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.borde),
        boxShadow: <BoxShadow>[BoxShadow(color: k.tinta.withValues(alpha: 0.06), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: args == null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(tr('Nada por ahora'), style: t.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(textoPagosLuego, style: t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
              ],
            )
          : PantallaPagarReal(key: ValueKey<String>('panel-${args.sanId}-${args.fechaId}'), args: args, enPanel: true),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(header: true, child: Text(tr('Pagos'), style: estiloTitulo(52, altura: 1.1, color: k.tinta))),
                  const SizedBox(height: 4),
                  Text(tr('Tus cuotas y lo que falta confirmar'),
                      style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                ],
              ),
            ),
            if (confirmar.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pushNamed('/validar'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(textoPagosPorConfirmar(confirmar.length)),
              ),
          ],
        ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints cs) {
            // Angosto (cerca de 1024): el panel va debajo de la tabla.
            if (cs.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[tabla, const SizedBox(height: 24), panel],
              );
            }
            final double der = (cs.maxWidth * 0.32).clamp(320, 344).toDouble();
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: tabla),
                const SizedBox(width: 28),
                SizedBox(width: der, child: panel),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Columnas de la tabla (proporciones de la maqueta). La del monto (índice 3) no va en proporción: mide lo que mide
/// el monto más largo, para que una cifra nunca se corte; las demás se reparten el resto.
const List<int> _columnas = <int>[11, 22, 17, 0, 20, 17];

/// Lo mínimo que conservan las columnas de san y «a quién» (80 px de texto y su hueco); si no alcanza, ceden antes
/// el comprobante, el estado y la fecha, hasta [_minimoQueCede].
const double _minimoNombres = 88;
const double _minimoQueCede = 56;

/// El ancho de cada columna (menos la del monto) cuando quedan [resto] px para ellas.
List<double> _reparto(double resto) {
  final int total = _columnas.fold(0, (int a, int b) => a + b);
  final List<double> w = <double>[for (final int f in _columnas) resto <= 0 ? 0 : resto * f / total];
  for (final int nombre in const <int>[1, 2]) {
    for (final int cede in const <int>[5, 4, 0]) {
      final double falta = _minimoNombres - w[nombre];
      if (falta <= 0) break;
      final double puede = w[cede] - _minimoQueCede;
      if (puede <= 0) continue;
      final double toma = falta < puede ? falta : puede;
      w[cede] -= toma;
      w[nombre] += toma;
    }
  }
  return w;
}

/// Lo que se deja a la derecha del monto, antes del estado.
const double _despuesDelMonto = 12;

TextStyle _estiloCifra(BuildContext context) => TextStyle(
      fontFamily: familiaLetra,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: context.col.tinta,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

TextStyle _estiloEncima(BuildContext context) =>
    TextStyle(fontFamily: familiaLetra, fontSize: 13, color: context.col.tintaSuave);

/// El ancho de la columna del monto: lo que mide el más largo de [montos] (y «Te llegan», y el rótulo «MONTO»), con
/// la escala de letra de la persona.
double anchoDeLaColumnaMonto(BuildContext context, Iterable<String> montos, {bool conEncima = false}) {
  final TextScaler escala = MediaQuery.textScalerOf(context);
  // Se mide con el mismo estilo que pinta el Text: el heredado (DefaultTextStyle) mezclado con el propio.
  final TextStyle heredado = DefaultTextStyle.of(context).style;
  double medir(String t, TextStyle e) {
    final TextPainter p = TextPainter(
      text: TextSpan(text: t, style: heredado.merge(e)),
      textDirection: TextDirection.ltr,
      textScaler: escala,
      maxLines: 1,
    )..layout();
    final double w = p.width;
    p.dispose();
    return w;
  }

  double m = medir(tr('MONTO'), _rotulo(context));
  for (final String t in montos) {
    final double w = medir(t, _estiloCifra(context));
    if (w > m) m = w;
  }
  if (conEncima) {
    final double w = medir(tr('Te llegan'), _estiloEncima(context));
    if (w > m) m = w;
  }
  // Un poco de holgura por el redondeo del trazado.
  return m.ceilToDouble() + 6 + _despuesDelMonto;
}

TextStyle _rotulo(BuildContext context) => TextStyle(
      fontFamily: familiaLetra,
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 1,
      color: context.col.tintaSuave,
    );

class _EncabezadoTabla extends StatelessWidget {
  const _EncabezadoTabla({required this.anchoMonto});

  final double anchoMonto;

  @override
  Widget build(BuildContext context) {
    final List<String> rotulos = <String>[tr('FECHA'), 'SAN', tr('¿A QUIÉN?'), tr('MONTO'), tr('ESTADO'), tr('COMPROBANTE')];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.col.tinta, width: 2))),
      child: LayoutBuilder(builder: (BuildContext context, BoxConstraints cs) {
        final List<double> w = _reparto(cs.maxWidth - anchoMonto);
        return Row(
        children: <Widget>[
          for (int i = 0; i < rotulos.length; i++)
            if (i == 3)
              SizedBox(
                width: anchoMonto,
                child: Padding(
                  padding: const EdgeInsets.only(right: _despuesDelMonto),
                  child: Text(rotulos[i], softWrap: false, textAlign: TextAlign.end, style: _rotulo(context)),
                ),
              )
            else
              SizedBox(
                width: w[i],
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    rotulos[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _rotulo(context),
                  ),
                ),
              ),
        ],
      );
      }),
    );
  }
}

/// «Para ahora», «Más adelante», «Ya pagados»: título en Fraunces con raya y, si hay, una nota al lado.
class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, this.nota});

  final String titulo;
  final String? nota;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.tinta, width: 1))),
      child: Wrap(
        spacing: 14,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Semantics(header: true, child: Text(titulo, style: estiloTitulo(22, color: k.tinta))),
          if (nota != null)
            Text(nota!, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
        ],
      ),
    );
  }
}

/// El estado de una fila de la tabla.
enum EstadoEnTabla { atrasada, deAntesDeMisan, pendiente, porConfirmar, confirmado, antesDeMisan, cobras }

/// Una fila de la tabla de Pagos: se lee entera (cada texto en su nodo) y se elige con un toque o con el teclado.
class FilaTablaPago extends StatelessWidget {
  const FilaTablaPago({
    super.key,
    required this.fecha,
    this.fechaTexto,
    required this.san,
    required this.aQuien,
    required this.monto,
    this.encimaDelMonto,
    this.estado,
    this.comprobante,
    this.elegida = false,
    this.alElegir,
    this.anchoMonto,
  });

  /// El ancho de la columna del monto, el mismo en toda la tabla (ver [anchoDeLaColumnaMonto]). Sin él, la fila
  /// mide su propio monto.
  final double? anchoMonto;

  final DateTime? fecha;

  /// En vez de la fecha (una fila que agrupa varias): «del 12 nov al 10 dic».
  final String? fechaTexto;
  final String san;
  final String aQuien;
  final String monto;

  /// «Te llegan» sobre el monto (fechas en que cobro).
  final String? encimaDelMonto;
  final EstadoEnTabla? estado;
  final Widget? comprobante;
  final bool elegida;
  final VoidCallback? alElegir;

  Widget _estado(BuildContext context) {
    final ColoresMiSan k = context.col;
    final EstadoEnTabla? e = estado;
    if (e == null) return ExcludeSemantics(child: Text('—', style: TextStyle(color: k.tintaSuave)));
    final (String texto, Color color, IconData? icono) = switch (e) {
      EstadoEnTabla.atrasada => (tr('Atrasada'), k.error, Icons.schedule_rounded),
      EstadoEnTabla.deAntesDeMisan => (tr('De antes de MiSan'), k.error, Icons.schedule_rounded),
      EstadoEnTabla.pendiente => (tr('Pendiente'), k.pendiente, null),
      EstadoEnTabla.porConfirmar => (tr('Por confirmar'), k.pendiente, null),
      EstadoEnTabla.confirmado => (tr('Confirmado'), k.tinta, Icons.check_rounded),
      EstadoEnTabla.antesDeMisan => (textoPagadoAntes, k.tinta, Icons.check_rounded),
      EstadoEnTabla.cobras => (tr('No pagas, cobras.'), k.tinta, null),
    };
    return Row(
      children: <Widget>[
        if (icono != null)
          Icon(icono, size: 16, color: color)
        else
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            texto,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: familiaLetra, fontSize: 14, fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final TextStyle base = TextStyle(fontFamily: familiaLetra, fontSize: 15, color: k.tinta);
    final TextStyle suave = TextStyle(fontFamily: familiaLetra, fontSize: 13, color: k.tintaSuave);
    final TextStyle cifra = _estiloCifra(context);
    final double wMonto =
        anchoMonto ?? anchoDeLaColumnaMonto(context, <String>[monto], conEncima: encimaDelMonto != null);
    final String dia = fecha == null ? '' : fechaCorta(fecha!).split(' ').first;
    // F47: la fecha corta lleva el año solo si queda lejos (la misma regla del teléfono).
    final String corta = fechaTexto ?? (fecha == null ? '' : fechaSinDiaDePago(fecha!));
    final Widget fila = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: elegida ? k.tarjeta : null,
        borderRadius: elegida ? BorderRadius.circular(8) : null,
        border: elegida
            ? Border(left: BorderSide(color: k.primario, width: 3))
            : Border(bottom: BorderSide(color: k.borde)),
      ),
      child: LayoutBuilder(builder: (BuildContext context, BoxConstraints cs) {
        final List<double> w = _reparto(cs.maxWidth - wMonto);
        Widget celda(int i, Widget hijo) => SizedBox(
              width: w[i],
              child: Padding(padding: const EdgeInsets.only(right: 8), child: hijo),
            );
        return Row(
        children: <Widget>[
          celda(
            0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(corta, maxLines: 2, style: cifra),
                if (dia.isNotEmpty) Text(dia, maxLines: 1, overflow: TextOverflow.ellipsis, style: suave),
              ],
            ),
          ),
          celda(1, Text(san, maxLines: 2, overflow: TextOverflow.ellipsis, style: base)),
          celda(
            2,
            aQuien.isEmpty
                ? ExcludeSemantics(child: Text('—', style: suave))
                : Text(aQuien, maxLines: 2, overflow: TextOverflow.ellipsis, style: base),
          ),
          // Un monto nunca se corta: su columna mide lo que mide la cifra más larga.
          SizedBox(
            width: wMonto,
            child: Padding(
              padding: const EdgeInsets.only(right: _despuesDelMonto),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (encimaDelMonto != null) Text(encimaDelMonto!, softWrap: false, style: _estiloEncima(context)),
                  Text(monto, softWrap: false, textAlign: TextAlign.end, style: cifra),
                ],
              ),
            ),
          ),
          celda(4, _estado(context)),
          celda(
            5,
            Align(
              alignment: Alignment.centerLeft,
              child: comprobante ?? ExcludeSemantics(child: Text('—', style: suave)),
            ),
          ),
        ],
      );
      }),
    );
    return Semantics(
      container: true,
      button: alElegir != null,
      selected: elegida,
      child: alElegir == null ? fila : InkWell(onTap: alElegir, borderRadius: BorderRadius.circular(8), child: fila),
    );
  }
}
