import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';

/// La firma de MiSan: los turnos del san como una fila de puestos numerados
/// unidos por una raya, en el orden en que se cobra.
class Ronda extends StatefulWidget {
  const Ronda({super.key, required this.san, this.animar = true});

  final San san;
  final bool animar;

  @override
  State<Ronda> createState() => _EstadoRonda();
}

class _EstadoRonda extends State<Ronda> with SingleTickerProviderStateMixin {
  double _lado = 28;
  double get _altoTotal => _lado + 26;

  late final AnimationController _ctl;
  bool _iniciado = false;

  int get _n => widget.san.numeros;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300 + 25 * widget.san.numeros),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    if (!widget.animar || MediaQuery.disableAnimationsOf(context)) {
      _ctl.value = 1;
    } else {
      _ctl.forward();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  /// Avance (0 a 1) del puesto de índice i: entra 25 ms después del anterior.
  double _avance(int i) {
    final double total = 300 + 25.0 * _n;
    final double ini = 25.0 * i / total;
    final double fin = (25.0 * i + 300) / total;
    return Interval(ini, fin, curve: Curves.easeOutExpo).transform(_ctl.value);
  }

  Widget _puesto(BuildContext context, int numero, double t) {
    final San san = widget.san;
    final ColoresMiSan k = context.col;
    Color relleno;
    Color borde;
    Color texto;
    double ancho;
    if (numero == san.proximo) {
      relleno = k.primarioClaro;
      borde = k.primario;
      texto = k.sobrePrimarioClaro;
      ancho = 1.5;
    } else if (numero == san.tuNumero) {
      relleno = k.tarjeta;
      borde = k.secundario;
      texto = k.sobreSecundarioClaro;
      ancho = 2;
    } else if (numero < san.proximo) {
      relleno = k.secundario;
      borde = k.secundario;
      texto = k.tarjeta;
      ancho = 1;
    } else {
      relleno = k.tarjeta;
      borde = k.contorno;
      texto = k.tintaSuave;
      ancho = 1;
    }
    final Color f = Color.lerp(k.tarjeta, relleno, t)!;
    final Color b = Color.lerp(k.contorno, borde, t)!;
    final Color x = Color.lerp(k.tintaSuave, texto, t)!;
    final double w = lerpDouble(1, ancho, t)!;
    return Container(
      width: _lado,
      height: _lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: f,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: b, width: w),
      ),
      child: Text(
        '$numero',
        softWrap: false,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: _lado >= 26 ? 13 : 12,
          fontWeight: FontWeight.w600,
          color: x,
        ),
      ),
    );
  }

  Widget _etiqueta(double x, String texto, Color color) {
    return Positioned(
      left: x + _lado / 2 - 40,
      top: _lado + 6,
      width: 80,
      child: Text(
        texto,
        textAlign: TextAlign.center,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final San san = widget.san;
    final String fechaProximo = san.turnoProximo.fecha;
    final String descripcion = 'Ronda: ${san.proximo - 1} ya recibieron, '
        'próximo turno ${san.proximo} el $fechaProximo, '
        'tu turno es el ${san.tuNumero}';

    return Semantics(
      label: descripcion,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints cons) {
            final double disponible = cons.maxWidth;
            _lado = ((disponible - (_n - 1) * 4) / _n).clamp(22.0, 28.0).toDouble();
            final double bruto =
                _n > 1 ? (disponible - _n * _lado) / (_n - 1) : 0;
            final double hueco = bruto.clamp(4.0, 24.0).toDouble();
            final double total = _n * _lado + (_n - 1) * hueco;

            final Widget cuerpo = SizedBox(
              width: total,
              height: _altoTotal,
              child: AnimatedBuilder(
                animation: _ctl,
                builder: (BuildContext context, Widget? _) {
                  final List<Widget> hijos = <Widget>[
                    Positioned(
                      left: _lado / 2,
                      right: _lado / 2,
                      top: _lado / 2 - 0.5,
                      height: 1,
                      child: ColoredBox(color: context.col.borde),
                    ),
                  ];
                  for (int i = 0; i < _n; i++) {
                    final double x = i * (_lado + hueco);
                    hijos.add(Positioned(
                      left: x,
                      top: 0,
                      child: _puesto(context, i + 1, _avance(i)),
                    ));
                  }
                  for (int i = 0; i < _n; i++) {
                    final int numero = i + 1;
                    final double x = i * (_lado + hueco);
                    if (numero == san.proximo) {
                      final bool soyYo = numero == san.tuNumero;
                      hijos.add(_etiqueta(
                        x,
                        soyYo ? 'Tú · $fechaProximo' : fechaProximo,
                        context.col.primario,
                      ));
                    } else if (numero == san.tuNumero) {
                      hijos.add(_etiqueta(x, 'Tú', context.col.sobreSecundarioClaro));
                    }
                  }
                  return Stack(clipBehavior: Clip.none, children: hijos);
                },
              ),
            );

            if (total > disponible + 0.5) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: cuerpo,
              );
            }
            return Align(alignment: Alignment.centerLeft, child: cuerpo);
          },
        ),
      ),
    );
  }
}
