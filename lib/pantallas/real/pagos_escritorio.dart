import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../datos.dart' show fechaCorta, fechaSinDia, hoy, rd, sanPorId;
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

    Widget filaCuota(CuotaReal c) {
      final ({bool atrasada, bool soloFaltaConfirmar}) e = estadoDeMiCuota(c, h);
      final String? captura = e.soloFaltaConfirmar ? comprobanteEnviadoReal(c) : null;
      final String quien = quienCobraReal(c.sanId, c.fechaId);
      return FilaTablaPago(
        key: ValueKey<String>(claveCuota(c)),
        fecha: c.fecha,
        san: sanPorId(c.sanId)?.nombre ?? '',
        aQuien: quien,
        monto: rd(c.porMandar > 0 ? c.porMandar : c.debe),
        estado: e.atrasada
            ? EstadoEnTabla.atrasada
            : (e.soloFaltaConfirmar ? EstadoEnTabla.porConfirmar : EstadoEnTabla.pendiente),
        comprobante: captura == null
            ? null
            : TextButton(
                onPressed: () => verComprobanteReal(context, nombre: quien.isEmpty ? '' : 'a $quien', ruta: captura),
                child: const Text('Ver comprobante'),
              ),
        elegida: elegida == claveCuota(c),
        alElegir: () => setState(() => _elegida = claveCuota(c)),
      );
    }

    Widget filaAdelante(({CuotaReal cuota, bool cobro}) x) {
      if (!x.cobro) {
        final CuotaReal c = x.cuota;
        return FilaTablaPago(
          key: ValueKey<String>(claveCuota(c)),
          fecha: c.fecha,
          san: sanPorId(c.sanId)?.nombre ?? '',
          aQuien: quienCobraReal(c.sanId, c.fechaId),
          monto: rd(c.debe),
          elegida: elegida == claveCuota(c),
          alElegir: () => setState(() => _elegida = claveCuota(c)),
        );
      }
      final CuotaReal c = x.cuota;
      return FilaTablaPago(
        key: ValueKey<String>('cobro:${c.fechaId}'),
        fecha: c.fecha,
        san: sanPorId(c.sanId)?.nombre ?? '',
        aQuien: '',
        monto: c.neto > 0 ? rd(c.neto) : '',
        encimaDelMonto: c.neto > 0 ? 'Te llegan' : null,
        estado: EstadoEnTabla.cobras,
      );
    }

    Widget filaPagado(PagoReal p) {
      final DateTime? dia = l.diaDeFecha(p.fechaId);
      final String? sanId = l.sanDeFecha(p.fechaId);
      return FilaTablaPago(
        key: ValueKey<String>(clavePago(p)),
        fecha: dia,
        san: sanId == null ? '' : (sanPorId(sanId)?.nombre ?? ''),
        aQuien: l.nombreDe(p.para),
        monto: rd(p.monto),
        estado: EstadoEnTabla.confirmado,
        comprobante: BotonVerRecibo(pagoId: p.id),
        elegida: elegida == clavePago(p),
        alElegir: sanId == null ? null : () => setState(() => _elegida = clavePago(p)),
      );
    }

    final Widget tabla = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _EncabezadoTabla(),
        _Seccion(titulo: 'Para ahora'),
        if (ahora.isEmpty && widget.otras.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Nada por ahora', style: t.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(textoPagosLuego, style: t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
              ],
            ),
          ),
        for (final CuotaReal c in ahora) filaCuota(c),
        if (widget.otras.isNotEmpty)
          Grupo(margen: const EdgeInsets.only(top: 12), borde: true, sangria: 72, hijos: widget.otras),
        if (adelante.isNotEmpty) ...<Widget>[
          _Seccion(titulo: 'Más adelante', nota: linea),
          for (final ({CuotaReal cuota, bool cobro}) x in adelante) filaAdelante(x),
        ],
        if (pagados.isNotEmpty) ...<Widget>[
          _Seccion(titulo: 'Ya pagados'),
          for (final PagoReal p in pagados.take(_limite)) filaPagado(p),
          if (pagados.length > _limite)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => setState(() => _limite += 20), child: const Text('Ver más')),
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
                Text('Nada por ahora', style: t.textTheme.titleMedium),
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
                  Semantics(header: true, child: Text('Pagos', style: estiloTitulo(52, altura: 1.1, color: k.tinta))),
                  const SizedBox(height: 4),
                  Text('Tus cuotas y lo que falta confirmar',
                      style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                ],
              ),
            ),
            if (confirmar.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pushNamed('/validar'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(confirmar.length == 1 ? '1 pago por confirmar' : '${confirmar.length} pagos por confirmar'),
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

/// Columnas de la tabla (proporciones de la maqueta).
const List<int> _columnas = <int>[11, 22, 17, 14, 20, 17];

TextStyle _rotulo(BuildContext context) => TextStyle(
      fontFamily: familiaLetra,
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 1,
      color: context.col.tintaSuave,
    );

class _EncabezadoTabla extends StatelessWidget {
  const _EncabezadoTabla();

  @override
  Widget build(BuildContext context) {
    const List<String> rotulos = <String>['FECHA', 'SAN', 'A QUIÉN', 'MONTO', 'ESTADO', 'COMPROBANTE'];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.col.tinta, width: 2))),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < rotulos.length; i++)
            Expanded(
              flex: _columnas[i],
              child: Padding(
                padding: EdgeInsets.only(right: i == 3 ? 12 : 8),
                child: Text(
                  rotulos[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: i == 3 ? TextAlign.end : TextAlign.start,
                  style: _rotulo(context),
                ),
              ),
            ),
        ],
      ),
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
enum EstadoEnTabla { atrasada, pendiente, porConfirmar, confirmado, cobras }

/// Una fila de la tabla de Pagos: se lee entera (cada texto en su nodo) y se elige con un toque o con el teclado.
class FilaTablaPago extends StatelessWidget {
  const FilaTablaPago({
    super.key,
    required this.fecha,
    required this.san,
    required this.aQuien,
    required this.monto,
    this.encimaDelMonto,
    this.estado,
    this.comprobante,
    this.elegida = false,
    this.alElegir,
  });

  final DateTime? fecha;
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
      EstadoEnTabla.atrasada => ('Atrasada', k.error, Icons.schedule_rounded),
      EstadoEnTabla.pendiente => ('Pendiente', k.pendiente, null),
      EstadoEnTabla.porConfirmar => ('Por confirmar', k.pendiente, null),
      EstadoEnTabla.confirmado => ('Confirmado', k.tinta, Icons.check_rounded),
      EstadoEnTabla.cobras => ('No pagas, cobras.', k.tinta, null),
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
    final TextStyle cifra = base.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    Widget celda(int i, Widget hijo) => Expanded(
          flex: _columnas[i],
          child: Padding(padding: EdgeInsets.only(right: i == 3 ? 12 : 8), child: hijo),
        );
    final String dia = fecha == null ? '' : fechaCorta(fecha!).split(' ').first;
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
      child: Row(
        children: <Widget>[
          celda(
            0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(fecha == null ? '' : fechaSinDia(fecha!), maxLines: 1, style: cifra),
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
          celda(
            3,
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                if (encimaDelMonto != null) Text(encimaDelMonto!, style: suave),
                Text(monto, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: cifra),
              ],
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
      ),
    );
    return Semantics(
      container: true,
      button: alElegir != null,
      selected: elegida,
      child: alElegir == null ? fila : InkWell(onTap: alElegir, borderRadius: BorderRadius.circular(8), child: fila),
    );
  }
}
