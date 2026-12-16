import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../tema.dart';

/// Cómo va una fecha de cobro en la línea de Cobros (computadora).
enum EstadoPuesto {
  /// Cobrada y confirmada (o entregada): va apagada, con candado.
  cobrada,

  /// Ya pasó, pero no se sabe si se cobró del todo: apagada, sin candado.
  pasada,

  /// Ya pasó y faltan cuotas por pagar: marcada en el color del botón, con reloj.
  faltan,

  /// La próxima fecha: en oro y más grande.
  proxima,

  /// Todavía no llega.
  porVenir,
}

/// Lo que dice un puesto de la línea: su número, quién cobra, la fecha corta y cómo va.
class PuestoDeCobro {
  const PuestoDeCobro({
    required this.numero,
    required this.nombre,
    required this.fecha,
    required this.estado,
    this.mio = false,
    this.faltan = 0,
  });

  final int numero;
  final String nombre;

  /// «15 dic».
  final String fecha;
  final EstadoPuesto estado;

  /// Cobro yo en esta fecha («TÚ» encima del cuadro).
  final bool mio;

  /// Cuántas cuotas faltan por pagar (solo con [EstadoPuesto.faltan]).
  final int faltan;
}

/// Leyenda de la línea: «Cobrada y confirmada», «Faltan por pagar» y «Próxima».
class LeyendaDeCobros extends StatelessWidget {
  const LeyendaDeCobros({super.key});

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    Widget item(BoxDecoration d, String texto) => Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 12, height: 12, decoration: d),
            const SizedBox(width: 7),
            Text(texto, style: TextStyle(fontFamily: familiaLetra, fontSize: 13, color: k.tintaSuave)),
          ],
        );
    return Wrap(
      spacing: 20,
      runSpacing: 4,
      children: <Widget>[
        item(BoxDecoration(color: k.borde, borderRadius: BorderRadius.circular(3)), 'Cobrada y confirmada'),
        item(
          BoxDecoration(
            color: k.tarjeta,
            border: Border.all(color: k.primario, width: 2),
            borderRadius: BorderRadius.circular(3),
          ),
          'Faltan por pagar',
        ),
        item(BoxDecoration(color: k.acento, borderRadius: BorderRadius.circular(3)), 'Próxima'),
      ],
    );
  }
}

/// Cobros en computadora: un cuadro por fecha, de lado a lado y unidos por una raya (llena hasta la próxima,
/// punteada después). Si no caben (por ejemplo 20 fechas), se parte en filas parejas.
class LineaDeCobros extends StatelessWidget {
  const LineaDeCobros({super.key, required this.puestos, this.alTocar});

  final List<PuestoDeCobro> puestos;

  /// Al tocar el puesto de índice i (desde 0).
  final void Function(int indice)? alTocar;

  /// Lo mínimo que mide un puesto a lo ancho.
  static const double anchoMinimo = 88;

  @override
  Widget build(BuildContext context) {
    if (puestos.isEmpty) return const SizedBox.shrink();
    return Semantics(
      container: true,
      label: 'Fechas de cobro, en orden',
      explicitChildNodes: true,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints cs) {
          final int n = puestos.length;
          final int caben = math.max(1, (cs.maxWidth / anchoMinimo).floor());
          final int filas = (n / caben).ceil();
          final int porFila = (n / filas).ceil();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int f = 0; f < filas; f++)
                Padding(
                  padding: EdgeInsets.only(top: f == 0 ? 0 : 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (int j = 0; j < porFila; j++)
                        Expanded(
                          child: f * porFila + j < n
                              ? _puesto(f * porFila + j, primero: j == 0, ultimo: j == porFila - 1 || f * porFila + j == n - 1)
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _puesto(int i, {required bool primero, required bool ultimo}) {
    bool llena(int j) => j >= 0 && j < puestos.length && puestos[j].estado != EstadoPuesto.porVenir;
    return PuestoDeCobroVista(
      puesto: puestos[i],
      rayaIzquierda: primero ? null : llena(i),
      rayaDerecha: ultimo ? null : llena(i + 1),
      alTocar: alTocar == null ? null : () => alTocar!(i),
    );
  }
}

/// Un puesto de la línea de Cobros: el cuadro con el número y, debajo, quién cobra, la fecha y cómo va.
class PuestoDeCobroVista extends StatelessWidget {
  const PuestoDeCobroVista({
    super.key,
    required this.puesto,
    this.rayaIzquierda,
    this.rayaDerecha,
    this.alTocar,
  });

  final PuestoDeCobro puesto;

  /// La raya hacia el puesto de la izquierda (llena o punteada); nula si no hay.
  final bool? rayaIzquierda;
  final bool? rayaDerecha;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final PuestoDeCobro p = puesto;
    final bool apagado = p.estado == EstadoPuesto.cobrada || p.estado == EstadoPuesto.pasada;
    final bool proxima = p.estado == EstadoPuesto.proxima;
    final double lado = proxima ? 60 : 46;
    final Color fondo = switch (p.estado) {
      EstadoPuesto.cobrada || EstadoPuesto.pasada => k.borde,
      EstadoPuesto.proxima => k.acento,
      _ => k.tarjeta,
    };
    final Color cifra = switch (p.estado) {
      EstadoPuesto.cobrada || EstadoPuesto.pasada => k.tintaSuave.withValues(alpha: 0.75),
      EstadoPuesto.faltan => k.secundario,
      _ => k.tinta,
    };
    final Border? borde = switch (p.estado) {
      EstadoPuesto.faltan => Border.all(color: k.primario, width: 2),
      EstadoPuesto.porVenir => Border.all(color: k.contorno.withValues(alpha: 0.5), width: 1.5),
      _ => null,
    };
    final TextStyle chico = TextStyle(
      fontFamily: familiaLetra,
      fontSize: 13,
      color: apagado ? k.tintaSuave.withValues(alpha: 0.8) : k.tintaSuave,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final Widget cuadro = Container(
      width: lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
        border: borde,
        boxShadow: proxima
            ? <BoxShadow>[BoxShadow(color: k.primario.withValues(alpha: 0.22), blurRadius: 16, offset: const Offset(0, 6))]
            : null,
      ),
      child: Text(
        '${p.numero}',
        style: estiloTitulo(proxima ? 28 : 20, peso: FontWeight.w700, color: cifra),
      ),
    );
    Widget? insignia;
    if (p.estado == EstadoPuesto.cobrada) {
      insignia = Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(color: k.superficie, shape: BoxShape.circle),
        child: Icon(Icons.lock_outline_rounded, size: 13, color: k.contorno),
      );
    } else if (p.estado == EstadoPuesto.faltan) {
      insignia = Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: k.error, shape: BoxShape.circle),
        child: const Icon(Icons.schedule_rounded, size: 14, color: Colors.white),
      );
    }
    final Widget conAdornos = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: <Widget>[
        cuadro,
        if (insignia != null) Positioned(right: -7, bottom: -7, child: ExcludeSemantics(child: insignia)),
        if (p.mio)
          Positioned(
            top: -11,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: k.primario,
                borderRadius: BorderRadius.circular(5),
                boxShadow: <BoxShadow>[BoxShadow(color: k.superficie, spreadRadius: 2)],
              ),
              child: Text(
                'TÚ',
                style: TextStyle(
                  fontFamily: familiaLetra,
                  fontSize: 10,
                  height: 1.6,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: k.sobrePrimario,
                ),
              ),
            ),
          ),
      ],
    );
    final Widget contenido = CustomPaint(
      painter: _Raya(
        izquierda: rayaIzquierda,
        derecha: rayaDerecha,
        llena: k.contorno.withValues(alpha: 0.55),
        punteada: k.contorno.withValues(alpha: 0.4),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(height: 60, child: Center(child: conAdornos)),
            const SizedBox(height: 8),
            Text(
              p.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: familiaLetra,
                fontSize: 15,
                fontWeight: proxima ? FontWeight.w700 : FontWeight.w600,
                color: apagado ? k.tintaSuave.withValues(alpha: 0.8) : k.tinta,
              ),
            ),
            Text(p.fecha, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: chico),
            if (p.estado == EstadoPuesto.faltan && p.faltan > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Faltan ${p.faltan} por pagar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: familiaLetra, fontSize: 12, fontWeight: FontWeight.w600, color: k.error),
                ),
              ),
            if (proxima)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: k.secundarioClaro, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  'PRÓXIMA',
                  style: TextStyle(
                    fontFamily: familiaLetra,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.66,
                    color: k.tinta,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      button: alTocar != null,
      child: alTocar == null
          ? contenido
          : InkWell(borderRadius: BorderRadius.circular(12), onTap: alTocar, child: contenido),
    );
  }
}

/// La raya que une los puestos, a la altura del centro del cuadro: la mitad izquierda va hacia el puesto anterior
/// y la derecha hacia el siguiente; llena hasta la próxima fecha, punteada después.
class _Raya extends CustomPainter {
  _Raya({required this.izquierda, required this.derecha, required this.llena, required this.punteada});

  final bool? izquierda;
  final bool? derecha;
  final Color llena;
  final Color punteada;

  static const double _y = 14 + 30;

  void _tramo(Canvas canvas, double x0, double x1, bool lleno) {
    if (lleno) {
      canvas.drawLine(
        Offset(x0, _y),
        Offset(x1, _y),
        Paint()
          ..color = llena
          ..strokeWidth = 3,
      );
      return;
    }
    final Paint p = Paint()
      ..color = punteada
      ..strokeWidth = 2;
    for (double x = x0; x < x1; x += 9) {
      canvas.drawLine(Offset(x, _y), Offset(math.min(x + 5, x1), _y), p);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double medio = size.width / 2;
    if (izquierda != null) _tramo(canvas, 0, medio, izquierda!);
    if (derecha != null) _tramo(canvas, medio, size.width, derecha!);
  }

  @override
  bool shouldRepaint(_Raya old) =>
      old.izquierda != izquierda || old.derecha != derecha || old.llena != llena || old.punteada != punteada;
}
