import 'dart:ui' show FontFeature;

import '../../idioma.dart';
import '../../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../datos.dart';
import '../../archivos/archivos.dart';
import '../../paises.dart' show urlWhatsApp;
import '../../real/acciones_reales.dart';
import '../../real/mensajes.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/piezas_telefono.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../comprobar.dart';
import 'invitar_whatsapp.dart';
import 'tu_llevas_real.dart';

/// Modo real: lo que hace quien organiza con un san que se está armando, debajo de la pantalla
/// del san: «Armar» (por números), «Sortear» (si se sortea en la app) y «Empezar el san».
/// Cada botón es UNA llamada al servidor; si se niega, se enseña su mensaje. Nulo si no toca.
///
/// Con [conBloque] (teléfono: arriba está «Para empezar…»), la barra no repite la razón que el bloque ya dice (falta
/// gente o falta que acepten); las demás siguen saliendo, y «Empezar el san» la dice siempre en su tooltip.
Widget? barraDeSanReal(San san, {bool conBloque = false}) {
  if (!puedeInvitarReal(san)) return null;
  return _BarraSanReal(san: san, conBloque: conBloque);
}

/// Si se puede invitar a [san]: la misma condición de siempre del botón «Invitar» (quien organiza y el san se está
/// armando). La usan la barra del san, el bloque «Para empezar…» y el icono «Compartir invitación».
bool puedeInvitarReal(San san) => puedeOrganizar(san) && sanesReales.estadoDe[san.id] == 'formando';

/// Icono «Compartir invitación» (tarjeta del san y cabecera del san): abre la MISMA hoja «Invitar» de siempre.
class BotonCompartirInvitacion extends StatelessWidget {
  const BotonCompartirInvitacion({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('Compartir invitación'),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Icon(Icons.share_rounded, color: context.col.enlace, semanticLabel: tr('Compartir invitación')),
        onPressed: () => mostrarEnlaceReal(context, san),
      );
}

/// La gente del san que cuenta para empezar (activa o invitada), sin quien organiza.
List<({String fila, String nombre, String estado})> _genteDelSan(San san) => <({String fila, String nombre, String estado})>[
      for (final ({String fila, String nombre, String estado}) g in sanesReales.genteDe(san.id))
        if (g.estado == 'activo' || g.estado == 'invitado') g,
    ];

/// «Para empezar faltan 18 · Aceptaron 9 de 27», con su raya de avance, «Invitar» y «Ver quiénes faltan» (maqueta
/// `san-claro.png`). Solo quien organiza, mientras el san se arma. Si todavía faltan lugares por llenar, lo dice.
class BloqueParaEmpezar extends StatelessWidget {
  const BloqueParaEmpezar({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    // F4: un san que se está pasando a MiSan dice que falta un paso, sobre lo de siempre.
    if (!san.porMigrar) return _estandar(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[BloqueFaltaUnPaso(san: san), _estandar(context)],
    );
  }

  Widget _estandar(BuildContext context) {
    final ColoresMiSan k = context.col;
    final List<({String fila, String nombre, String estado})> gente = _genteDelSan(san);
    final int total = gente.length + 1;
    final int sinAceptar = gente.where((({String fila, String nombre, String estado}) g) => g.estado == 'invitado').length;
    final int aceptaron = total - sinAceptar;
    final bool faltaGente = san.numeros - san.totalNumeros > 0;
    final int faltan = san.numeros - san.totalNumeros;
    final String lugares = san.porNumeros ? cantidadTexto(faltan, san.escala) : contar(faltan ~/ san.escala, tr('persona'), tr('personas'));
    final String titulo = faltaGente
        ? (faltan == san.escala
            ? tr('Para empezar falta {lugares}', {'lugares': lugares})
            : tr('Para empezar faltan {lugares}', {'lugares': lugares}))
        : (sinAceptar == 0 ? tr('Ya aceptaron todos') : tr('Para empezar faltan {sinAceptar}', {'sinAceptar': sinAceptar}));
    final double avance = total <= 0 ? 0 : (aceptaron / total).clamp(0, 1).toDouble();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Material(
        color: k.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radioTarjeta),
          side: BorderSide(color: k.borde),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: <Widget>[
                  Text(titulo,
                      style: TextStyle(
                          fontFamily: familiaLetra, fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w600, color: k.tinta)),
                  Text(tr('Aceptaron {aceptaron} de {total}', {'aceptaron': aceptaron, 'total': total}),
                      style: TextStyle(
                          fontFamily: familiaLetra, fontSize: 12.5, height: 1.3, color: k.tintaSuave, fontFeatures: cifrasTabulares)),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 12),
                child: ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(value: avance, minHeight: 6, color: k.avance, backgroundColor: k.elevado),
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints cs) {
                  final Widget invitar = FilledButton(
                    style: estiloRelleno(context),
                    onPressed: () => mostrarEnlaceReal(context, san),
                    child: Text(tr('Invitar'), textAlign: TextAlign.center),
                  );
                  final Widget quienes = OutlinedButton(
                    style: estiloContorno(context),
                    onPressed: () => Navigator.of(context).pushNamed('/invitaciones/${san.id}'),
                    child: Text(tr('Ver quiénes faltan'), textAlign: TextAlign.center),
                  );
                  if (cs.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 250) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[invitar, const SizedBox(height: 8), quienes],
                    );
                  }
                  return Row(children: <Widget>[
                    Expanded(child: invitar),
                    const SizedBox(width: 8),
                    Expanded(child: quienes),
                  ]);
                },
              ),
              // 0.43.0: cuántos números llevo yo, con «Cambiar».
              if (puedeCambiarMisNumeros(san)) ...<Widget>[
                const SizedBox(height: 14),
                Divider(height: 1, thickness: 1, color: k.borde),
                FilaTuLlevas(san: san),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// F4: «Falta un paso para pasar tu san: dime hasta dónde va», con su botón. Solo en un san por pasar (`porMigrar`);
/// el botón se apaga, con su razón, mientras falte gente o falte poner quién cobra en cada fecha (lo mismo que pide
/// «Pasar a MiSan» de abajo).
class BloqueFaltaUnPaso extends StatelessWidget {
  const BloqueFaltaUnPaso({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final TextTheme tt = Theme.of(context).textTheme;
    final List<({String fila, String nombre, String estado})> gente = _genteDelSan(san);
    final bool sinAceptar = gente.any((({String fila, String nombre, String estado}) g) => g.estado == 'invitado');
    final bool faltaGente = san.numeros - san.totalNumeros > 0;
    final List<List<Cobro>>? cobros = san.cobrosFijos;
    final bool faltanFechas = !san.seRifa && (cobros == null || cobros.isEmpty || cobros.any((List<Cobro> c) => c.isEmpty));
    final bool listo = !faltaGente && !sinAceptar && !faltanFechas && gente.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Material(
        color: k.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radioTarjeta),
          side: BorderSide(color: k.borde),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(tr('Falta un paso para pasar tu san'),
                    style: TextStyle(
                        fontFamily: familiaLetra, fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w600, color: k.tinta)),
              ),
              const SizedBox(height: 4),
              Text(
                listo
                    ? tr('Dime hasta dónde va y MiSan lleva las cuentas desde ahí.')
                    : tr('Cuando estén todos y cada fecha tenga quién cobra, dime hasta dónde va.'),
                style: tt.bodyMedium!.copyWith(color: k.tintaSuave),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: estiloRelleno(context),
                onPressed: listo ? () => Navigator.of(context).pushNamed('/migrar', arguments: san) : null,
                child: Text(tr('Seguir'), textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Falta 1 persona: hay 2 y el san es de 3.» (por números: «Faltan 2 números: …»).
String textoFaltaGente(San san) {
  final int faltan = san.numeros - san.totalNumeros;
  final String hay = cantidadSola(san.totalNumeros, san.escala);
  final String de = cantidadSola(san.numeros, san.escala);
  final String cuanto = san.porNumeros
      ? cantidadTexto(faltan, san.escala)
      : contar(faltan ~/ san.escala, tr('persona'), tr('personas'));
  return faltan == san.escala
      ? tr('Falta {cuanto}: hay {hay} y el san es de {de}.', {'cuanto': cuanto, 'hay': hay, 'de': de})
      : tr('Faltan {cuanto}: hay {hay} y el san es de {de}.', {'cuanto': cuanto, 'hay': hay, 'de': de});
}

/// «Ofrecer los 2 que quedan a quienes ya están».
String textoOfrecerLibres(int libres, int escala) {
  final String que = libres == escala
      ? tr('el que queda')
      : (libres < escala ? tr('el medio que queda') : tr('los {cantidadSola} que quedan', {'cantidadSola': cantidadSola(libres, escala)}));
  return tr('Ofrecer {que} a quienes ya están', {'que': que});
}

class _BarraSanReal extends StatefulWidget {
  const _BarraSanReal({required this.san, this.conBloque = false});

  final San san;
  final bool conBloque;

  @override
  State<_BarraSanReal> createState() => _EstadoBarraSanReal();
}

class _EstadoBarraSanReal extends State<_BarraSanReal> {
  bool _ocupado = false;

  /// Lo que dijo el servidor al negarse (por ejemplo al empezar): queda a la vista, no solo en un aviso que se va.
  String? _error;

  Future<void> _hacer(Future<String?> Function() accion) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final String? aviso = await accion();
      if (mounted && aviso != null) avisar(context, aviso);
    } on ErrorDeServidor catch (e) {
      // Queda escrito bajo los botones (con su texto); no hace falta además el aviso que se va.
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _empezar() async {
    // 0.40.0: un san que viene de «Pasar un san que ya empezó» se empieza con los dos pasos de pasarlo (ahí se confirma).
    if (widget.san.porMigrar) {
      await Navigator.of(context).pushNamed('/migrar', arguments: widget.san);
      return;
    }
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('¿Empezar el san?')),
        content: Text(tr('Ya no se podrá armar ni sortear otra vez.')),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(ctx, false), child: Text(tr('Cancelar'))),
          FilledButton(onPressed: () => cerrarUnaVez(ctx, true), child: Text(tr('Empezar'))),
        ],
      ),
    );
    if (si != true) return;
    await _hacer(() async {
      await activarSanReal(widget.san.id);
      return tr('El san empezó');
    });
  }

  bool _hayAQuienOfrecer(String sanId) => sanesReales.genteDe(sanId).any(
      (({String fila, String nombre, String estado}) g) => g.estado == 'activo' && !sanesReales.libro.esSinAppFila(g.fila));

  Future<void> _ofrecerLibres(San san) => _hacer(() async {
        final int n = await ofrecerLibresReal(san.id);
        return tr('Listo: les avisamos a {contar}.', {'contar': contar(n, tr('persona'), tr('personas'))});
      });

  /// «Dejarlo en N»: tras confirmar, el cupo baja a lo que ya está ocupado (`cambiar_cupo`).
  Future<void> _dejarloEn(San san) async {
    final int n = san.totalNumeros;
    final String que = san.porNumeros ? cantidadTexto(n, san.escala) : tr('{cantidadSola} participantes', {'cantidadSola': cantidadSola(n, san.escala)});
    final int fechas = n ~/ san.numerosPorFecha;
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('¿Dejar el san en {que}?', {'que': que})),
        content: Text(tr('Tendrá {contar}.', {'contar': contar(fechas, tr('fecha'), tr('fechas'))})),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(ctx, false), child: Text(tr('Cancelar'))),
          FilledButton(onPressed: () => cerrarUnaVez(ctx, true), child: Text(tr('Dejarlo'))),
        ],
      ),
    );
    if (si != true) return;
    await _hacer(() async {
      await cambiarCupoReal(san.id, n, san.escala);
      return tr('Listo: el san quedó en {que}.', {'que': que});
    });
  }

  /// Relleno a cada lado del texto de los botones de abajo (el alto táctil sigue en 48).
  static const double _relleno = 8;

  static const TextStyle _letraBoton = TextStyle(fontFamily: familiaLetra, fontSize: 14, fontWeight: FontWeight.w600);

  /// Lo que ocupa [texto] en un renglón, con la letra del sistema, más el relleno (y el candado, si lo lleva).
  double _anchoDe(BuildContext context, String texto, {bool icono = false}) {
    final TextPainter p = TextPainter(
      text: TextSpan(text: texto, style: _letraBoton),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final double ancho = p.width + 2 * _relleno + (icono ? 16 + 8 : 0) + 2;
    p.dispose();
    return ancho;
  }

  ButtonStyle _ajuste(ButtonStyle base) => base.copyWith(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(EdgeInsets.symmetric(horizontal: _relleno)),
        textStyle: const WidgetStatePropertyAll<TextStyle>(_letraBoton),
      );

  /// La fila de abajo del san: cada botón con su texto en UN renglón. Caben todos: una fila, repartida según lo que
  /// pide cada texto. Si no, los de contorno arriba y «Empezar el san» abajo a lo ancho; si tampoco, uno sobre otro.
  Widget _filaDeBotones(
    BuildContext context, {
    required ({String texto, VoidCallback? alTocar})? armar,
    required ({String texto, VoidCallback? alTocar})? sortear,
    required String? noEmpezar,
  }) {
    final List<({String texto, VoidCallback? alTocar})> otros = <({String texto, VoidCallback? alTocar})>[
      if (armar != null) armar,
      if (sortear != null) sortear,
    ];
    Widget contorno(({String texto, VoidCallback? alTocar}) b) => OutlinedButton(
          style: _ajuste(estiloContorno(context, alto: 48, radio: 14)),
          onPressed: b.alTocar,
          child: Text(b.texto, textAlign: TextAlign.center),
        );
    // F8: un san que ya empezó en libreta no se «empieza»: se pasa a MiSan.
    final String textoEmpezar = widget.san.porMigrar ? tr('Pasar a MiSan') : tr('Empezar el san');
    final Widget empezar = _conPorque(
      noEmpezar,
      FilledButton.icon(
        style: _ajuste(estiloRelleno(context, alto: 48, radio: 14)),
        onPressed: _ocupado || noEmpezar != null ? null : _empezar,
        icon: noEmpezar != null ? const Icon(Icons.lock_outline_rounded, size: 16) : const SizedBox.shrink(),
        label: Text(textoEmpezar, textAlign: TextAlign.center),
      ),
    );
    // El ancho de la barra: la pantalla menos su relleno de 16 a cada lado (dentro de la barra no se puede usar
    // LayoutBuilder: la barra mide su alto con IntrinsicHeight).
    final double disponible = MediaQuery.sizeOf(context).width - 32;
    {
        const double hueco = 8;
        final List<double> anchos = <double>[for (final ({String texto, VoidCallback? alTocar}) b in otros) _anchoDe(context, b.texto)];
        final double anchoEmpezar = _anchoDe(context, textoEmpezar, icono: noEmpezar != null);
        final double otrosJuntos = anchos.fold(0.0, (double a, double b) => a + b) + hueco * (otros.length - 1);
        Widget fila(List<Widget> hijos, List<double> pesos) => Row(
              children: <Widget>[
                for (int i = 0; i < hijos.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: hueco),
                  Expanded(flex: (pesos[i] * 10).round().clamp(1, 100000), child: hijos[i]),
                ],
              ],
            );
        if (otros.isEmpty) return empezar;
        if (otrosJuntos + hueco + anchoEmpezar <= disponible) {
          return fila(<Widget>[for (final ({String texto, VoidCallback? alTocar}) b in otros) contorno(b), empezar],
              <double>[...anchos, anchoEmpezar]);
        }
        final List<Widget> arriba = otrosJuntos <= disponible
            ? <Widget>[fila(<Widget>[for (final ({String texto, VoidCallback? alTocar}) b in otros) contorno(b)], anchos)]
            : <Widget>[
                for (int i = 0; i < otros.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: hueco),
                  contorno(otros[i]),
                ],
              ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[...arriba, const SizedBox(height: hueco), empezar],
        );
    }
  }

  /// El botón con su porqué en un tooltip (al tocarlo apagado, con el puntero y para el lector), si lo hay.
  Widget _conPorque(String? porque, Widget boton) =>
      porque == null ? boton : Tooltip(message: porque, triggerMode: TooltipTriggerMode.tap, child: boton);

  /// Abre «Personas y fechas» (`/armar`); si quedó un armado a medias en el servidor, sigue desde ahí.
  void _armar() => _hacer(() async {
        await buscarBorradorArmar(widget.san);
        if (mounted) await Navigator.of(context).pushNamed('/armar', arguments: widget.san);
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final San san = widget.san;
    // Todo san que no se rifa tiene cómo poner la gente y las fechas (también el de cuota igual).
    final bool armar = !san.seRifa;
    final bool sortear = san.orden == OrdenSan.sorteo;
    final List<({String fila, String nombre, String estado})> gente = <({String fila, String nombre, String estado})>[
      for (final ({String fila, String nombre, String estado}) g in sanesReales.genteDe(san.id))
        if (g.estado == 'activo' || g.estado == 'invitado') g,
    ];
    final bool solo = gente.isEmpty;
    final List<String> faltanAceptar = <String>[
      for (final ({String fila, String nombre, String estado}) g in gente)
        if (g.estado == 'invitado') g.nombre,
    ];
    final List<List<Cobro>>? cobros = san.cobrosFijos;
    // En un san que se rifa, quién cobra sale en cada rifa: no hace falta para empezar.
    final bool faltanFechas =
        !san.seRifa && (cobros == null || cobros.isEmpty || cobros.any((List<Cobro> c) => c.isEmpty));
    // Por qué no se puede sortear / empezar todavía (nulo si se puede).
    // Si hay menos gente que el cupo del servidor, ni se sortea ni se empieza (se dice por qué).
    final int faltan = san.numeros - san.totalNumeros;
    final bool faltaGente = faltan > 0;
    final String? noSortear = solo
        ? tr('Agrega al menos otra persona.')
        : (faltaGente
            ? textoFaltaGente(san)
            : (faltanAceptar.isNotEmpty
                ? tr('Falta que acepten {faltanAceptar} de {v1}. Ver quiénes ›', {'faltanAceptar': faltanAceptar.length, 'v1': gente.length + 1})
                : null));
    // El párrafo con todos los nombres ya no sale: «Ver quiénes ›» abre «Invitaciones».
    final bool verQuienes = !solo && !faltaGente && faltanAceptar.isNotEmpty;
    // «Dejarlo en N»: el san se queda con la gente que ya tiene (mínimo 2, y que salga en fechas exactas).
    final int ocupados = san.totalNumeros;
    final bool sePuedeDejar = faltaGente &&
        !solo &&
        ocupados >= 2 * san.escala &&
        ocupados % san.escala == 0 &&
        san.numerosPorFecha > 0 &&
        ocupados % san.numerosPorFecha == 0;
    // Con cambios de «Personas y fechas» que solo están en el borrador, los cobros de aquí no los tienen.
    final String? noEmpezar = noSortear ??
        (faltanFechas
            ? (sanesReales.borradorDeSan[san.id] != null
                ? tr('Hay cambios sin guardar en «Personas y fechas»: ábrelo y toca «Listo».')
                : (san.orden == OrdenSan.sorteo
                    ? tr('Falta sortear las fechas: toca «Sortear».')
                    : tr('Falta poner quién cobra en cada fecha.')))
            : null);
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Una sola fila (maqueta `san-claro.png`): «Personas y fechas» (o «Agregar personas»), «Sortear» si se
              // sortea en la app, y «Empezar el san». «Invitar» está arriba, en «Para empezar…». Cada botón dice su
              // texto en un renglón: si no caben todos, «Empezar el san» baja a su propio renglón, y si ni así, uno
              // sobre otro.
              _filaDeBotones(
                context,
                armar: armar
                    ? (texto: solo ? tr('Agregar personas') : tr('Personas y fechas'), alTocar: _ocupado ? null : _armar)
                    : null,
                sortear: sortear
                    ? (
                        texto: tr('Sortear'),
                        alTocar: _ocupado || noSortear != null
                            ? null
                            : () => _hacer(() async {
                                  await sortearReal(san.id);
                                  if (mounted) await mostrarResultadoSorteoReal(context, san.id);
                                  return null;
                                }),
                      )
                    : null,
                noEmpezar: noEmpezar,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ErrorConIcono(_error!),
                ),
              if (noEmpezar != null && !(widget.conBloque && noEmpezar == noSortear && !solo))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: verQuienes && noEmpezar == noSortear
                      ? Semantics(
                          button: true,
                          child: InkWell(
                            onTap: () => Navigator.of(context).pushNamed('/invitaciones/${san.id}'),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: 1,
                                child: Text(
                                  noEmpezar,
                                  style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.primary),
                                ),
                              ),
                            ),
                          ),
                        )
                      : Text(
                          noEmpezar,
                          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                ),
              // 0.42.0: sobran números y ya hay gente dentro (con la app): se les ofrece.
              if (san.porNumeros && faltan > 0 && _hayAQuienOfrecer(san.id))
                TextButton(
                  onPressed: _ocupado ? null : () => _ofrecerLibres(san),
                  child: Text(textoOfrecerLibres(faltan, san.escala), textAlign: TextAlign.center),
                ),
              if (sePuedeDejar)
                TextButton(
                  onPressed: _ocupado ? null : () => _dejarloEn(san),
                  child: Text(tr('Dejarlo en {cantidadSola}', {'cantidadSola': cantidadSola(ocupados, san.escala)})),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// «Cómo se comprueba» en el modo real: lo que guarda el servidor (`ver_sorteo` y `repetir_sorteo`).
Future<void> comprobarSorteoDeSanReal(BuildContext context, String sanId) async {
  try {
    final ({String clave, int entraron, int fuera, RepeticionSorteo repeticion}) c = await comprobarSorteoReal(sanId);
    if (!context.mounted) return;
    await mostrarComoSeComprueba(
      context,
      clave: c.clave,
      cifras: cifrasDelSorteo(c.entraron, c.fuera),
      repetir: () => c.repeticion,
    );
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
}

/// La hoja «Invitar» de quien organiza: el enlace personal de cada persona invitada (con
/// `invitaciones_del_san`), cómo va cada quien y el enlace general para los sanes de entrar solos.
Future<void> mostrarEnlaceReal(BuildContext context, San san) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaInvitar(san: san, avisarEn: context),
  );
}

void _copiar(BuildContext context, String texto, String aviso) {
  Clipboard.setData(ClipboardData(text: texto));
  avisar(context, aviso);
}

class _HojaInvitar extends StatefulWidget {
  const _HojaInvitar({required this.san, required this.avisarEn});

  final San san;
  final BuildContext avisarEn;

  @override
  State<_HojaInvitar> createState() => _EstadoHojaInvitar();
}

class _EstadoHojaInvitar extends State<_HojaInvitar> {
  Map<String, String>? _codigos;
  String? _error;

  /// Nulo mientras se lee; el interruptor «Código del san».
  bool? _entranSolos;
  bool _cambiando = false;
  String? _errorInterruptor;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    try {
      final Map<String, String> c = await codigosDelSan(widget.san.id);
      if (mounted) setState(() => _codigos = c);
    } on ErrorDeServidor catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
    try {
      final bool si = await entranSolosDeReal(widget.san.id);
      if (mounted) setState(() => _entranSolos = si);
    } on ErrorDeServidor catch (e) {
      // Sin saberlo, se deja apagado (no se ofrece el código) y se dice por qué.
      if (mounted) {
        setState(() {
          _entranSolos = false;
          _errorInterruptor = e.mensaje;
        });
      }
    }
  }

  Future<void> _cambiarEntranSolos(bool si) async {
    if (_cambiando) return;
    setState(() {
      _cambiando = true;
      _errorInterruptor = null;
    });
    try {
      await cambiarEntranSolosReal(widget.san.id, si);
      if (mounted) setState(() => _entranSolos = si);
    } on ErrorDeServidor catch (e) {
      // El interruptor se queda como estaba.
      if (mounted) setState(() => _errorInterruptor = e.sesionVencida ? null : e.mensaje);
    } finally {
      if (mounted) setState(() => _cambiando = false);
    }
  }

  static String _estadoTexto(String estado) {
    switch (estado) {
      case 'activo':
        return tr('Aceptó');
      case 'rechazo':
        return tr('No aceptó');
      case 'salio':
        return tr('Salió');
      default:
        return tr('Invitación sin responder');
    }
  }

  /// «Compartir enlace» y «Copiar código»: si la entrada con el enlace está apagada, primero la
  /// enciende (una llamada a `cambiar_entran_solos`) y después copia.
  Future<void> _darEnlace(String texto, String aviso) async {
    if (_entranSolos != true) {
      // Safari no deja copiar ni abrir WhatsApp después de esperar al servidor: se enciende y se pide otro toque.
      await _cambiarEntranSolos(true);
      if (_entranSolos == true && mounted) avisar(context, tr('Listo: la entrada con el enlace está encendida. Toca otra vez.'));
      return;
    }
    if (!cerrarUnaVez(context)) return;
    _copiar(widget.avisarEn, texto, aviso);
  }

  /// «Enviar por WhatsApp»: igual que copiar, enciende la entrada si hace falta y abre WhatsApp.
  Future<void> _enviarPorWhatsApp(String enlace) async {
    if (_entranSolos != true) {
      await _cambiarEntranSolos(true);
      if (_entranSolos == true && mounted) avisar(context, tr('Listo: la entrada con el enlace está encendida. Toca otra vez.'));
      return;
    }
    if (!cerrarUnaVez(context)) return;
    abrirEnlaceUnaVez(urlWhatsApp('', texto: mensajeEnlaceDelSan(widget.san, enlace))); // tras-await-ok: si hubo que esperar, arriba se salió
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = widget.san;
    final List<({String fila, String nombre, String estado})> gente = sanesReales.genteDe(san.id);
    final int sinAceptar = gente
        .where((({String fila, String nombre, String estado}) g) =>
            g.estado == 'invitado' && !sanesReales.libro.esSinAppFila(g.fila))
        .length;
    final String clave = claveNormal(sanesReales.claveDe[san.id] ?? '');
    final String general = enlaceDelSan(san.id);
    final bool abierto = _entranSolos == true;
    // Ya no quedan lugares: los números de quienes están (o están invitados) llenan el cupo.
    final bool lleno = san.participaciones.fold<int>(0, (int a, Participacion p) => a + p.numeros) >= san.numeros;
    final String cupo = cantidadSola(san.numeros, san.escala);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Semantics(header: true, child: Text(tr('Invitar a {nombre}', {'nombre': san.nombre}), style: t.textTheme.titleLarge)),
          // 0. Las invitaciones personales que siguen sin aceptar.
          if (sinAceptar > 0)
            Grupo(margen: const EdgeInsets.only(top: 12), hijos: <Widget>[
              Fila(
                titulo: tr('Invitaciones ({sinAceptar} sin aceptar)', {'sinAceptar': sinAceptar}),
                subtitulo: tr('Manda a cada persona su enlace.'),
                flecha: true,
                alTocar: () {
                  if (!cerrarUnaVez(context)) return;
                  Navigator.of(widget.avisarEn).pushNamed('/invitaciones/${san.id}');
                },
              ),
            ]),
          // 1. El enlace del san: el camino principal para invitar.
          Grupo(titulo: tr('Enlace del san'), margen: const EdgeInsets.only(top: 12), hijos: <Widget>[
            Fila(
              titulo: tr('Mándalo a quien quieras invitar. Con ese código entra directo al san.'),
              pie: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Semantics(
                    label: tr('Código del san'),
                    child: SelectableText(
                      clave,
                      textAlign: TextAlign.center,
                      style: t.textTheme.headlineMedium!.copyWith(
                          letterSpacing: 2,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (lleno) ...<Widget>[
                    Text(
                      tr('El san está completo ({cupo} de {cupo}). Para invitar a más gente, agrega lugares en «Personas y fechas».', {'cupo': cupo}),
                      style: t.textTheme.bodyMedium,
                    ),
                    if (!san.seRifa)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () {
                            if (!cerrarUnaVez(context)) return;
                            Navigator.of(widget.avisarEn).pushNamed('/armar', arguments: san);
                          },
                          child: Text(tr('Personas y fechas')),
                        ),
                      ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: FilledButton.icon(
                        onPressed: _cambiando ? null : () => _enviarPorWhatsApp(general),
                        icon: const Icon(Icons.chat_rounded),
                        label: Text(tr('Enviar por WhatsApp')),
                      ),
                    ),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _cambiando ? null : () => _darEnlace(mensajeEnlaceDelSan(san, general), tr('Copiamos el mensaje con el enlace.')),
                            icon: const Icon(Icons.share_rounded),
                            label: Text(tr('Copiar el mensaje')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _cambiando ? null : () => _darEnlace(clave, tr('Copiamos el código')),
                            icon: const Icon(Icons.copy_rounded),
                            label: Text(tr('Copiar código')),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            MergeSemantics(
              child: Fila(
                titulo: tr('Dejar entrar con el enlace del san'),
                subtitulo: abierto
                    ? tr('Encendido: quien tenga el enlace entra, hasta llenar el cupo.')
                    : tr('Apagado: solo entra quien tú agregues.'),
                fin: Switch(
                  value: abierto,
                  onChanged: _entranSolos == null || _cambiando ? null : _cambiarEntranSolos,
                ),
              ),
            ),
          ]),
          if (_errorInterruptor != null) ErrorConIcono(_errorInterruptor!),
          // 2. Las personas que agregó quien organiza, cada una con su enlace.
          if (_error != null) ErrorConIcono(_error!),
          if (_codigos == null && _error == null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
            ),
          Grupo(titulo: tr('Personas que agregaste tú'), margen: const EdgeInsets.only(top: 20), hijos: <Widget>[
            if (gente.isEmpty && san.seRifa)
              Fila(
                titulo: tr('Todavía no hay nadie'),
                subtitulo: tr('En un san que se rifa la gente entra con el enlace del san.'),
              ),
            if (gente.isEmpty && !san.seRifa)
              Fila(
                titulo: tr('Todavía no has agregado a nadie'),
                pie: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonal(
                    onPressed: () {
                      if (!cerrarUnaVez(context)) return;
                      Navigator.of(widget.avisarEn).pushNamed('/armar', arguments: san);
                    },
                    child: Text(tr('Agregar personas')),
                  ),
                ),
              ),
            for (final ({String fila, String nombre, String estado}) g in gente)
              Fila(
                titulo: g.nombre,
                subtitulo: sanesReales.libro.esSinAppFila(g.fila) ? tr('Sin la app · la llevas tú') : _estadoTexto(g.estado),
                pie: g.estado == 'invitado' && _codigos?[g.fila] != null
                    ? Wrap(
                        spacing: 4,
                        children: <Widget>[
                          if (!sanesReales.libro.esSinAppFila(g.fila))
                            BotonInvitar(
                              persona: porInvitarDeFila(san.id, g.fila, g.nombre, _codigos![g.fila]!),
                              san: san.nombre,
                              alTocar: () => setState(() {}),
                            ),
                          // Sin celular, «Copiar su mensaje» ya es el botón de arriba.
                          if (sanesReales.telefonoDeFila(g.fila).trim().isNotEmpty)
                            TextButton.icon(
                            icon: const Icon(Icons.link_rounded),
                            label: Text(tr('Copiar su mensaje')),
                            onPressed: () {
                              final String mensaje = porInvitarDeFila(san.id, g.fila, g.nombre, _codigos![g.fila]!).mensaje;
                              if (!cerrarUnaVez(context)) return;
                              _copiar(widget.avisarEn, mensaje, tr('Copiamos el mensaje con el enlace.'));
                            },
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.copy_rounded),
                            label: Text(tr('Copiar su código')),
                            onPressed: () {
                              final String codigo = _codigos![g.fila]!;
                              if (!cerrarUnaVez(context)) return;
                              _copiar(widget.avisarEn, codigo, tr('Copiamos el código de {nombre}', {'nombre': g.nombre}));
                            },
                          ),
                        ],
                      )
                    : null,
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              tr('Cada persona que agregas tú entra con su propio enlace y ocupa su lugar.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quien organiza quita a alguien que todavía no aceptó (`retirar_invitacion`).
Future<void> quitarInvitacionReal(BuildContext context, San san, Miembro m) async {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  if (fila == null || !_enCursoInvitacion.add(fila)) return;
  try {
    await _quitarInvitacion(context, san, m, fila);
  } finally {
    _enCursoInvitacion.remove(fila);
  }
}

final Set<String> _enCursoInvitacion = <String>{};

Future<void> _quitarInvitacion(BuildContext context, San san, Miembro m, String fila) async {
  final bool? si = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text(tr('¿Quitar a {corto} del san?', {'corto': m.corto})),
      content: Text(tr('Todavía no aceptó la invitación.')),
      actions: <Widget>[
        TextButton(onPressed: () => cerrarUnaVez(ctx, false), child: Text(tr('Cancelar'))),
        FilledButton(onPressed: () => cerrarUnaVez(ctx, true), child: Text(tr('Quitar'))),
      ],
    ),
  );
  if (si != true) return;
  try {
    await retirarInvitacionReal(san.id, fila);
    if (context.mounted) avisar(context, conPunto(tr('Quitamos a {corto}', {'corto': m.corto})));
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
}

/// «Seguir» un san sin terminar del servidor: lo lee y abre /armar donde iba.
Future<void> seguirBorradorReal(BuildContext context, BorradorReal b) => unaVez('seguir:${b.id}', () async {
  try {
    final String? sanId = await leerBorradorArmar(b.id);
    if (!context.mounted) return;
    final San? san = sanId == null ? null : sanPorId(sanId);
    if (san == null || sanesReales.estadoDe[san.id] != 'formando') {
      avisar(context, tr('Ese san ya no se puede armar. Puedes borrarlo.'));
      return;
    }
    await Navigator.of(context).pushNamed('/armar', arguments: san);
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
});

/// «Borrar» un san sin terminar del servidor.
Future<void> borrarBorradorConAviso(BuildContext context, BorradorReal b) => unaVez('borrar:${b.id}', () async {
  try {
    await borrarBorradorReal(b.id);
    if (context.mounted) avisar(context, tr('Borré “{nombre}”', {'nombre': b.nombre}));
  } on ErrorDeServidor catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
  }
});

/// «Así quedó»: después de sortear, cada fecha con quién cobra, y «Cómo se comprueba» (`ver_sorteo`).
Future<void> mostrarResultadoSorteoReal(BuildContext context, String sanId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) {
      final ThemeData t = Theme.of(hoja);
      final San? san = sanPorId(sanId);
      final List<DateTime> fechas = san?.fechasFijas ?? const <DateTime>[];
      final List<List<Cobro>> cobros = san?.cobrosFijos ?? const <List<Cobro>>[];
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            Semantics(header: true, child: Text(tr('Así quedó'), style: t.textTheme.titleLarge)),
            Grupo(margen: const EdgeInsets.only(top: 12), hijos: <Widget>[
              for (int i = 0; i < fechas.length && i < cobros.length; i++)
                Fila(
                  titulo: '${fechaCortaInicial(fechas[i])} ${fechas[i].year}',
                  subtitulo: cobros[i].isEmpty
                      ? tr('Sin turno todavía')
                      : cobros[i].map((Cobro c) => c.miembro.corto).join(tr(' y ')),
                ),
            ]),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                if (!cerrarUnaVez(hoja)) return;
                comprobarSorteoDeSanReal(context, sanId);
              },
              child: Text(tr('¿Cómo se comprueba?')),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => cerrarUnaVez(hoja), child: Text(tr('Entendido'))),
          ],
        ),
      );
    },
  );
}
