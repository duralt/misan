import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';

/// La firma de MiSan: los turnos del san como una fila de puestos numerados
/// unidos por una raya, en el orden en que se cobra.
class Ronda extends StatefulWidget {
  const Ronda({super.key, required this.san, this.animar = true}) : porFechas = false;

  /// La ronda de un san «por números» del modo real: un puesto por FECHA de cobro (los turnos de la maqueta no
  /// existen ahí). Ya recibieron las fechas que pasaron, el próximo es la próxima fecha y «Tú» marca las fechas en
  /// las que cobras.
  const Ronda.deFechas({super.key, required this.san, this.animar = true}) : porFechas = true;

  final San san;
  final bool animar;
  final bool porFechas;

  @override
  State<Ronda> createState() => _EstadoRonda();
}

class _EstadoRonda extends State<Ronda> with SingleTickerProviderStateMixin {
  double _lado = 28;
  double get _altoTotal => _lado + 26;

  late final AnimationController _ctl;
  bool _iniciado = false;

  /// Lo que dibuja la ronda: cuántos puestos, cuál es el próximo, cuáles son míos y la fecha del próximo.
  ({int n, int proximo, Set<int> mios, String fechaProximo}) get _datos {
    final San san = widget.san;
    if (!widget.porFechas) {
      return (n: san.numeros, proximo: san.proximo, mios: <int>{san.tuNumero}, fechaProximo: san.turnoProximo.fecha);
    }
    final List<DateTime> fechas = san.fechasCobro;
    final int n = fechas.length < san.cobros.length ? fechas.length : san.cobros.length;
    final int prox = san.proximaFecha + 1;
    return (
      n: n,
      proximo: prox,
      mios: <int>{
        for (int i = 0; i < n; i++)
          if (san.cobros[i].any((Cobro c) => c.miembro == yo)) i + 1,
      },
      fechaProximo: prox >= 1 && prox <= n ? diaMes(fechas[prox - 1]) : '',
    );
  }

  int get _n => _datos.n;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300 + 25 * _datos.n),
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
    final ColoresMiSan k = context.col;
    final ({int n, int proximo, Set<int> mios, String fechaProximo}) d = _datos;
    Color relleno;
    Color borde;
    Color texto;
    double ancho;
    if (numero == d.proximo) {
      relleno = k.primarioClaro;
      borde = k.primario;
      texto = k.sobrePrimarioClaro;
      ancho = 1.5;
    } else if (d.mios.contains(numero)) {
      relleno = k.tarjeta;
      borde = k.secundario;
      texto = k.sobreSecundarioClaro;
      ancho = 2;
    } else if (numero < d.proximo) {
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

  /// En la ronda por fechas «Tú» va debajo de una sola fecha (la siguiente mía): si no, las etiquetas se pisan.
  int _primeroMio(Set<int> mios, int proximo) {
    final List<int> l = mios.toList()..sort();
    for (final int m in l) {
      if (m >= proximo) return m;
    }
    return l.isEmpty ? -1 : l.last;
  }

  Widget _etiqueta(double x, String texto, Color color, {double ancho = 80}) {
    return Positioned(
      left: x + _lado / 2 - ancho / 2,
      top: _lado + 6,
      width: ancho,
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
    final ({int n, int proximo, Set<int> mios, String fechaProximo}) d = _datos;
    if (d.n <= 0) return const SizedBox.shrink();
    final String fechaProximo = d.fechaProximo;
    final List<int> mios = d.mios.toList()..sort();
    final String descripcion = widget.porFechas
        ? 'Ronda: ${d.proximo - 1} fechas ya cobradas, próxima fecha ${d.proximo} el $fechaProximo'
            '${mios.isEmpty ? '' : ', cobras en ${mios.length == 1 ? 'la fecha' : 'las fechas'} ${mios.join(', ')}'}'
        : 'Ronda: ${d.proximo - 1} ya recibieron, '
            'próximo turno ${d.proximo} el $fechaProximo, '
            'tu turno es el ${mios.isEmpty ? '' : mios.first}';

    final Widget ronda = Semantics(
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
                    if (numero == d.proximo) {
                      final bool soyYo = d.mios.contains(numero);
                      hijos.add(_etiqueta(
                        x,
                        soyYo ? 'Tú · $fechaProximo' : fechaProximo,
                        context.col.primario,
                      ));
                    } else if (d.mios.contains(numero)) {
                      // H4: «Tú» debajo de CADA puesto propio (angosto, para que dos seguidos no se pisen).
                      hijos.add(_etiqueta(x, 'Tú', context.col.sobreSecundarioClaro, ancho: _lado));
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
    if (!widget.porFechas || mios.length < 2) return ronda;
    final List<DateTime> fechas = widget.san.fechasCobro;
    final String? tus = textoTusTurnos(mios, fechas);
    if (tus == null) return ronda;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ronda,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(tus, style: TextStyle(fontFamily: familiaLetra, fontSize: 13, color: context.col.tintaSuave)),
        ),
      ],
    );
  }
}

/// H4: «Tus turnos: 2 y 4 (17 ene y 17 mar).» ([posiciones] desde 1); nulo si una fecha no se conoce.
String? textoTusTurnos(List<int> posiciones, List<DateTime> fechas) {
  if (posiciones.length < 2 || posiciones.any((int p) => p < 1 || p > fechas.length)) return null;
  String unir(List<String> l) => '${l.sublist(0, l.length - 1).join(', ')} y ${l.last}';
  return 'Tus turnos: ${unir(<String>[for (final int p in posiciones) '$p'])} '
      '(${unir(<String>[for (final int p in posiciones) diaMes(fechas[p - 1])])}).';
}
