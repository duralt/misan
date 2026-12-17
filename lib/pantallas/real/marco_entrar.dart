import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../tema.dart';
import '../../widgets/boton_volver.dart';

/// Colores del marco de «Entrar» (salen de la maqueta aprobada: docs/maquetas/entrar/maqueta.html).
const Color _rojoArriba = Color(0xFFB23A22);
const Color _rojoMedio = Color(0xFF8E2B19);
const Color _rojoAbajo = Color(0xFF7A2416);
const Color _crema = Color(0xFFF7F2EE);
const Color _dorado = Color(0xFFF2B33D);
const Color _papel = Color(0xFFFFFCFA);
const Color _tinta = Color(0xFF241612);
const Color _tintaSuave = Color(0xFF6E5148);
const Color _contornoCampo = Color(0xFFD9C4B8);
const Color _avisoFondo = Color(0xFFFCEBC2);
const Color _avisoTexto = Color(0xFF6B4A00);
const Color _fraseDebajo = Color(0xFFF3DCD2);
const Color _pie = Color(0xFFE9C9BC);

/// Ancho máximo de la tarjeta (en computadora y en tabletas).
const double anchoMaximoTarjetaEntrar = 420;

/// El marco de los dos pasos de entrada: fondo rojo a pantalla completa con la marca arriba, una tarjeta de papel
/// con el aviso tranquilo, el título, el detalle, el campo y el botón principal JUSTO debajo, y el pie.
class MarcoEntrar extends StatefulWidget {
  const MarcoEntrar({
    super.key,
    required this.titulo,
    required this.hijos,
    required this.boton,
    required this.alBoton,
    this.detalle,
    this.aviso,
    this.ocupado = false,
    this.conVolver = false,
    this.despues = const <Widget>[],
  });

  final String titulo;
  final String? detalle;

  /// Aviso tranquilo (no es un error): sale como píldora arriba de la tarjeta.
  final String? aviso;

  /// El campo y sus errores (van entre el detalle y el botón).
  final List<Widget> hijos;
  final String boton;

  /// Nulo apaga el botón.
  final VoidCallback? alBoton;
  final bool ocupado;
  final bool conVolver;

  /// Lo que va bajo el botón, dentro de la tarjeta.
  final List<Widget> despues;

  @override
  State<MarcoEntrar> createState() => _EstadoMarcoEntrar();
}

class _EstadoMarcoEntrar extends State<MarcoEntrar> {
  final GlobalKey _claveAdorno = GlobalKey(debugLabel: 'adorno de entrar');
  final GlobalKey _claveMarca = GlobalKey(debugLabel: 'marca de entrar');
  final GlobalKey _claveLema = GlobalKey(debugLabel: 'lema de entrar');
  final GlobalKey _claveFrase = GlobalKey(debugLabel: 'frase de entrar');
  final GlobalKey _clavePie = GlobalKey(debugLabel: 'pie de entrar');

  static const SystemUiOverlayStyle _iconosClaros = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final ThemeData t = Theme.of(context);
    final int anio = DateTime.now().year;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _iconosClaros,
      child: Scaffold(
        backgroundColor: _rojoAbajo,
        body: Stack(
          children: <Widget>[
            const Positioned.fill(
              child: ExcludeSemantics(child: IgnorePointer(child: CustomPaint(painter: _PintorFondoEntrar()))),
            ),
            CustomScrollView(
              slivers: <Widget>[
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: <Widget>[
                      Positioned.fill(
                        child: ExcludeSemantics(
                          child: IgnorePointer(
                            child: CustomPaint(
                              key: _claveAdorno,
                              painter: _PintorAdorno(
                                claveAdorno: _claveAdorno,
                                protegidos: <GlobalKey>[_claveMarca, _claveLema, _claveFrase, _clavePie],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Padding(
                            padding: EdgeInsets.fromLTRB(24, mq.padding.top + 56, 24, 0),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: anchoMaximoTarjetaEntrar),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    KeyedSubtree(key: _claveMarca, child: const _MarcaYNombre()),
                                    const SizedBox(height: 18),
                                    Center(
                                      child: Text(
                                        lemaMiSan,
                                        key: _claveLema,
                                        textAlign: TextAlign.center,
                                        style: estiloTitulo(22, peso: FontWeight.w500, color: _dorado),
                                      ),
                                    ),
                                    const SizedBox(height: 30),
                                    _tarjeta(context, t),
                                    const SizedBox(height: 20),
                                    Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 300),
                                        child: Text(
                                          'Tú y tu grupo ponen el dinero; MiSan lleva las anotaciones.',
                                          key: _claveFrase,
                                          textAlign: TextAlign.center,
                                          style: t.textTheme.bodyMedium!
                                              .copyWith(fontSize: 14, height: 1.45, color: _fraseDebajo),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.fromLTRB(24, 32, 24, 30 + mq.padding.bottom),
                            child: Text(
                              '© $anio MiSan · misan.do',
                              key: _clavePie,
                              textAlign: TextAlign.center,
                              style: t.textTheme.bodySmall!.copyWith(fontSize: 12, height: 1.5, color: _pie),
                            ),
                          ),
                        ],
                      ),
                      if (widget.conVolver)
                        Positioned(
                          left: 8,
                          top: mq.padding.top + 8,
                          child: Theme(
                            data: t.copyWith(
                              iconButtonTheme: IconButtonThemeData(
                                style: IconButton.styleFrom(foregroundColor: _crema),
                              ),
                            ),
                            child: const BotonVolver('/bienvenida'),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(BuildContext context, ThemeData t) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
      decoration: BoxDecoration(
        color: _papel,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x733C0E06), blurRadius: 50, offset: Offset(0, 18)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.aviso != null) ...<Widget>[
            Align(alignment: Alignment.centerLeft, child: _PildoraAviso(widget.aviso!)),
            const SizedBox(height: 16),
          ],
          Semantics(
            header: true,
            container: true,
            child: Text(
              widget.titulo,
              style: estiloTitulo(28, altura: 1.12, color: _tinta).copyWith(letterSpacing: -0.42),
            ),
          ),
          if (widget.detalle != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              widget.detalle!,
              style: t.textTheme.bodyMedium!.copyWith(fontSize: 16, height: 1.45, color: _tintaSuave),
            ),
          ],
          const SizedBox(height: 20),
          ...widget.hijos,
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: t.textTheme.bodyMedium!.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            onPressed: widget.ocupado ? null : widget.alBoton,
            child: widget.ocupado
                ? Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Enviando')),
                    const SizedBox(width: 12),
                    Flexible(child: Text(widget.boton, textAlign: TextAlign.center)),
                  ])
                : Text(widget.boton, textAlign: TextAlign.center),
          ),
          ...widget.despues,
        ],
      ),
    );
  }
}

/// Campo de la tarjeta: contorno de 16 en el tono de papel de la maqueta; con [error], contorno rojo.
InputDecoration campoEntrar(BuildContext context, String etiqueta, {bool error = false}) {
  OutlineInputBorder borde(Color color, double grosor) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: grosor),
      );
  final Color rojo = context.col.error;
  return InputDecoration(
    labelText: etiqueta,
    filled: true,
    fillColor: _papel,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    enabledBorder: error ? borde(rojo, 1.5) : borde(_contornoCampo, 1.5),
    focusedBorder: error ? borde(rojo, 2) : borde(Theme.of(context).colorScheme.primary, 2),
  );
}

/// El aviso tranquilo (por ejemplo «Tu sesión venció. Entra otra vez.»): píldora ámbar con reloj.
class _PildoraAviso extends StatelessWidget {
  const _PildoraAviso(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: _avisoFondo, borderRadius: BorderRadius.circular(999)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.schedule_rounded, size: 16, color: _avisoTexto),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  texto,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium!
                      .copyWith(fontSize: 14.5, fontWeight: FontWeight.w500, color: _avisoTexto),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La marca (58 px) junto a «MiSan», centradas.
class _MarcaYNombre extends StatelessWidget {
  const _MarcaYNombre();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const ExcludeSemantics(
            child: SizedBox(width: 58, height: 58, child: CustomPaint(painter: _PintorMarcaCrema())),
          ),
          const SizedBox(width: 14),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('MiSan', style: estiloTitulo(46, color: _crema).copyWith(letterSpacing: -0.7, height: 1.1)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fondo: degradado radial rojo (elipse de 130 % × 70 %, centrada arriba), como en la maqueta.
class _PintorFondoEntrar extends CustomPainter {
  const _PintorFondoEntrar();

  @override
  void paint(Canvas canvas, Size size) {
    final Matrix4 m = Matrix4.identity()
      ..translateByDouble(size.width / 2, 0, 0, 1)
      ..scaleByDouble(size.width * 1.3, size.height * 0.7, 1, 1);
    final Paint p = Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        1,
        const <Color>[_rojoArriba, _rojoMedio, _rojoAbajo],
        const <double>[0, 0.55, 1],
        TileMode.clamp,
        m.storage,
      );
    canvas.drawRect(Offset.zero & size, p);
  }

  @override
  bool shouldRepaint(_PintorFondoEntrar old) => false;
}

/// La marca de la maqueta: cuadro crema, cuadritos rojos (uno lleno) y uno dorado. Rejilla de 64.
class _PintorMarcaCrema extends CustomPainter {
  const _PintorMarcaCrema();

  @override
  void paint(Canvas canvas, Size size) {
    final double k = size.width / 64;
    canvas.scale(k, k);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 64, 64), const Radius.circular(15)),
      Paint()..color = _crema,
    );
    const Color rojo = Color(0xFFA8341F);
    final Paint contorno = Paint()
      ..color = rojo
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    RRect cuadro(double x, double y, double lado, double radio) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, lado, lado), Radius.circular(radio));
    canvas.drawRRect(cuadro(40.94, 14.06, 9, 2), Paint()..color = rojo);
    for (final Offset o in const <Offset>[
      Offset(47.4, 28.4),
      Offset(41.84, 41.84),
      Offset(28.4, 47.4),
      Offset(14.96, 41.84),
      Offset(9.4, 28.4),
      Offset(14.96, 14.96),
    ]) {
      canvas.drawRRect(cuadro(o.dx, o.dy, 7.2, 1.6), contorno);
    }
    canvas.drawRRect(cuadro(27.5, 8.5, 9, 2), Paint()..color = _dorado);
  }

  @override
  bool shouldRepaint(_PintorMarcaCrema old) => false;
}

/// Dos arcos de la «rueda» de cuadritos (arriba a la derecha y abajo a la izquierda), muy tenues. Un cuadrito que
/// tocaría un texto (la marca, el lema, la frase o el pie) no se pinta: el adorno nunca pasa por detrás de un texto.
/// Los textos se miden al pintar (ya están colocados), por eso se repinta con cada reconstrucción de la pantalla.
class _PintorAdorno extends CustomPainter {
  _PintorAdorno({required this.claveAdorno, required this.protegidos});

  final GlobalKey claveAdorno;
  final List<GlobalKey> protegidos;

  static const double _radio = 208;
  static const double _lado = 43.7;

  List<Rect> _zonas() {
    final RenderObject? yo = claveAdorno.currentContext?.findRenderObject();
    if (yo is! RenderBox || !yo.attached) return const <Rect>[];
    final List<Rect> zonas = <Rect>[];
    for (final GlobalKey k in protegidos) {
      final RenderObject? r = k.currentContext?.findRenderObject();
      if (r is! RenderBox || !r.hasSize || !r.attached) continue;
      final Offset a = yo.globalToLocal(r.localToGlobal(Offset.zero));
      zonas.add((a & r.size).inflate(14));
    }
    return zonas;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final List<Rect> zonas = _zonas();
    _rueda(canvas, Offset(size.width + 70, -70), 0.16, zonas);
    _rueda(canvas, Offset(-170, size.height - 60), 0.10, zonas);
  }

  void _rueda(Canvas canvas, Offset centro, double opacidad, List<Rect> zonas) {
    final Color color = _crema.withValues(alpha: opacidad);
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.7;
    final Paint lleno = Paint()..color = color;
    for (int i = 0; i < 12; i++) {
      final double a = -math.pi / 2 + i * math.pi / 6;
      final Offset c = centro + Offset(math.cos(a), math.sin(a)) * _radio;
      final Rect r = Rect.fromCenter(center: c, width: _lado, height: _lado);
      if (zonas.any((Rect z) => z.overlaps(r.inflate(3)))) continue;
      final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(9.9));
      if (i < 2) canvas.drawRRect(rr, lleno);
      canvas.drawRRect(rr, trazo);
    }
  }

  @override
  bool shouldRepaint(_PintorAdorno old) => true;
}
