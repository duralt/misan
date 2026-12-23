import 'dart:math' as math;
import 'dart:ui' show FontFeature, lerpDouble;

import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../real/pagos_reales.dart' show CuotaReal, LibroReal;
import '../real/sanes_reales.dart' show sanesReales;
import '../servidor/modo.dart' show modoReal;
import '../tema.dart';

// ---------- 0.41.0 (F3): un solo estado y un solo dibujo para «la ronda» ----------
//
// La ronda se pinta en cuatro sitios: la tarjeta del san en Inicio (teléfono), la ronda de Inicio (computadora), la
// tira «Fechas» del san (teléfono) y la línea de Cobros (computadora). Las cuatro sacan el estado de cada puesto de
// [puestosDeFechas] y lo dibujan con [AsientoRonda]: el tamaño cambia; los colores y las palabras de la leyenda, no.

/// Cómo va un puesto de la ronda.
enum EstadoPuesto {
  /// Ya cobró quien le tocaba: relleno de tinta (con candado donde cabe).
  entregada,

  /// Ya cobró, pero alguien todavía debe su cuota de esa fecha: se lee entregada, con una marca chica de deuda.
  entregadaConDeuda,

  /// La próxima fecha: ámbar con contorno.
  proxima,

  /// Todavía no llega.
  futura,

  /// Una fecha que viene y en la que cobras tú: borde de 2 en el color secundario (nunca el rojo de error).
  tuya,
}

/// Las palabras de la leyenda, las mismas en todas partes.
String get leyendaYaCobro => tr('Ya cobró');
String get leyendaDebe => tr('Debe');
String get leyendaProxima => tr('Próxima');
String get leyendaTu => tr('Tú');

/// Un puesto de la ronda: su número (desde 1), cómo va, si cobro yo, quiénes deben de esa fecha («Tú» si soy yo) y
/// quién cobra.
class PuestoRonda {
  const PuestoRonda({
    required this.numero,
    required this.estado,
    this.mio = false,
    this.deben = const <String>[],
    this.fecha,
    this.fechaTexto = '',
    this.cobran = const <String>[],
  });

  final int numero;
  final EstadoPuesto estado;

  /// En esta fecha cobro yo.
  final bool mio;

  /// Quiénes deben su cuota de esta fecha (nombres cortos; «Tú» si soy yo). Solo en una fecha que ya pasó.
  final List<String> deben;
  final DateTime? fecha;

  /// La fecha corta para poner debajo («24 dic»).
  final String fechaTexto;

  /// Quién cobra en esta fecha (nombres cortos).
  final List<String> cobran;

  bool get yaCobro => estado == EstadoPuesto.entregada || estado == EstadoPuesto.entregadaConDeuda;
}

/// La posición (desde 0) de la próxima fecha: la primera que no se ha entregado y no ha pasado. -1 si ya pasaron
/// todas. En un san pasado a MiSan, las fechas ya entregadas no cuentan aunque una sea hoy.
int indiceDeLaProxima(San san) {
  final List<DateTime> fechas = san.fechasCobro;
  final int n = math.min(fechas.length, san.cobros.length);
  final List<bool>? entregadas = san.entregadas;
  final DateTime h = hoy;
  final DateTime dia = DateTime(h.year, h.month, h.day);
  for (int i = 0; i < n; i++) {
    final bool entregada = entregadas != null && i < entregadas.length && entregadas[i];
    final DateTime f = DateTime(fechas[i].year, fechas[i].month, fechas[i].day);
    if (!entregada && !f.isBefore(dia)) return i;
  }
  return -1;
}

/// Quiénes deben su cuota de cada fecha (por posición, desde 0), según `estado_cuotas`: solo lo que el servidor deja
/// ver (quien organiza ve a todos; quien participa, lo suyo). «Tú» si soy yo. Lo enviado que falta confirmar no es
/// deuda. En la maqueta, nada.
Map<int, List<String>> debenPorFecha(San san) {
  if (!modoReal) return const <int, List<String>>{};
  final LibroReal l = sanesReales.libro;
  final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
    for (final Map<String, Object?> f in l.fechas)
      if ('${f['san_id']}' == san.id) f,
  ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
      ((a['n'] as num?) ?? 0).compareTo((b['n'] as num?) ?? 0));
  final Map<String, int> posicion = <String, int>{
    for (int i = 0; i < fechas.length; i++) '${fechas[i]['id']}': i,
  };
  final String? mia = l.miFila(san.id);
  final Map<int, List<String>> r = <int, List<String>>{};
  for (final CuotaReal c in l.cuotas) {
    if (c.sanId != san.id || c.alDia || c.porMandar <= 0) continue;
    final int? i = posicion[c.fechaId];
    if (i == null) continue;
    final List<String> deEsta = r.putIfAbsent(i, () => <String>[]);
    if (mia != null && c.miembroId == mia) {
      deEsta.insert(0, leyendaTu);
    } else {
      deEsta.add(nombreCortoDe(c.nombre));
    }
  }
  return r;
}

/// Los puestos de un san por fechas: uno por fecha de cobro, con su estado. Lo que ya pasó (o ya se entregó) cobró;
/// si alguien debe de esa fecha, lleva la marca de deuda.
List<PuestoRonda> puestosDeFechas(San san) {
  final List<DateTime> fechas = san.fechasCobro;
  final List<List<Cobro>> cobros = san.cobros;
  final int n = math.min(fechas.length, cobros.length);
  if (n <= 0) return const <PuestoRonda>[];
  final int prox = indiceDeLaProxima(san);
  final Map<int, List<String>> deben = debenPorFecha(san);
  final List<PuestoRonda> r = <PuestoRonda>[];
  for (int i = 0; i < n; i++) {
    final bool mio = cobros[i].any((Cobro c) => c.miembro == yo);
    final List<String> deEsta = deben[i] ?? const <String>[];
    final EstadoPuesto estado;
    if (i == prox) {
      estado = EstadoPuesto.proxima;
    } else if (prox < 0 || i < prox) {
      estado = deEsta.isEmpty ? EstadoPuesto.entregada : EstadoPuesto.entregadaConDeuda;
    } else {
      estado = mio ? EstadoPuesto.tuya : EstadoPuesto.futura;
    }
    r.add(PuestoRonda(
      numero: i + 1,
      estado: estado,
      mio: mio,
      deben: estado == EstadoPuesto.entregadaConDeuda ? deEsta : const <String>[],
      fecha: fechas[i],
      fechaTexto: diaMes(fechas[i]),
      cobran: <String>[for (final Cobro c in cobros[i]) c.miembro.corto],
    ));
  }
  return r;
}

/// Los puestos de un san de turnos (la maqueta): ya recibieron los de antes del próximo.
List<PuestoRonda> puestosDeTurnos(San san) {
  String fechaDe(int numero) {
    for (final Turno t in san.turnos) {
      if (t.numero == numero) return t.fecha;
    }
    return '';
  }

  return <PuestoRonda>[
    for (int i = 1; i <= san.numeros; i++)
      PuestoRonda(
        numero: i,
        estado: i == san.proximo
            ? EstadoPuesto.proxima
            : (i < san.proximo ? EstadoPuesto.entregada : (i == san.tuNumero ? EstadoPuesto.tuya : EstadoPuesto.futura)),
        mio: i == san.tuNumero,
        fechaTexto: i == san.proximo ? fechaDe(i) : '',
      ),
  ];
}

/// F15/F16: quién debe de una fecha que ya cobró: «Ana M. debe», «Tú debes», «Ana M. y Luis P. deben», «3 deben».
String textoDeben(List<String> deben) {
  if (deben.isEmpty) return '';
  if (deben.length == 1) return deben.first == leyendaTu ? tr('Tú debes') : tr('{deben} debe', {'deben': deben.first});
  if (deben.length == 2) return tr('{deben} y {deben2} deben', {'deben': deben[0], 'deben2': deben[1]});
  return tr('{deben} deben', {'deben': deben.length});
}

/// Lo que dice un puesto en palabras (la tarjeta de la fecha en Cobros): «Próxima», «Ya cobró» o «Ya cobró · Ana M.
/// debe». Vacío en una fecha que no ha llegado.
String etiquetaDePuesto(PuestoRonda p) => switch (p.estado) {
      EstadoPuesto.proxima => leyendaProxima,
      EstadoPuesto.entregada => leyendaYaCobro,
      EstadoPuesto.entregadaConDeuda => '$leyendaYaCobro · ${textoDeben(p.deben)}',
      _ => '',
    };

/// Lo que oye el lector en una ronda: cuántas ya cobraron (y cuántas con deuda), la próxima y en cuáles cobras tú.
String descripcionDeRonda(List<PuestoRonda> puestos, {bool porFechas = true}) {
  final int cobraron = puestos.where((PuestoRonda p) => p.yaCobro).length;
  final int conDeuda = puestos.where((PuestoRonda p) => p.estado == EstadoPuesto.entregadaConDeuda).length;
  PuestoRonda? prox;
  for (final PuestoRonda p in puestos) {
    if (p.estado == EstadoPuesto.proxima) {
      prox = p;
      break;
    }
  }
  final List<int> mios = <int>[for (final PuestoRonda p in puestos) if (p.mio) p.numero];
  if (!porFechas) {
    return tr('Ronda: {cobraron} ya recibieron'
        '{v1}'
        '{v2}', {'cobraron': cobraron, 'v1': prox == null ? '' : tr(', próximo turno {numero}{v1}', {'numero': prox.numero, 'v1': prox.fechaTexto.isEmpty ? '' : tr(' el {fechaTexto}', {'fechaTexto': prox.fechaTexto})}), 'v2': mios.isEmpty ? '' : tr(', tu turno es el {mios}', {'mios': mios.first})});
  }
  return tr('Ronda: {v1}'
      '{v2}'
      '{v3}'
      '{v4}', {'v1': cobraron == 1 ? tr('1 fecha ya cobrada') : tr('{cobraron} fechas ya cobradas', {'cobraron': cobraron}), 'v2': conDeuda == 0 ? '' : ' (${conDeuda == 1 ? tr('1 con deuda') : tr('{conDeuda} con deuda', {'conDeuda': conDeuda})})', 'v3': prox == null ? '' : tr(', próxima fecha {numero} el {fechaTexto}', {'numero': prox.numero, 'fechaTexto': prox.fechaTexto}), 'v4': mios.isEmpty ? '' : tr(', cobras en {v1} {mios}', {'v1': mios.length == 1 ? tr('la fecha') : tr('las fechas'), 'mios': mios.join(', ')})});
}

/// Los colores de un puesto según su estado: relleno, borde, grosor del borde y la cifra.
({Color fondo, Color borde, double grosor, Color cifra}) coloresDePuesto(ColoresMiSan k, EstadoPuesto e,
        {bool grande = false}) =>
    switch (e) {
      EstadoPuesto.entregada ||
      EstadoPuesto.entregadaConDeuda =>
        (fondo: k.tinta, borde: k.tinta, grosor: 1.0, cifra: k.tarjeta),
      EstadoPuesto.proxima => (fondo: k.secundarioClaro, borde: k.avance, grosor: grande ? 2.0 : 1.5, cifra: k.sobreSecundarioClaro),
      EstadoPuesto.tuya => (fondo: k.elevado, borde: k.secundario, grosor: 2.0, cifra: k.tinta),
      EstadoPuesto.futura => (fondo: k.elevado, borde: k.borde, grosor: 1.0, cifra: k.tintaSuave),
    };

/// La marca chica de deuda (F16): un círculo en el color de error con un reloj, si cabe. Decorativa: el texto de al
/// lado (o la descripción de la ronda) lo dice.
class MarcaDeuda extends StatelessWidget {
  const MarcaDeuda({super.key, this.tam = 16});

  final double tam;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return ExcludeSemantics(
      child: Container(
        width: tam,
        height: tam,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: k.error,
          shape: BoxShape.circle,
          border: Border.all(color: k.superficie, width: tam >= 14 ? 1.5 : 1),
        ),
        child: tam >= 14 ? Icon(Icons.schedule_rounded, size: tam * 0.6, color: k.errorFondo) : null,
      ),
    );
  }
}

/// El dibujo de un puesto, el mismo en todas partes. [lado] es el alto (y el ancho si [ancho] es nulo; con
/// `double.infinity` ocupa el ancho que le den). Con [avance] menor que 1 el puesto se está llenando (la animación
/// de la ronda). Decorativo: quien lo usa pone la descripción para el lector.
class AsientoRonda extends StatelessWidget {
  const AsientoRonda({
    super.key,
    required this.puesto,
    this.lado = 28,
    this.ancho,
    this.conNumero = true,
    this.avance = 1,
  });

  final PuestoRonda puesto;
  final double lado;
  final double? ancho;
  final bool conNumero;
  final double avance;

  TextStyle _estiloCifra(Color color) {
    if (lado >= 40) return estiloTitulo(lado >= 56 ? 28 : 20, peso: FontWeight.w700, color: color);
    return TextStyle(
      fontFamily: familiaLetra,
      fontSize: lado >= 30 ? 14 : (lado >= 26 ? 13 : 12),
      fontWeight: FontWeight.w600,
      color: color,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final bool grande = lado >= 30;
    final ({Color fondo, Color borde, double grosor, Color cifra}) c = coloresDePuesto(k, puesto.estado, grande: grande);
    final ({Color fondo, Color borde, double grosor, Color cifra}) v = coloresDePuesto(k, EstadoPuesto.futura, grande: grande);
    final double t = avance.clamp(0.0, 1.0).toDouble();
    final Color fondo = Color.lerp(v.fondo, c.fondo, t)!;
    final Color borde = Color.lerp(v.borde, c.borde, t)!;
    final Color cifra = Color.lerp(v.cifra, c.cifra, t)!;
    final double grosor = lerpDouble(v.grosor, c.grosor, t)!;
    final double radio = (lado * 0.22).clamp(2.0, 12.0).toDouble();
    final Widget cuadro = Container(
      width: ancho ?? lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(radio),
        border: Border.all(color: borde, width: grosor),
      ),
      child: conNumero && lado >= 18
          ? Text('${puesto.numero}', softWrap: false, maxLines: 1, style: _estiloCifra(cifra))
          : null,
    );
    final bool candado = puesto.yaCobro && grande && t >= 1;
    final bool deuda = puesto.estado == EstadoPuesto.entregadaConDeuda && t >= 1;
    if (!candado && !deuda) return ExcludeSemantics(child: cuadro);
    final double tamCandado = lado >= 40 ? 20 : 15;
    final double tamMarca = lado >= 40 ? 22 : (lado >= 30 ? 16 : (lado >= 20 ? 10 : 7));
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          cuadro,
          if (candado)
            Positioned(
              right: -tamCandado / 3,
              bottom: -tamCandado / 3,
              child: Container(
                width: tamCandado,
                height: tamCandado,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: k.superficie,
                  shape: BoxShape.circle,
                  border: Border.all(color: k.borde),
                ),
                child: Icon(Icons.lock_outline_rounded, size: tamCandado * 0.62, color: k.tintaSuave),
              ),
            ),
          if (deuda) Positioned(right: -tamMarca / 3, top: -tamMarca / 3, child: MarcaDeuda(tam: tamMarca)),
        ],
      ),
    );
  }
}

/// La leyenda de la ronda (F2/F3): «Ya cobró», «Debe», «Próxima» y «Tú», con las mismas muestras y palabras en todas
/// partes. Solo lleva lo que hay en [puestos].
class LeyendaRonda extends StatelessWidget {
  const LeyendaRonda({super.key, required this.puestos, this.alFinal = false});

  final List<PuestoRonda> puestos;

  /// Alineada a la derecha (junto al título de Cobros en la computadora).
  final bool alFinal;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final bool cobro = puestos.any((PuestoRonda p) => p.yaCobro);
    final bool debe = puestos.any((PuestoRonda p) => p.estado == EstadoPuesto.entregadaConDeuda);
    final bool proxima = puestos.any((PuestoRonda p) => p.estado == EstadoPuesto.proxima);
    final bool tu = puestos.any((PuestoRonda p) => p.mio);
    final TextStyle estilo = TextStyle(fontFamily: familiaLetra, fontSize: 13, height: 1.3, color: k.tintaSuave);
    Widget item(Widget muestra, String texto) => Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExcludeSemantics(child: SizedBox(width: 14, height: 14, child: Center(child: muestra))),
            const SizedBox(width: 6),
            Text(texto, style: estilo),
          ],
        );
    Widget muestra(EstadoPuesto e) =>
        AsientoRonda(puesto: PuestoRonda(numero: 0, estado: e), lado: 12, conNumero: false);
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      alignment: alFinal ? WrapAlignment.end : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (cobro) item(muestra(EstadoPuesto.entregada), leyendaYaCobro),
        if (debe) item(const MarcaDeuda(tam: 14), leyendaDebe),
        if (proxima) item(muestra(EstadoPuesto.proxima), leyendaProxima),
        if (tu) item(muestra(EstadoPuesto.tuya), leyendaTu),
      ],
    );
  }
}

/// La firma de MiSan: los turnos del san como una fila de puestos numerados unidos por una raya, en el orden en que
/// se cobra (Inicio en la computadora y la maqueta). Los puestos son los de [AsientoRonda].
class Ronda extends StatefulWidget {
  const Ronda({super.key, required this.san, this.animar = true}) : porFechas = false;

  /// La ronda de un san «por números» del modo real: un puesto por FECHA de cobro (ver [puestosDeFechas]).
  const Ronda.deFechas({super.key, required this.san, this.animar = true}) : porFechas = true;

  final San san;
  final bool animar;
  final bool porFechas;

  @override
  State<Ronda> createState() => _EstadoRonda();
}

class _EstadoRonda extends State<Ronda> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  bool _iniciado = false;

  List<PuestoRonda> get _puestos => widget.porFechas ? puestosDeFechas(widget.san) : puestosDeTurnos(widget.san);

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300 + 25 * _puestos.length),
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
  double _avance(int i, int n) {
    final double total = 300 + 25.0 * n;
    final double ini = 25.0 * i / total;
    final double fin = (25.0 * i + 300) / total;
    return Interval(ini.clamp(0.0, 1.0).toDouble(), fin.clamp(0.0, 1.0).toDouble(), curve: Curves.easeOutExpo)
        .transform(_ctl.value);
  }

  Widget _etiqueta(double x, double lado, String texto, Color color, {double ancho = 80}) {
    return Positioned(
      left: x + lado / 2 - ancho / 2,
      top: lado + 6,
      width: ancho,
      child: Text(
        texto,
        textAlign: TextAlign.center,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: TextStyle(fontFamily: familiaLetra, fontSize: 12, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<PuestoRonda> puestos = _puestos;
    final int n = puestos.length;
    if (n <= 0) return const SizedBox.shrink();
    final ColoresMiSan k = context.col;
    final List<int> mios = <int>[for (final PuestoRonda p in puestos) if (p.mio) p.numero];

    final Widget ronda = Semantics(
      label: descripcionDeRonda(puestos, porFechas: widget.porFechas),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints cons) {
            final double disponible = cons.maxWidth;
            final double lado = ((disponible - (n - 1) * 4) / n).clamp(22.0, 28.0).toDouble();
            final double bruto = n > 1 ? (disponible - n * lado) / (n - 1) : 0;
            final double hueco = bruto.clamp(4.0, 24.0).toDouble();
            final double total = n * lado + (n - 1) * hueco;

            final Widget cuerpo = SizedBox(
              width: total,
              height: lado + 26,
              child: AnimatedBuilder(
                animation: _ctl,
                builder: (BuildContext context, Widget? _) {
                  final List<Widget> hijos = <Widget>[
                    Positioned(
                      left: lado / 2,
                      right: lado / 2,
                      top: lado / 2 - 0.5,
                      height: 1,
                      child: ColoredBox(color: k.borde),
                    ),
                  ];
                  for (int i = 0; i < n; i++) {
                    hijos.add(Positioned(
                      left: i * (lado + hueco),
                      top: 0,
                      child: AsientoRonda(puesto: puestos[i], lado: lado, avance: _avance(i, n)),
                    ));
                  }
                  for (int i = 0; i < n; i++) {
                    final PuestoRonda p = puestos[i];
                    final double x = i * (lado + hueco);
                    if (p.estado == EstadoPuesto.proxima) {
                      final String f = p.fechaTexto;
                      final String texto = p.mio ? (f.isEmpty ? leyendaTu : '$leyendaTu · $f') : f;
                      if (texto.isNotEmpty) hijos.add(_etiqueta(x, lado, texto, k.sobreSecundarioClaro));
                    } else if (p.mio) {
                      // «Tú» debajo de CADA puesto propio (angosto, para que dos seguidos no se pisen).
                      hijos.add(_etiqueta(x, lado, leyendaTu, k.secundario, ancho: lado));
                    }
                  }
                  return Stack(clipBehavior: Clip.none, children: hijos);
                },
              ),
            );

            if (total > disponible + 0.5) {
              return SingleChildScrollView(scrollDirection: Axis.horizontal, child: cuerpo);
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
          child: Text(tus, style: TextStyle(fontFamily: familiaLetra, fontSize: 13, color: k.tintaSuave)),
        ),
      ],
    );
  }
}

/// H4: «Tus turnos: 2 y 4 (17 ene y 17 mar).» ([posiciones] desde 1); nulo si una fecha no se conoce.
String? textoTusTurnos(List<int> posiciones, List<DateTime> fechas) {
  if (posiciones.length < 2 || posiciones.any((int p) => p < 1 || p > fechas.length)) return null;
  String unir(List<String> l) => tr('{l} y {l2}', {'l': l.sublist(0, l.length - 1).join(', '), 'l2': l.last});
  return tr('Tus turnos: {unir} '
      '({unir2}).', {'unir': unir(<String>[for (final int p in posiciones) '$p']), 'unir2': unir(<String>[for (final int p in posiciones) diaMes(fechas[p - 1])])});
}
