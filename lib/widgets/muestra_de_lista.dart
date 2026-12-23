import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../idioma.dart';

/// Tabla de ejemplo, de solo lectura, de la lista que se sube o se pega (0.41.1, propuesta D): las cuatro columnas
/// que lee MiSan y tres personas inventadas. Va a su ancho natural y se achica si no cabe (teléfonos de 320). Los
/// nombres de ejemplo no salen en la semántica: el lector de pantalla dice solo las columnas.
class MuestraDeLista extends StatelessWidget {
  const MuestraDeLista({super.key});

  static List<String> get encabezados => <String>[tr('Nombre'), tr('Números'), tr('Teléfono'), tr('Fecha de cobro')];
  // idiomas: fuera
  static const List<List<String>> filas = <List<String>>[
    <String>['Ana Méndez', '1', '809-555-0101', '15 ene'],
    <String>['Luis Peña', '2', '829-555-0102', '30 ene'],
    <String>['Carla Ruiz', '1', '849-555-0103', '15 feb'],
  ];
  // idiomas: dentro

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final MediaQueryData mq = MediaQuery.of(context);
    final TextStyle base = t.textTheme.bodyMedium!.copyWith(fontSize: 13, height: 1.25, color: c.onSurface);
    final TextStyle cabeza = base.copyWith(fontWeight: FontWeight.w600, color: c.onSurfaceVariant);
    Widget celda(String texto, TextStyle estilo, {double? maximo}) {
      final Widget w = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Text(texto, style: estilo),
      );
      return maximo == null ? w : ConstrainedBox(constraints: BoxConstraints(maxWidth: maximo), child: w);
    }

    final Widget tabla = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder.symmetric(inside: BorderSide(color: c.outlineVariant)),
          children: <TableRow>[
            TableRow(
              decoration: BoxDecoration(color: c.surfaceContainerHigh),
              children: <Widget>[
                for (int i = 0; i < encabezados.length; i++)
                  celda(encabezados[i], cabeza, maximo: i == 3 ? 92 : null),
              ],
            ),
            for (final List<String> f in filas)
              TableRow(
                decoration: BoxDecoration(color: c.surfaceContainerLow),
                children: <Widget>[for (final String x in f) celda(x, base)],
              ),
          ],
        ),
      ),
    );
    final double escala = math.min(mq.textScaler.scale(1), 1.3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(tr('Una fila por persona, con estas columnas'),
            style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500, color: c.onSurfaceVariant)),
        const SizedBox(height: 8),
        Semantics(
          label: tr('Ejemplo de lista: columnas Nombre, Números, Teléfono y Fecha de cobro'),
          child: ExcludeSemantics(
            child: MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(escala)),
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: tabla),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dibujo pequeño de una ronda (0.41.1, propuesta D): 8 puntos sobre un círculo fino; los 4 primeros, desde arriba y
/// en sentido horario, rellenos y unidos por un arco; los otros 4, solo el contorno. Sin números ni color de acento.
class RondaPequena extends StatelessWidget {
  const RondaPequena({super.key, this.tam = 84, this.llenos = 4, this.puestos = 8});

  final double tam;

  /// Cuántos puestos van rellenos (desde arriba, en sentido horario). Con 0 no se dibuja el arco.
  final int llenos;

  /// Cuántos puestos tiene la ronda en total.
  final int puestos;

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        width: tam,
        height: tam,
        child: CustomPaint(
            painter: _PintorRonda(fino: c.outlineVariant, tinta: c.onSurface, llenos: llenos, puestos: puestos)),
      ),
    );
  }
}

class _PintorRonda extends CustomPainter {
  _PintorRonda({required this.fino, required this.tinta, required this.llenos, required this.puestos});

  final Color fino;
  final Color tinta;
  final int llenos;
  final int puestos;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset centro = size.center(Offset.zero);
    final double r = size.width / 2 - 8;
    Offset punto(int i) {
      final double a = -math.pi / 2 + i * 2 * math.pi / puestos;
      return centro + Offset(math.cos(a), math.sin(a)) * r;
    }

    canvas.drawCircle(
        centro,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = fino);
    // El arco que une los rellenos: de la posición 0 a la última llena. Sin rellenos (o con uno solo) no hay arco.
    if (llenos > 1) {
      canvas.drawArc(
          Rect.fromCircle(center: centro, radius: r),
          -math.pi / 2,
          (llenos - 1) * 2 * math.pi / puestos,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = tinta);
    }
    final Paint lleno = Paint()..color = tinta;
    final Paint fondo = Paint()..color = const Color(0x00000000);
    final Paint borde = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = tinta.withValues(alpha: 0.55);
    for (int i = 0; i < puestos; i++) {
      if (i < llenos) {
        canvas.drawCircle(punto(i), 6, lleno);
      } else {
        canvas.drawCircle(punto(i), 6, fondo);
        canvas.drawCircle(punto(i), 6, borde);
      }
    }
  }

  @override
  bool shouldRepaint(_PintorRonda viejo) => viejo.fino != fino || viejo.tinta != tinta || viejo.llenos != llenos || viejo.puestos != puestos;
}

/// Fila «ronda + dos líneas»: el dibujo de la ronda a la izquierda, una frase fuerte (w500) y otra suave debajo.
class RondaConFrase extends StatelessWidget {
  const RondaConFrase({super.key, required this.fuerte, required this.suave, this.llenos = 4, this.puestos = 8});

  final String fuerte;
  final String suave;
  final int llenos;
  final int puestos;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Row(
      children: <Widget>[
        RondaPequena(llenos: llenos, puestos: puestos),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(fuerte, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w500, color: c.onSurface)),
              Text(suave, style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}
