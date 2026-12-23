import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../idioma.dart';
import '../tema.dart';
import 'ronda.dart';

export 'ronda.dart' show EstadoPuesto, LeyendaRonda, PuestoRonda;

/// Lo que dice un puesto de la línea: su número, quién cobra, la fecha corta, cómo va (el mismo [EstadoPuesto] de la
/// ronda) y, si ya cobró y alguien debe, quiénes.
class PuestoDeCobro {
  const PuestoDeCobro({
    required this.numero,
    required this.nombre,
    required this.fecha,
    required this.estado,
    this.mio = false,
    this.deben = const <String>[],
  });

  final int numero;
  final String nombre;

  /// «15 dic».
  final String fecha;
  final EstadoPuesto estado;

  /// Cobro yo en esta fecha («Tú» encima del cuadro).
  final bool mio;

  /// Quiénes deben de esta fecha (solo con [EstadoPuesto.entregadaConDeuda]).
  final List<String> deben;

  PuestoRonda get puesto => PuestoRonda(numero: numero, estado: estado, mio: mio, deben: deben);
}

/// Cobros en computadora: un cuadro por fecha, de lado a lado y unidos por una raya (llena hasta la próxima,
/// punteada después). Si no caben (por ejemplo 20 fechas), se parte en filas parejas. Los cuadros son los de la
/// ronda ([AsientoRonda]), más grandes.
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
      label: tr('Fechas de cobro, en orden'),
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
    bool llena(int j) =>
        j >= 0 &&
        j < puestos.length &&
        puestos[j].estado != EstadoPuesto.futura &&
        puestos[j].estado != EstadoPuesto.tuya;
    return PuestoDeCobroVista(
      puesto: puestos[i],
      rayaIzquierda: primero ? null : llena(i),
      rayaDerecha: ultimo ? null : llena(i + 1),
      alTocar: alTocar == null ? null : () => alTocar!(i),
    );
  }
}

/// Un puesto de la línea de Cobros: el cuadro de la ronda con el número y, debajo, quién cobra, la fecha y cómo va
/// («Ana M. debe» si ya cobró y alguien debe; «Próxima» en la que sigue).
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
    final bool yaCobro = p.estado == EstadoPuesto.entregada || p.estado == EstadoPuesto.entregadaConDeuda;
    final bool proxima = p.estado == EstadoPuesto.proxima;
    final TextStyle chico = TextStyle(
      fontFamily: familiaLetra,
      fontSize: 13,
      color: k.tintaSuave,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    Widget sello(String texto, Color fondo, Color letra) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(6),
            boxShadow: <BoxShadow>[BoxShadow(color: k.superficie, spreadRadius: 2)],
          ),
          child: Text(
            texto,
            style: TextStyle(fontFamily: familiaLetra, fontSize: 12, height: 1.4, fontWeight: FontWeight.w700, color: letra),
          ),
        );
    final Widget conAdornos = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: <Widget>[
        AsientoRonda(puesto: p.puesto, lado: proxima ? 60 : 46),
        // «Tú» encima del cuadro, en el color secundario (nunca el rojo de error).
        if (p.mio) Positioned(top: -12, child: ExcludeSemantics(child: sello(leyendaTu, k.secundario, k.tarjeta))),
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
                color: yaCobro ? k.tintaSuave : k.tinta,
              ),
            ),
            Text(p.fecha, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: chico),
            if (p.estado == EstadoPuesto.entregadaConDeuda && p.deben.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  textoDeben(p.deben),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: familiaLetra, fontSize: 12, fontWeight: FontWeight.w600, color: k.error),
                ),
              ),
            if (proxima)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: sello(leyendaProxima, k.secundarioClaro, k.sobreSecundarioClaro),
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
