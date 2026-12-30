import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../ayudas.dart';
import '../idioma.dart';
import '../servidor/modo.dart';
import '../datos.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/ayuda.dart';
import 'comprobar.dart';
import '../real/pagos_reales.dart' show EstadoComision, PagoReal, estadoDeComision, pagoDeComision;
import '../real/detalle_cobro.dart' show FilaDetalleCobro, textoPersonasQuePagaron;
import 'detalle_cobro.dart';
import 'real/barra_san_real.dart';
import 'real/tu_llevas_real.dart';
import 'real/whatsapp_bloque.dart' show LineaWaDelSan;
import 'real/cambios_real.dart';
import '../real/cambios_reales.dart' show cambiosReales;
import '../real/divisiones_reales.dart' show divisionesReales;
import 'real/division_real.dart' show TarjetaDivisiones, dividirMiNumeroReal, etiquetaDeDividirReal, ofreceDividirReal;
import 'real/pagos_real.dart' show diaYFecha, CuotasDeFechaReal, LineaLoQueTeLlega, fechaIdReal, lineaTuComisionReal, cuotaRealDe, cuotaPorFechaReal, dineroOGuion;
import '../real/pagos_reales.dart' show CuotaReal;
import 'real/salida_real.dart' show sacarDelSanReal;
import 'real/gestion_san_real.dart' show hojaQuitarDelSanReal;
import 'sin_app.dart';
import '../real/sanes_reales.dart';
import 'dividir.dart';
import 'salida.dart' show BandaSalida;
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/ronda.dart';
import '../widgets/menu_san.dart';
import '../widgets/selector_secciones.dart';
import '../widgets/marco_escritorio.dart';
import '../widgets/linea_cobros.dart';
import '../widgets/cerrar_hoja.dart';
import '../widgets/tarjeta_san.dart' show esSanClasico, estadoConPildora, textoDeEstadoSan, textoGenteDelSan, tonoDeEstadoSan;
import '../widgets/piezas_telefono.dart';

/// F46 (0.41.0): las tres secciones del san. La del medio muestra la fecha que sigue: se llama «Ahora», no «Este mes».
List<String> get seccionesDelSan => <String>[tr('Cobros'), tr('Ahora'), tr('Miembros')];

/// El san «por números» (San de Contabilidad): resumen, selector y tres secciones: Cobros,
/// Ahora y Miembros.
class PantallaSanNumeros extends StatefulWidget {
  const PantallaSanNumeros({super.key, this.pestana = 0, this.san});

  final int pestana;

  /// El san que se muestra; sin él, el San de Contabilidad.
  final San? san;

  @override
  State<PantallaSanNumeros> createState() => _EstadoPantallaSanNumeros();
}

class _EstadoPantallaSanNumeros extends State<PantallaSanNumeros> {
  late int _vista;

  @override
  void initState() {
    super.initState();
    _vista = widget.pestana.clamp(0, 2).toInt();
    if (modoReal) {
      cambiosReales.cargarSan((widget.san ?? contabilidad).id);
      divisionesReales.cargarSan((widget.san ?? contabilidad).id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final San san = widget.san ?? contabilidad;
    if (esEscritorio(context)) return _escritorio(context, san);
    final Widget cuerpo;
    switch (_vista) {
      case 0:
        cuerpo = _PestanaCobros(san: san);
        break;
      case 1:
        // En el modo real, las cuotas de la fecha salen del servidor.
        cuerpo = modoReal ? CuotasDeFechaReal(san: san) : _PestanaMes(san: san);
        break;
      default:
        cuerpo = _PestanaMiembros(san: san);
    }
    // Modo real (0.37.0, maqueta `san-claro.png`): la cabecera sobre el papel con el nombre en Fraunces, los datos en
    // píldoras, «Para empezar faltan…» con «Invitar», las fechas en cuadritos y, abajo, una sola fila de botones.
    if (modoReal) {
      return Scaffold(
        backgroundColor: context.col.superficie,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _cabezaTelefono(context, san),
            Expanded(
              child: NestedScrollView(
                headerSliverBuilder: (BuildContext context, bool _) => <Widget>[
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        ..._cabeceraTelefono(context, san),
                        SelectorSecciones(
                          etiquetas: seccionesDelSan,
                          actual: _vista,
                          alElegir: (int v) => setState(() => _vista = v),
                        ),
                      ],
                    ),
                  ),
                ],
                body: cuerpo,
              ),
            ),
          ],
        ),
        bottomNavigationBar: barraDeSanReal(san, conBloque: true),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(san.nombre),
        actions: <Widget>[MenuSan(san: san)],
        leading: BotonVolver('/sanes'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ..._cabecera(context, san),
          SelectorSecciones(
            etiquetas: seccionesDelSan,
            actual: _vista,
            alElegir: (int v) {
              setState(() => _vista = v);
            },
          ),
          Expanded(child: cuerpo),
        ],
      ),
      // Modo real: armar, sortear y empezar (solo quien organiza, mientras se arma).
      bottomNavigationBar: modoReal ? barraDeSanReal(san) : null,
    );
  }

  /// La cabecera del san en el teléfono: volver, el nombre (hasta dos renglones, Fraunces 23), «Compartir invitación»
  /// si se puede invitar y el menú del san.
  Widget _cabezaTelefono(BuildContext context, San san) {
    final ColoresMiSan k = context.col;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: iconosSobrePapel(Theme.of(context).brightness),
      child: Padding(
        padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top + 6, 4, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            BotonVolver('/sanes'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 8, left: 2),
                child: Semantics(
                  header: true,
                  child: Text(san.nombre, style: estiloTitulo(23, altura: 1.12, color: k.tinta)),
                ),
              ),
            ),
            if (puedeInvitarReal(san)) BotonCompartirInvitacion(san: san),
            MenuSan(san: san),
          ],
        ),
      ),
    );
  }

  /// Lo de arriba del san en el teléfono: los datos en píldoras (el lector los dice en una línea), «Para empezar
  /// faltan…» con «Invitar» y «Ver quiénes faltan» (quien organiza, mientras se arma), WhatsApp, las invitaciones
  /// sin aceptar, las fechas con los puestos de la ronda (F2/F3: los mismos de Inicio y de la computadora) y la
  /// salida.
  List<Widget> _cabeceraTelefono(BuildContext context, San san) {
    final ColoresMiSan k = context.col;
    final String? personas = textoGenteDelSan(san);
    final int nFechas = san.numerosPorFecha > 0 ? san.numeros ~/ san.numerosPorFecha : san.fechasCobro.length;
    final bool bloqueInvitar = puedeInvitarReal(san);
    final bool clasico = esSanClasico(san);
    final List<PuestoRonda> puestos = puestosDeFechas(san);
    final int n = puestos.length;
    final int prox = indiceDeLaProxima(san);
    final DateTime h = hoy;
    final DateTime? fProx = prox >= 0 ? puestos[prox].fecha : null;
    final bool proxEsHoy = fProx != null && fProx.year == h.year && fProx.month == h.month && fProx.day == h.day;
    final bool conTu = puestos.any((PuestoRonda p) => p.mio);
    final TextStyle chico = TextStyle(
      fontFamily: familiaLetra,
      fontSize: 12,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: k.secundario,
    );
    return <Widget>[
      // F43: las píldoras arrancan en el mismo margen que lo de abajo (16), no debajo del título.
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Semantics(
          label: <String>[_lineaPrecio(san), if (personas != null) personas].join('. '),
          excludeSemantics: true,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              // F14: un san clásico (un turno cada quien) habla de «la cuota» y de turnos, no de números.
              DatoPildora(fuerte: san.dinero(san.valorNumero), resto: clasico ? tr(' la cuota') : tr(' el número')),
              if (nFechas > 0)
                DatoPildora(
                  fuerte: '$nFechas',
                  resto: clasico ? (nFechas == 1 ? tr(' turno') : tr(' turnos')) : (nFechas == 1 ? tr(' fecha') : tr(' fechas')),
                ),
              if (personas != null) DatoPildora(fuerte: personas),
            ],
          ),
        ),
      ),
      if (bloqueInvitar) BloqueParaEmpezar(san: san),
      // Quien no organiza tiene la misma fila «Tú llevas…» en su propia tarjeta.
      if (!bloqueInvitar && puedeCambiarMisNumeros(san)) TarjetaTuLlevas(san: san),
      if (puedeOrganizar(san)) LineaWaDelSan(key: ValueKey<String>('wa-${san.id}'), sanId: san.id, sinApp: _cuantosSinApp(san)),
      if (puedeOrganizar(san) && !bloqueInvitar)
        Builder(builder: (BuildContext context) {
          final int sinAceptar = sanesReales
              .genteDe(san.id)
              .where((({String fila, String nombre, String estado}) g) =>
                  g.estado == 'invitado' && !sanesReales.libro.esSinAppFila(g.fila))
              .length;
          if (sinAceptar == 0) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Tarjeta(hijos: <Widget>[
              Fila(
                inicio: const CuadritoIcono(IconoMiSan.invitacion),
                titulo: tr('Invitaciones · {sinAceptar} sin aceptar', {'sinAceptar': sinAceptar}),
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/invitaciones/${san.id}'),
              ),
            ]),
          );
        }),
      if (n > 0) ...<Widget>[
        EtiquetaSeccion(
          tr('Fechas'),
          derecha: fProx == null
              ? null
              : (proxEsHoy ? tr('La {v1} es hoy, {diaYFecha}', {'v1': prox + 1, 'diaYFecha': diaYFecha(fProx)}) : tr('Próxima: la {v1}, {diaYFecha}', {'v1': prox + 1, 'diaYFecha': diaYFecha(fProx)})),
        ),
        // F2: la tira dice lo ya entregado (y lo que se debe) igual que la ronda; el lector la oye en una frase.
        Semantics(
          container: true,
          label: descripcionDeRonda(puestos),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final PuestoRonda p in puestos)
                    SizedBox(
                      width: 34,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AsientoRonda(puesto: p, lado: 34),
                          if (conTu)
                            SizedBox(
                              height: 18,
                              child: p.mio
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(leyendaTu, maxLines: 1, softWrap: false, style: chico),
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: LeyendaRonda(puestos: puestos),
        ),
      ],
      BandaSalida(san: san),
    ];
  }

  /// Lo de arriba del san (precio y fechas, personas, WhatsApp, invitaciones, la ronda y la salida). Lo usan el
  /// teléfono y la computadora (allí sin la ronda ni el precio: van en la línea de Cobros y en el encabezado).
  List<Widget> _cabecera(BuildContext context, San san, {bool escritorio = false}) {
    final ThemeData t = Theme.of(context);
    return <Widget>[
      if (!escritorio)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(
          _lineaPrecio(san),
          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ),
      if (modoReal && textoGenteDelSan(san) != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text(textoGenteDelSan(san)!,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
      if (modoReal && puedeOrganizar(san)) LineaWaDelSan(key: ValueKey<String>('wa-${san.id}'), sanId: san.id, sinApp: _cuantosSinApp(san)),
      if (modoReal && puedeOrganizar(san))
        Builder(builder: (BuildContext context) {
          final int sinAceptar = sanesReales
              .genteDe(san.id)
              .where((({String fila, String nombre, String estado}) g) =>
                  g.estado == 'invitado' && !sanesReales.libro.esSinAppFila(g.fila))
              .length;
          if (sinAceptar == 0) return const SizedBox.shrink();
          return Grupo(
            margen: const EdgeInsets.fromLTRB(0, 12, 0, 0),
            hijos: <Widget>[
              Fila(
                inicio: const CuadritoIcono(IconoMiSan.invitacion),
                titulo: tr('Invitaciones · {sinAceptar} sin aceptar', {'sinAceptar': sinAceptar}),
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/invitaciones/${san.id}'),
              ),
            ],
          );
        }),
      // La firma «la ronda» arriba del san: un puesto por fecha, el próximo en coral y «Tú» marcado.
      if (modoReal && !escritorio && san.fechasCobro.isNotEmpty && san.cobros.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Ronda.deFechas(san: san),
        ),
      // En computadora no hay «Para empezar…»: la fila «Tú llevas…» va en su tarjeta.
      if (escritorio && puedeCambiarMisNumeros(san)) TarjetaTuLlevas(san: san),
      BandaSalida(san: san),
    ];
  }

  /// Un san por dentro en computadora, como la maqueta aprobada: arriba volver, el cuadre, el Excel y el menú; el
  /// estado, el nombre y los datos del san (con los cambios de turno a la derecha); Cobros como una línea de lado a
  /// lado; y debajo, a la vez, «Ahora» (cuotas de la fecha, atrasadas y accesos) y «Miembros». Las mismas
  /// piezas del teléfono; cada fecha de la línea abre su tarjeta de siempre.
  Widget _escritorio(BuildContext context, San san) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[estado, sinTerminar]),
        builder: (BuildContext context, Widget? _) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints cs) {
            final double lado = math.max(44, (cs.maxWidth - anchoMaximoTrabajo) / 2);
            final double ancho = cs.maxWidth - 2 * lado;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(lado, 18, lado, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _barraEscritorio(context, san),
                  const SizedBox(height: 18),
                  _encabezadoEscritorio(context, san),
                  const SizedBox(height: 18),
                  _cobrosEscritorio(context, san),
                  const SizedBox(height: 28),
                  _abajoEscritorio(context, san, ancho),
                ],
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: modoReal ? barraDeSanReal(san) : null,
    );
  }

  /// «‹ Sanes» a la izquierda; a la derecha el cuadre, el Excel y el menú ⋮ (las mismas acciones del menú).
  Widget _barraEscritorio(BuildContext context, San san) {
    final bool admin = puedeOrganizar(san);
    return Row(
      children: <Widget>[
        TextButton.icon(
          onPressed: () => volver(context, '/sanes'),
          icon: const Icon(Icons.chevron_left_rounded),
          label: Text(tr('Sanes')),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              if (menuSanConCuadre(san))
                OutlinedButton.icon(
                  onPressed: () => elegirEnMenuSan(context, san, 'cuadre'),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: Text(admin ? tr('Cuadre del san') : tr('Mi cuadre')),
                ),
              if (menuSanConExcel(san))
                OutlinedButton.icon(
                  onPressed: () => elegirEnMenuSan(context, san, 'excel'),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(tr('Descargar Excel completo del san')),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: context.col.tarjeta,
                  border: Border.all(color: context.col.borde, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: MenuSan(san: san, sinAtajos: true),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// El estado y el rol, el nombre grande, el precio y las personas; a la derecha, si hay, los cambios de turno y
  /// las divisiones pendientes.
  Widget _encabezadoEscritorio(BuildContext context, San san) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    // F52: «En marcha» no lleva píldora (es lo normal y no pide nada); lo demás, la misma píldora del teléfono.
    final String estadoSan = modoReal ? (sanesReales.estadoDe[san.id] ?? '') : '';
    // F53: «Lo administras» o «Participas», sin «Por números» delante.
    final String rol = modoReal
        ? (puedeOrganizar(san) ? tr('Lo administras') : tr('Participas'))
        : (san.porNumeros ? tr('Por números · {v1}', {'v1': puedeOrganizar(san) ? tr('administras') : tr('participas')}) : (puedeOrganizar(san) ? tr('Administras') : tr('Participas')));
    final Widget izquierda = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (estadoConPildora(estadoSan))
              PildoraEstado(textoDeEstadoSan(estadoSan), tono: tonoDeEstadoSan(estadoSan)),
            Text(rol, style: t.textTheme.titleSmall!.copyWith(color: k.tintaSuave)),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(san.nombre, style: estiloTitulo(46, peso: FontWeight.w700, altura: 1.05, color: k.tinta)),
        ),
        const SizedBox(height: 10),
        Text(
          _lineaPrecio(san),
          style: _cifras(t.textTheme.bodyLarge!, peso: FontWeight.w600, color: k.tinta),
        ),
      ],
    );
    final Widget datos = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        izquierda,
        // Las personas, WhatsApp, invitaciones y la salida: lo mismo que en el teléfono (sin la ronda: aquí
        // la línea de Cobros la reemplaza). Su sangría de teléfono se quita para alinear con el nombre.
        Transform.translate(
          offset: const Offset(-16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _cabecera(context, san, escritorio: true),
          ),
        ),
      ],
    );
    if (!modoReal) return datos;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints cs) {
        // Las tarjetas (cambios de turno y divisiones) van al lado si al nombre le quedan al menos 360 px; si no,
        // debajo del encabezado, a lo ancho.
        const double tarjetas = 452, hueco = 24;
        final bool alLado = cs.maxWidth - tarjetas - hueco >= 360;
        final Widget lado = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TarjetaCambiosDeTurno(san: san, margen: alLado ? const EdgeInsets.only(left: hueco) : const EdgeInsets.only(top: 12)),
            TarjetaDivisiones(
                san: san, margen: alLado ? const EdgeInsets.only(left: hueco, top: 8) : const EdgeInsets.only(top: 8)),
          ],
        );
        if (!alLado) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[datos, lado]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(child: datos),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: tarjetas + hueco), child: lado),
          ],
        );
      },
    );
  }

  /// Encabezado de sección en computadora: título en Fraunces con raya de tinta debajo y algo a la derecha.
  Widget _tituloEscritorio(BuildContext context, String texto, {Widget? derecha}) {
    final ColoresMiSan k = context.col;
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.tinta, width: 2))),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Semantics(header: true, child: Text(texto, style: estiloTitulo(24, color: k.tinta))),
            const SizedBox(width: 16),
            if (derecha != null) Expanded(child: Align(alignment: Alignment.centerRight, child: derecha)),
          ],
        ),
      ),
    );
  }

  /// Cobros: la línea de fechas con su leyenda; cada fecha abre su tarjeta de siempre (la del teléfono). Los estados y
  /// la leyenda son los de la ronda (F3), los mismos de la tira del teléfono y de Inicio.
  Widget _cobrosEscritorio(BuildContext context, San san) {
    final List<DateTime> fechas = san.fechasCobro;
    final List<PuestoRonda> ronda = puestosDeFechas(san);
    final List<PuestoDeCobro> puestos = <PuestoDeCobro>[
      for (final PuestoRonda p in ronda)
        PuestoDeCobro(
          numero: p.numero,
          nombre: p.cobran.isEmpty ? tr('Sin turno todavía') : p.cobran.join(tr(' y ')),
          fecha: p.fecha == null ? '' : fechaSinDia(p.fecha!),
          estado: p.estado,
          mio: p.mio,
          deben: p.deben,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _tituloEscritorio(context, tr('Cobros'), derecha: fechas.isEmpty ? null : LeyendaRonda(puestos: ronda, alFinal: true)),
        if (fechas.isEmpty)
          _sinFechas(san, margen: const EdgeInsets.only(top: 12))
        else
          LineaDeCobros(
            puestos: puestos,
            alTocar: (int i) => _abrirFecha(context, san, i),
          ),
      ],
    );
  }

  /// La tarjeta de la fecha [i] (la misma de Cobros en el teléfono), en un diálogo.
  void _abrirFecha(BuildContext context, San san, int i) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[estado, sinTerminar, sanesReales]),
            builder: (BuildContext ctx, Widget? _) => SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: tr('Cerrar'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => cerrarUnaVez(ctx),
                    ),
                  ),
                  if (i < san.fechasCobro.length && i < san.cobros.length)
                    _FilaFecha(
                      san: san,
                      indice: i,
                      fecha: san.fechasCobro[i],
                      cobran: san.cobros[i],
                      proxima: i == (modoReal ? indiceDeLaProxima(san) : san.proximaFecha),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// «Ahora» (cuotas de la fecha | atrasadas y accesos) y, a la derecha, «Miembros». Angosto: uno debajo del otro.
  Widget _abajoEscritorio(BuildContext context, San san, double ancho) {
    final ThemeData t = Theme.of(context);
    final Widget miembros = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _tituloEscritorio(
          context,
          tr('Miembros'),
          derecha: Text(
            _textoParticipantes(san),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.bodyMedium!.copyWith(color: context.col.tintaSuave),
          ),
        ),
        _PestanaMiembros(san: san, incrustada: true, conConteo: false, conAccesos: false),
      ],
    );
    final List<Widget> deFecha = <Widget>[
      if (modoReal)
        CuotasDeFechaReal(san: san, conAtrasadas: false, incrustada: true)
      else
        SizedBox(height: 480, child: _PestanaMes(san: san)),
    ];
    final List<Widget> atrasadasYAccesos = <Widget>[
      if (modoReal) CuotasDeFechaReal(san: san, conFecha: false, incrustada: true),
      ..._accesosDelSan(san),
    ];
    Widget columna(List<Widget> hijos) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos);
    Widget esteMes(double w) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _tituloEscritorio(context, seccionesDelSan[1]),
            if (w >= 640)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 4, child: columna(deFecha)),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: columna(atrasadasYAccesos)),
                ],
              )
            else ...<Widget>[...deFecha, ...atrasadasYAccesos],
          ],
        );
    // Cada columna mide al menos lo de un teléfono (320): ahí ya se probó que nada se desborda.
    if (ancho < 760) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[esteMes(ancho), const SizedBox(height: 28), miembros],
      );
    }
    final double der = (ancho * 0.33).clamp(320, 360).toDouble();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: esteMes(ancho - der - 36)),
        const SizedBox(width: 36),
        SizedBox(width: der, child: miembros),
      ],
    );
  }
}

/// «RD\$2,000 el número · quincenal · 10 fechas»; en un san clásico (F14), «RD\$1,000 la cuota · … · 6 turnos»; con
/// fechas a la medida (F41), su ritmo en palabras («cada 2 semanas, los jueves») en vez de «a la medida». En el modo
/// real no se enseña una cuenta de la app («cada número cobra»). Teléfono y computadora.
String _lineaPrecio(San san) {
  final bool clasico = modoReal ? esSanClasico(san) : !san.porNumeros;
  final String precio = clasico
      ? '${san.dinero(san.valorNumero)} ${modoReal ? tr('la cuota') : tr('por persona')}'
      : tr('{dinero} el número', {'dinero': san.dinero(san.valorNumero)});
  final int cuantas = san.aMedida
      ? san.fechasCobro.length
      : (modoReal && san.numerosPorFecha > 0 ? san.numeros ~/ san.numerosPorFecha : san.nFechas);
  final String? ritmo = san.aMedida
      ? ritmoDeFechas(san.fechasCobro)
      : (modoReal ? frecuenciaTextoDeFechas(san.calendario!, san.fechasCobro) : san.calendario!.frecuenciaTexto);
  return <String>[
    precio,
    if (ritmo != null) ritmo,
    clasico ? contar(cuantas, tr('turno'), tr('turnos')) : contar(cuantas, tr('fecha'), tr('fechas')),
    if (!modoReal && !san.aMedida) tr('cada número cobra {dinero}', {'dinero': san.dinero(san.cobroPorNumero)}),
  ].join(' · ');
}

/// F41: el ritmo de unas fechas a la medida, en palabras: «cada semana, los jueves», «cada 2 semanas, los jueves» o
/// «cada mes, el día 15». Nulo si las fechas no llevan un ritmo parejo (entonces solo se dice cuántas son).
String? ritmoDeFechas(List<DateTime> fechas) {
  if (fechas.length < 2) return null;
  DateTime dia(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  final List<int> saltos = <int>[
    for (int i = 1; i < fechas.length; i++) dia(fechas[i]).difference(dia(fechas[i - 1])).inDays,
  ];
  final int salto = saltos.first;
  if (salto > 0 && salto % 7 == 0 && saltos.every((int x) => x == salto)) {
    final int semanas = salto ~/ 7;
    final int d = fechas.first.weekday;
    final String los = losDiasDeSemana(d);
    return '${semanas == 1 ? tr('cada semana') : tr('cada {semanas} semanas', {'semanas': semanas})}, $los';
  }
  bool mesSiguiente(DateTime a, DateTime b) => (b.year * 12 + b.month) - (a.year * 12 + a.month) == 1;
  bool mensual = true;
  for (int i = 1; i < fechas.length; i++) {
    if (fechas[i].day != fechas.first.day || !mesSiguiente(fechas[i - 1], fechas[i])) mensual = false;
  }
  return mensual ? tr('cada mes, el día {day}', {'day': fechas.first.day}) : null;
}

/// F18: cuántas personas del san van sin la app (las lleva quien organiza).
int _cuantosSinApp(San san) => san.participaciones.where((Participacion p) => esSinApp(san, p.miembro)).length;

TextStyle _cifras(TextStyle base, {FontWeight? peso, Color? color}) => base.copyWith(
      fontFamily: familiaLetra,
      fontWeight: peso,
      color: color,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

String _numerosTexto(int n, [int escala = 1]) => cantidadTexto(n, escala);

/// Cuántas fechas cobra [m] (si se divide, más de una).
int _fechasQueCobra(San san, Miembro m) {
  int n = 0;
  for (final List<Cobro> f in san.cobros) {
    if (f.any((Cobro c) => c.miembro == m)) n++;
  }
  return n;
}

// ---------- 1. Cobros ----------

class _PestanaCobros extends StatelessWidget {
  const _PestanaCobros({required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final List<DateTime> fechas = san.fechasCobro;
    final List<List<Cobro>> cobros = san.cobros;
    // En el modo real, la próxima es la de la ronda (F3): la primera sin entregar que no ha pasado.
    final int prox = modoReal ? indiceDeLaProxima(san) : san.proximaFecha;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[estado, sinTerminar]),
      builder: (BuildContext context, Widget? _) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          if (modoReal) TarjetaCambiosDeTurno(san: san),
          if (modoReal) TarjetaDivisiones(san: san),
          if (fechas.isEmpty) _sinFechas(san),
          for (int i = 0; i < fechas.length && i < cobros.length; i++)
            _FilaFecha(san: san, indice: i, fecha: fechas[i], cobran: cobros[i], proxima: i == prox),
        ],
      ),
    );
  }
}

/// «Todavía no hay fechas» (Cobros en teléfono y en computadora).
Widget _sinFechas(San san, {EdgeInsets margen = const EdgeInsets.fromLTRB(16, 16, 16, 0)}) => Grupo(margen: margen, hijos: <Widget>[
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.programado),
        titulo: tr('Todavía no hay fechas'),
        subtitulo: !modoReal
            ? tr('Las fechas y quién cobra en cada una se ponen al armar el san.')
            // Sortea la app: las fechas no las pone nadie a mano, salen con la rifa.
            : san.orden == OrdenSan.sorteo
                ? (puedeOrganizar(san)
                    ? tr('Las fechas salen con la rifa. Cuando estén todos, toca «Sortear».')
                    : tr('Las fechas salen cuando quien organiza haga la rifa.'))
                : (puedeOrganizar(san)
                    ? (san.seRifa
                        ? tr('Invita a la gente con «Invitar». Cada fecha se rifa entre los que faltan.')
                        : tr('Toca «Agregar personas» para poner la gente y las fechas.'))
                    : tr('Quien organiza pone la gente y las fechas.')),
      ),
    ]);

/// Cómo va la fecha de índice [indice]: su etiqueta, cuántos deben de esa fecha y el avance de la maqueta. En el modo
/// real sale del estado de la ronda (F3/F16): «Próxima», «Ya cobró» o «Ya cobró · Ana M. debe» (lo que el servidor
/// deja ver). La usa la tarjeta de la fecha (teléfono y el diálogo de la computadora).
({String etiqueta, int? faltanPagar, AvanceDeCobro? avance}) estadoDeFecha(
    San san, int indice, DateTime fecha, List<Cobro> cobran, {required bool proxima}) {
  if (modoReal) {
    final List<PuestoRonda> puestos = puestosDeFechas(san);
    final PuestoRonda? p = indice >= 0 && indice < puestos.length ? puestos[indice] : null;
    return (
      etiqueta: p == null ? '' : etiquetaDePuesto(p),
      faltanPagar: p != null && p.estado == EstadoPuesto.entregadaConDeuda ? p.deben.length : null,
      avance: null,
    );
  }
  // La etiqueta sale de lo confirmado, no solo de la fecha, también en fechas pasadas: las
  // anteriores a la próxima ya vienen confirmadas en los datos de la maqueta; de la próxima
  // en adelante, si la fecha ya pasó según el reloj de la app, solo está confirmada si todo lo
  // que te llega lo está.
  final AvanceDeCobro? avance = proxima ? estado.avanceDe(san) : null;
  final DateTime hoy = sinTerminar.hoy;
  final bool paso = !hoy.isBefore(DateTime(fecha.year, fecha.month, fecha.day));
  final bool yoCobro = cobran.any((Cobro x) => x.miembro == yo);
  final String etiqueta;
  if (indice < san.proximaFecha) {
    etiqueta = tr('Cobrada y confirmada');
  } else if (!paso) {
    etiqueta = proxima ? tr('Próxima') : '';
  } else if (proxima) {
    etiqueta = avance == null
        ? tr('Cobrada')
        : (avance.completo ? tr('Cobrada y confirmada') : tr('Cobrada · falta confirmar'));
  } else {
    // Fechas que el reloj de la app ya pasó y de las que todavía no hay nada confirmado.
    etiqueta = yoCobro ? tr('Cobrada · falta confirmar') : tr('Cobrada');
  }
  return (etiqueta: etiqueta, faltanPagar: null, avance: avance);
}

class _FilaFecha extends StatelessWidget {
  const _FilaFecha({
    required this.san,
    required this.indice,
    required this.fecha,
    required this.cobran,
    required this.proxima,
  });

  final San san;
  final int indice;
  final DateTime fecha;
  final List<Cobro> cobran;
  final bool proxima;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    // En el modo real las cifras son las del servidor (`bruto` de `estado_cuotas`); si falta una, «—».
    final List<int?> brutos = modoReal
        ? <int?>[for (final Cobro x in cobran) cuotaRealDe(san, indice, x.miembro)?.bruto]
        : const <int?>[];
    final int? total = modoReal
        ? (brutos.contains(null) ? null : brutos.fold<int>(0, (int a, int? b) => a + b!))
        : cobran.fold<int>(0, (int a, Cobro x) => a + san.cobroDeUnidades(x.numeros));
    final ({String etiqueta, int? faltanPagar, AvanceDeCobro? avance}) e =
        estadoDeFecha(san, indice, fecha, cobran, proxima: proxima);
    final String etiqueta = e.etiqueta;
    final int? faltanPagar = e.faltanPagar;
    final AvanceDeCobro? avance = e.avance;
    final bool yoCobro = cobran.any((Cobro x) => x.miembro == yo);
    // F3/F16: ya cobró (con o sin deuda) lleva el candado; si alguien debe, además el reloj y el texto en rojo.
    final bool cobrada = etiqueta == tr('Cobrada y confirmada') || etiqueta.startsWith(leyendaYaCobro);
    // Lo que pasa por quien organiza en esa fecha (para «Por ti pasan …»).
    final int pasan = avance != null && puedeOrganizar(san)
        ? pasaPorLaOrganizadora(san, planDePagos(san: san, cobranEsaFecha: cobran), cobran)
        : 0;
    return Semantics(
      container: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        decoration: BoxDecoration(
          color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          // La próxima, en el ámbar de la ronda (F3), no en el rojo de los botones.
          border: proxima ? Border.all(color: modoReal ? context.col.avance : context.col.primario, width: 1.5) : null,
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${fechaCortaInicial(fecha)} ${fecha.year}',
                      style: _cifras(t.textTheme.titleMedium!),
                    ),
                  ),
                  if (cobrada) ...<Widget>[
                    IconoMS(IconoMiSan.candado, tam: 16, color: c.onSurfaceVariant),
                    const SizedBox(width: 6),
                  ],
                  if (faltanPagar != null && faltanPagar > 0) ...<Widget>[
                    Icon(Icons.schedule_rounded, size: 16, color: context.col.error),
                    const SizedBox(width: 4),
                  ],
                  if (etiqueta.isNotEmpty)
                    Flexible(
                      child: Text(
                        etiqueta,
                        textAlign: TextAlign.end,
                        style: t.textTheme.labelMedium!.copyWith(
                          color: faltanPagar != null && faltanPagar > 0
                              ? context.col.error
                              : (proxima ? c.onSurface : c.onSurfaceVariant),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (cobran.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text(tr('Sin turno todavía'), style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
              ),
            for (final Cobro x in cobran) _lineaCobro(context, x),
            if (avance != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                    pasan > 0
                        ? tr('Por ti pasan {dinero}\nConfirmados {dinero2} · faltan {dinero3}', {'dinero': san.dinero(pasan), 'dinero2': san.dinero(avance.confirmado), 'dinero3': san.dinero(pasan > avance.confirmado ? pasan - avance.confirmado : 0)})
                        : avance.texto,
                    style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
              ),
            // Donde cobro yo solo, el total repite un monto que confunde: no se enseña.
            if (cobran.isNotEmpty && !(cobran.length == 1 && yoCobro))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(cobran.length > 1 ? tr('Turno completo de la fecha') : tr('Total'), style: t.textTheme.bodyMedium)),
                  Text(dineroOGuion(total, moneda: san.moneda), style: _cifras(t.textTheme.bodyMedium!, peso: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Mi cobro: solo dos renglones debajo del nombre (cuándo o cómo va, y «Ver el detalle ›»). Las cuentas y
  /// quién ha pagado están en la hoja «Detalle de tu cobro».
  Widget _miTurno(BuildContext context, Cobro x, CuotaReal? real, DesgloseCobro? mio, Color texto) {
    if (modoReal) {
      return LineaLoQueTeLlega(
        san: san,
        indice: indice,
        miembro: x.miembro,
        construir: (({int neto, int ganancia, int? recibido, int? porConfirmar})? llega) => ListaDeCobro(
          san: san,
          indice: indice,
          cobrador: x.miembro,
          construir: (List<FilaDetalleCobro>? filas) => _bloqueMiTurno(
            context,
            texto,
            neto: real?.neto ?? llega?.neto,
            recibido: llega?.recibido,
            porConfirmar: llega?.porConfirmar,
            filas: filas,
            ganancia: real?.ganancia ?? llega?.ganancia ?? 0,
            cobrador: x.miembro,
          ),
        ),
      );
    }
    if (mio == null) return const SizedBox.shrink();
    return _bloqueMiTurno(
      context,
      texto,
      neto: mio.neto,
      filas: detalleDeCobroMaqueta(san, indice, x.miembro),
      parte: mio.cobraParte
          ? tr('({cantidadSola} de tus {cantidadSola2} números)', {'cantidadSola': cantidadSola(mio.cobraUnidades, mio.escala), 'cantidadSola2': cantidadSola(mio.totalUnidades, mio.escala)})
          : '',
    );
  }

  /// Una línea bajo el estado de mi cobro: la comisión que falta enviar o que espera confirmación. Solo si la
  /// fecha llegó, hay comisión y todavía no está confirmada.
  String? _lineaComision(int ganancia, Miembro cobrador) {
    if (!modoReal || ganancia <= 0 || san.recibeViaDe(cobrador) == PagoVia.organizadora) return null;
    final DateTime d = DateTime(fecha.year, fecha.month, fecha.day);
    if (d.isAfter(DateTime(hoy.year, hoy.month, hoy.day))) return null;
    final String? fechaId = fechaIdReal(san.id, indice);
    final String? fila = sanesReales.filaDe[san.id]?[cobrador.id];
    if (fechaId == null || fila == null) return null;
    final PagoReal? pago = pagoDeComision(sanesReales.libro, fechaId, fila);
    final EstadoComision e = estadoDeComision(fecha: fecha, hoy: hoy, pago: pago);
    final String? org = sanesReales.libro.filaOrganiza(san.id);
    final String quien = org == null ? tr('quien organiza') : sanesReales.libro.nombreDe(org);
    return switch (e) {
      EstadoComision.pendiente || EstadoComision.noLlego => montoPegado(tr('Le debes {dinero} de comisión a {quien}', {'dinero': san.dinero(ganancia), 'quien': quien})),
      EstadoComision.enviada => tr('Comisión enviada: falta que {quien} confirme', {'quien': quien}),
      _ => null,
    };
  }

  Widget _bloqueMiTurno(
    BuildContext context,
    Color texto, {
    int? neto,
    int? recibido,
    int? porConfirmar,
    String parte = '',
    List<FilaDetalleCobro>? filas,
    int ganancia = 0,
    Miembro? cobrador,
  }) {
    final TextTheme tt = Theme.of(context).textTheme;
    final String? lineaComision = cobrador == null ? null : _lineaComision(ganancia, cobrador);
    // Con la lista de personas, el renglón cuenta personas; sin ella, dice el dinero como antes.
    final String? porPersonas = filas == null || filas.isEmpty
        ? null
        : textoPersonasQuePagaron(fecha: fecha, hoy: hoy, filas: filas, moneda: san.moneda);
    final AvanceDeMiCobro av = neto == null
        ? (principal: null, faltan: null, porConfirmar: null, barra: null)
        : textosAvanceMiCobro(
            fecha: fecha, hoy: hoy, neto: neto, recibido: recibido, porConfirmar: porConfirmar, moneda: san.moneda);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(porPersonas ?? (filas != null && filas.isNotEmpty ? null : av.principal) ?? textoMiTurno(fecha: fecha, hoy: hoy, parte: parte),
            style: tt.labelMedium!.copyWith(color: texto)),
        if (lineaComision != null) Text(lineaComision, style: tt.labelMedium!.copyWith(color: texto)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(tr('Ver el detalle ›'),
              style: tt.labelMedium!.copyWith(color: context.col.secundario, fontWeight: FontWeight.w600)),
        ),
        if (modoReal) EnlaceCambiarMiTurno(san: san, indice: indice),
        if (modoReal) EnlaceTuFechaDeCobro(san: san, indice: indice),
      ],
    );
  }

  Widget _lineaCobro(BuildContext context, Cobro x) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool esYo = x.miembro == yo;
    final int partes = _fechasQueCobra(san, x.miembro);
    final DesgloseCobro? mio = esYo && !modoReal ? desgloseDeCobro(san, x.miembro, indice) : null;
    final CuotaReal? real = modoReal ? cuotaRealDe(san, indice, x.miembro) : null;
    final List<String> notas = <String>[
      if (partes > 1) tr('cobra en {partes} fechas', {'partes': partes}),
      if (esSinApp(san, x.miembro))
        tr('Sin la app · {cobraPorTexto}', {'cobraPorTexto': cobraPorTexto(san)})
      else if (san.recibeViaDe(x.miembro) == PagoVia.organizadora &&
          x.miembro != san.organizadora)
        tr('cobra a través de quien organiza'),
    ];
    final String nota = notas.join(' · ');
    // Mi cobro no lleva fondo de color (parecía un error): fondo normal, etiqueta «Tu cobro» y tinta normal.
    final Color tinta = c.onSurface;
    final int? miNeto = esYo ? (modoReal ? real?.neto : mio?.neto) : null;
    // F42: en mi renglón la cifra dice «Te llegan» y debajo, en tinta suave, de dónde sale (solo si las cuentas cuadran).
    final String? cuentaMia = esYo && modoReal && real != null && real.bruto > 0 && real.cuotaPropia > 0 &&
            real.bruto - real.cuotaPropia - real.ganancia == real.neto
        ? tr('Tu cuota de {dinero} de ese día se descuenta{v1}: no la mandas.', {'dinero': san.dinero(real.cuotaPropia), 'v1': real.ganancia > 0 ? tr(' (y la comisión de {dinero})', {'dinero': san.dinero(real.ganancia)}) : ''})
        : null;
    final Widget filaVisible = Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AvatarPersona(x.miembro, tam: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: <Widget>[
                    Text(
                      '${x.miembro.corto} · ${_numerosTexto(x.numeros, san.escala)}',
                      style: t.textTheme.bodyMedium!.copyWith(
                        color: tinta,
                        fontWeight: esYo ? FontWeight.w600 : null,
                      ),
                    ),
                    if (esYo)
                      Text(tr('Tu cobro'),
                          style: t.textTheme.labelSmall!
                              .copyWith(color: context.col.secundario, fontWeight: FontWeight.w700)),
                  ],
                ),
                // Mi cifra va bajo el nombre (no le quita ancho): «Te llegan RD$X» y debajo de dónde sale.
                if (esYo && modoReal)
                  Text(
                    miNeto == null
                        ? '—'
                        : (cuentaMia != null ? tr('Cobras {dinero} · te llegan {dinero2}', {'dinero': san.dinero(real!.bruto), 'dinero2': san.dinero(miNeto)}) : tr('Te llegan {dinero}', {'dinero': san.dinero(miNeto)})),
                    style: _cifras(t.textTheme.bodyMedium!, peso: FontWeight.w600, color: tinta),
                  ),
                if (cuentaMia != null)
                  Text(cuentaMia, style: t.textTheme.labelMedium!.copyWith(color: context.col.tintaSuave)),
                if (esYo) _miTurno(context, x, real, mio, tinta),
                if (nota.isNotEmpty)
                  Text(
                    nota,
                    style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          if (!(esYo && modoReal)) ...<Widget>[
            const SizedBox(width: 8),
            Text(
              esYo
                  ? (miNeto == null ? '—' : san.dinero(miNeto))
                  : (modoReal ? dineroOGuion(real?.bruto, moneda: san.moneda) : san.dinero(san.cobroDeUnidades(x.numeros))),
              style: _cifras(t.textTheme.bodyMedium!, peso: FontWeight.w600, color: tinta),
            ),
          ],
        ],
      ),
    );
    // Mi fila se toca entera; quien organiza también puede abrir el cobro de otra persona.
    if (!esYo && !puedeOrganizar(san)) return filaVisible;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => mostrarDetalleCobro(
        context,
        ArgsDetalleCobro(
          san: san,
          indice: indice,
          fecha: fecha,
          cobrador: x.miembro,
          neto: esYo ? miNeto : (modoReal ? real?.neto : desgloseDeCobro(san, x.miembro, indice)?.neto),
          ganancia: modoReal ? (real?.ganancia ?? 0) : (desgloseDeCobro(san, x.miembro, indice)?.ganancia ?? 0),
          cuotaPropia: modoReal ? real?.cuotaPropia : desgloseDeCobro(san, x.miembro, indice)?.cuotaPropia,
          numeros: x.numeros,
          parteDeNumeros: mio != null && mio.cobraParte ? 'parte' : '',
        ),
      ),
      child: filaVisible,
    );
  }
}

// ---------- 2. Ahora ----------

class _PestanaMes extends StatefulWidget {
  const _PestanaMes({required this.san});

  final San san;

  @override
  State<_PestanaMes> createState() => _EstadoPestanaMes();
}

class _EstadoPestanaMes extends State<_PestanaMes> {
  bool _comoOrganizadora = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = widget.san;
    // Quien solo participa ve lo suyo: el plan completo y las cuentas de los demás son de quien organiza.
    final bool organiza = puedeOrganizar(san);
    final int prox = san.proximaFecha;
    final DateTime fecha = san.fechasCobro[prox];
    final List<Transferencia> plan = planDePagos(
      san: san,
      cobranEsaFecha: san.cobros[prox],
      todosVia: _comoOrganizadora ? PagoVia.organizadora : null,
    );
    // Lo que se recoge es la suma de las cuotas de todos. [pasan] es lo que pasa por la
    // organizadora hacia quien cobra por ella (no se suma dos veces); sale en la línea
    // «… pasan por ti para …» y en «Lo tuyo».
    final int recogen = san.participaciones
        .fold(0, (int a, Participacion p) => a + san.cuotaDe(p.miembro));
    final PagoVia? via = _comoOrganizadora ? PagoVia.organizadora : null;
    final List<Cobro> cobran = san.cobros[prox];
    final int pasan = pasaPorLaOrganizadora(san, plan, cobran, todosVia: via);
    final List<Miembro> porOrgLista = cobranPorLaOrganizadora(san, plan, todosVia: via);
    // Agrupado por quien recibe, de mayor a menor.
    final Map<Miembro, List<Transferencia>> grupos = <Miembro, List<Transferencia>>{};
    for (final Transferencia x in plan) {
      grupos.putIfAbsent(x.para, () => <Transferencia>[]).add(x);
    }
    int suma(List<Transferencia> l) => l.fold(0, (int a, Transferencia x) => a + x.monto);
    final List<Miembro> orden = grupos.keys.toList()
      ..sort((Miembro a, Miembro b) => suma(grupos[b]!).compareTo(suma(grupos[a]!)));
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            tr('¿Quién le paga a quién? · {fechaCorta} {year}', {'fechaCorta': fechaCorta(fecha), 'year': fecha.year}),
            style: t.textTheme.titleMedium,
          ),
        ),
        if (organiza)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Text(
              tr('Se recogen {dinero} · {plan} transferencias', {'dinero': san.dinero(recogen), 'plan': plan.length}),
              style: _cifras(t.textTheme.bodyLarge!),
            ),
          ),
        ),
        if (organiza && pasan > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
            child: Text(
              _lineaPasan(san, pasan, porOrgLista),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        if (organiza)
          Grupo(
            hijos: <Widget>[
              Fila(
                titulo: tr('¿Quién le paga a quién?'),
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/reparto', arguments: san.id),
              ),
            ],
          ),
        _grupoLoTuyo(context, san, plan, porOrgLista),
        if (organiza)
          Grupo(
            hijos: <Widget>[
              MergeSemantics(
                child: Fila(
                  titulo: tr('Ver como si pagaran a quien organiza'),
                  subtitulo: tr('Vista previa: todos pagan a {conPunto}', {'conPunto': conPunto(san.organizadora.corto)}),
                  fin: Switch(
                    value: _comoOrganizadora,
                    onChanged: (bool v) => setState(() => _comoOrganizadora = v),
                  ),
                ),
              ),
            ],
          ),
        if (organiza)
          for (final Miembro para in orden)
            _grupoPara(context, san, para, grupos[para]!, porOrgLista),
        if (estado.puedeConfirmar(san))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pushNamed('/validar', arguments: san),
              child: Text(tr('Confirmar los pagos que te llegan')),
            ),
          ),
        if (organiza)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: FilledButton(
            onPressed: () => avisar(
                context, tr('En la app real le llega a cada quien su monto y la cuenta')),
            child: Text(
              tr('Mandar a cada quien su parte por WhatsApp'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  /// «RD$54,000 pasan por ti para Junior M., que cobra a través de quien organiza.»
  String _lineaPasan(San san, int pasan, List<Miembro> quienes) {
    final String por = san.organizadora == yo ? tr('ti') : san.organizadora.corto;
    final String para = quienes.isEmpty
        ? tr('quien cobra por esa persona')
        : (quienes.length == 1
            ? quienes.first.corto
            : tr('{corto} y {v1} más', {'corto': quienes.first.corto, 'v1': quienes.length - 1}));
    final String cobra = quienes.length > 1 ? tr('que cobran') : tr('que cobra');
    return tr('{dinero} pasan por {por} para {para}, {cobra} a través de quien organiza.', {'dinero': san.dinero(pasan), 'por': por, 'para': para, 'cobra': cobra});
  }

  /// «Lo tuyo»: lo que recibe, lo que pasa y lo que paga quien usa la app en esta fecha.
  Widget _grupoLoTuyo(
      BuildContext context, San san, List<Transferencia> plan, List<Miembro> porOrgLista) {
    final List<Transferencia> recibe = plan.where((Transferencia x) => x.para == yo).toList();
    final List<Transferencia> paga = plan.where((Transferencia x) => x.de == yo).toList();
    final List<Widget> filas = <Widget>[];
    if (recibe.isNotEmpty) {
      final int n = <Miembro>{for (final Transferencia x in recibe) x.de}.length;
      filas.add(Fila(
        titulo: n == 1 ? tr('Recibes de 1 persona') : tr('Recibes de {n} personas', {'n': n}),
        fin: Text(san.dinero(recibe.fold(0, (int a, Transferencia x) => a + x.monto)),
            style: _cifras(Theme.of(context).textTheme.bodyLarge!)),
      ));
    }
    // Primero lo que pasa por ti, después lo que pagas.
    final List<Transferencia> ordenadas = <Transferencia>[
      ...paga.where((Transferencia x) => porOrgLista.contains(x.para)),
      ...paga.where((Transferencia x) => !porOrgLista.contains(x.para)),
    ];
    for (final Transferencia x in ordenadas) {
      final bool pasa = porOrgLista.contains(x.para);
      filas.add(Fila(
        titulo: pasa ? tr('Le pasas a {corto}', {'corto': x.para.corto}) : tr('Le pagas a {corto}', {'corto': x.para.corto}),
        subtitulo: pasa ? tr('Lo que recoges para {corto}', {'corto': x.para.corto}) : null,
        fin: Text(san.dinero(x.monto), style: _cifras(Theme.of(context).textTheme.bodyLarge!)),
      ));
    }
    if (filas.isEmpty) return const SizedBox.shrink();
    return Grupo(titulo: tr('Lo tuyo'), hijos: filas);
  }

  Widget _grupoPara(
      BuildContext context, San san, Miembro para, List<Transferencia> lista, List<Miembro> porOrgLista) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final int suma = lista.fold(0, (int a, Transferencia x) => a + x.monto);
    // Si recibe la organizadora y ella le paga a quien cobra por ella, se dice en el título.
    final List<Miembro> pasaA = para == san.organizadora && !_comoOrganizadora
        ? porOrgLista
        : <Miembro>[];
    final bool porOrg = !_comoOrganizadora &&
        san.recibeViaDe(para) == PagoVia.organizadora &&
        para != san.organizadora;
    return Grupo(
      titulo: pasaA.isEmpty
          ? tr('Para {corto} ({dinero})', {'corto': para.corto, 'dinero': san.dinero(suma)})
          : (para == yo
              ? tr('Para ti, que se lo pasas a {pasaA} ({dinero})', {'pasaA': pasaA.map((Miembro m) => m.corto).join(tr(' y ')), 'dinero': san.dinero(suma)})
              : tr('Para {corto}, que se lo pasa a {pasaA} ({dinero})', {'corto': para.corto, 'pasaA': pasaA.map((Miembro m) => m.corto).join(tr(' y ')), 'dinero': san.dinero(suma)})),
      hijos: <Widget>[
        if (porOrg)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text(
              tr('{corto} cobra a través de quien organiza: sus pagos pasan por {conPunto}', {'corto': para.corto, 'conPunto': conPunto(san.organizadora.corto)}),
              style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        for (final Transferencia x in lista)
          Fila(
            inicio: AvatarPersona(x.de, tam: 32),
            titulo: x.de.nombre,
            marca: x.de == yo ? tr('Tú') : null,
            fin: Text(san.dinero(x.monto), style: _cifras(t.textTheme.bodyLarge!)),
          ),
      ],
    );
  }
}

// ---------- 3. Miembros ----------

/// «cobra a través de quien organiza» en la lista de miembros. El «?» sale solo en la primera
/// fila que lo lleva, no en cada una.
Widget _notaViaConAyuda(ThemeData t, BuildContext context, {required bool primera}) {
  final Widget texto = Text(
    tr('cobra a través de quien organiza'),
    style: t.textTheme.labelMedium!
        .copyWith(color: context.col.sobrePrimarioClaro, fontWeight: FontWeight.w600),
  );
  if (!primera) return texto;
  return Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[texto, const BotonAyuda(Ayudas.cobraPorQuienOrganiza)],
  );
}

class _PestanaMiembros extends StatelessWidget {
  const _PestanaMiembros({required this.san, this.incrustada = false, this.conConteo = true, this.conAccesos = true});

  final San san;

  /// En computadora la lista va dentro de la página (no se desplaza sola), sin el conteo (va en el encabezado)
  /// ni los accesos del san (van debajo de «Atrasadas»).
  final bool incrustada;
  final bool conConteo;
  final bool conAccesos;

  /// Se vuelve a pintar cuando cambia el estado (un pago anotado, alguien que pasa a la app).
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: modoReal ? sanesReales : estado,
        builder: (BuildContext context, Widget? _) => _construir(context),
      );

  Widget _construir(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    // La fecha que sigue: en el modo real, la de la ronda (F3).
    final int prox = modoReal ? indiceDeLaProxima(san) : san.proximaFecha;
    final Set<Miembro> cobranAhora = <Miembro>{
      if (prox >= 0 && prox < san.cobros.length)
        for (final Cobro x in san.cobros[prox]) x.miembro,
    };
    // «Cobra el 24 dic» (antes «Cobra este mes»: la fecha que sigue no siempre es de este mes).
    final String cobraAhora = prox >= 0 && prox < san.fechasCobro.length
        ? tr('Cobra el {fechaSinDia}', {'fechaSinDia': fechaSinDia(san.fechasCobro[prox])})
        : tr('Cobra en la que sigue');
    final List<Participacion> gente = List<Participacion>.of(san.participaciones)
      ..sort((Participacion a, Participacion b) {
        final int n = b.numeros.compareTo(a.numeros);
        return n != 0 ? n : a.miembro.nombre.compareTo(b.miembro.nombre);
      });
    final bool organiza = puedeOrganizar(san);
    // Quien solo participa no ve quién ha pagado: eso es de quien organiza.
    String mes(int i, Participacion p) {
      // La persona sin la app: su etiqueta y quién anotó su pago (lo ve todo el san).
      final String? sinApp = etiquetaSinApp(san, p.miembro);
      if (sinApp != null) {
        final String? anoto = anotadoPorEnCurso(san, p.miembro);
        return <String>[
          sinApp,
          if (cobranAhora.contains(p.miembro)) cobraAhora,
          if (anoto != null) tr('Anotado por {anoto}', {'anoto': anoto}),
        ].join(' · ');
      }
      if (modoReal && sanesReales.esInvitado(san.id, p.miembro)) return tr('Falta que acepte');
      if (modoReal &&
          organiza &&
          sanesReales.estadoDe[san.id] == 'formando' &&
          p.miembro != yo &&
          sanesReales.entroConElEnlace(san.id, p.miembro)) {
        return tr('Entró con el enlace');
      }
      if (cobranAhora.contains(p.miembro)) return cobraAhora;
      // En el modo real no se inventa quién pagó: los pagos llegan en la próxima entrega.
      if (!organiza || modoReal) return '';
      // Muestra: de los que pagan, a uno de cada cinco todavía le falta.
      return i % 5 == 4 ? tr('Falta su pago') : tr('Ya pagó');
    }

    /// La fila de una persona. F20: a quien va sin la app, a la vista solo «Anotar que pagó» (si debe) y lo demás en
    /// su menú ⋮. F19: con algo debajo, el avatar va arriba, junto al nombre.
    Widget fila(int i) {
      final Participacion p = gente[i];
      final Miembro m = p.miembro;
      final String estadoMes = mes(i, p);
      final bool cobraYa = incrustada && estadoMes == cobraAhora;
      final bool sinAppMia = organiza && esSinApp(san, m);
      final List<String> marcas = <String>[if (m == yo) tr('Tú'), if (cobraYa) cobraAhora];
      final Widget? pie = sinAppMia
          ? accionesSinApp(context, san, m)
          : (modoReal
              ? (organiza && sanesReales.estadoDe[san.id] == 'formando' && sanesReales.esInvitado(san.id, m)
                  ? Wrap(
                      spacing: 4,
                      children: <Widget>[
                        TextButton(
                          onPressed: () => quitarInvitacionReal(context, san, m),
                          child: Text(tr('Quitar la invitación')),
                        ),
                        TextButton(
                          onPressed: () => cambiarSinApp(context, san, m, true),
                          child: Text(tr('La llevo yo')),
                        ),
                        botonCorregirNombre(context, san, m),
                      ],
                    )
                  : null)
              : (m == yo && contextoDeSan(san) != null
                  ? (modoReal ? _BotonDividirReal(san: san) : BotonDividir(contexto: contextoDeSan(san)))
                  : (organiza && san.recibeViaDe(m) == PagoVia.organizadora && m != san.organizadora
                      ? _notaViaConAyuda(
                          t,
                          context,
                          primera: i ==
                              gente.indexWhere((Participacion g) =>
                                  san.recibeViaDe(g.miembro) == PagoVia.organizadora && g.miembro != san.organizadora),
                        )
                      : null)));
      return Fila(
        inicio: AvatarPersona(m),
        titulo: m.nombre,
        // En computadora «Cobra el …» va junto al nombre (como «Tú») y no al final de la línea.
        marca: marcas.isEmpty ? null : marcas.join(' · '),
        alinearArriba: pie != null,
        // Quien organiza toca a alguien que ya entró (san en formación): hoja con «Quitar del san».
        alTocar: modoReal &&
                organiza &&
                sanesReales.estadoDe[san.id] == 'formando' &&
                m != yo &&
                !sanesReales.esInvitado(san.id, m) &&
                etiquetaSinApp(san, m) == null
            ? () => hojaQuitarDelSanReal(context, san, m, _numerosYCuota(san, p))
            : null,
        // «Sacar del san» no va a la vista en cada renglón: queda en un menú ⋮ y pide confirmar. A quien va sin la
        // app, su menú ⋮ lleva lo suyo (avisarle, pasarla a la app, corregir el nombre).
        fin: sinAppMia
            ? menuSinApp(context, san, m)
            : (modoReal &&
                    organiza &&
                    sanesReales.estadoDe[san.id] == 'activo' &&
                    m != yo &&
                    !sanesReales.esInvitado(san.id, m)
                ? PopupMenuButton<String>(
                    tooltip: tr('Más opciones de {corto}', {'corto': m.corto}),
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (String _) => sacarDelSanReal(context, san, m),
                    itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(value: 'sacar', child: Text(tr('Sacar del san'))),
                    ],
                  )
                : null),
        subtitulo: cobraYa
            ? _numerosYCuota(san, p)
            : '${_numerosYCuota(san, p)}${estadoMes.isEmpty ? '' : ' · $estadoMes'}',
        pie: pie,
      );
    }

    // F42: «Los números los asignó quien organiza» sobra donde cada quien lleva un turno o el san se pasó a MiSan.
    final bool notaDeNumeros = san.asignaNumeros == AsignaNumeros.organizadora &&
        !(modoReal && (esSanClasico(san) || san.migracion != null));
    return ListView(
      shrinkWrap: incrustada,
      physics: incrustada ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        // Conectado, tras un sorteo del servidor: «Se sorteó en la app.» con «Cómo se comprueba».
        if (modoReal && san.orden == OrdenSan.sorteo && (san.clave ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(tr('Se sorteó en la app.'), style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                TextButton(
                  onPressed: () => comprobarSorteoDeSanReal(context, san.id),
                  child: Text(tr('¿Cómo se comprueba?')),
                ),
              ],
            ),
          )
        else if (notaDeNumeros)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              tr('Los números los asignó quien organiza.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        if (conConteo)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            _textoParticipantes(san),
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        if ((modoReal ? lineaTuComisionReal(san) : san.lineaTuGanancia) != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text((modoReal ? lineaTuComisionReal(san) : san.lineaTuGanancia)!,
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
          ),
        Grupo(
          sangria: 60,
          // En computadora la lista usa todo el ancho de su columna (la línea de cada persona cabe en un renglón).
          margen: incrustada ? const EdgeInsets.only(top: 12) : const EdgeInsets.fromLTRB(16, 16, 16, 0),
          hijos: <Widget>[
            for (int i = 0; i < gente.length; i++) fila(i),
          ],
        ),
        if (conAccesos) ..._accesosDelSan(san),
      ],
    );
  }
}

/// «8 participantes · 10 números» (o, si faltan personas para el cupo, «2 de 3 participantes»). F14: en un san
/// clásico (un turno cada quien), solo «6 participantes».
String _textoParticipantes(San san) =>
    modoReal && san.numeros > san.totalNumeros && sanesReales.estadoDe[san.id] == 'formando'
        // Faltan personas para el cupo del servidor: «2 de 3 participantes» / «2 de 3 números».
        ? (san.porNumeros
            ? tr('{contar} · {cantidadSola} de {cantidadTexto}', {'contar': contar(san.participaciones.length, tr('participante'), tr('participantes')), 'cantidadSola': cantidadSola(san.totalNumeros, san.escala), 'cantidadTexto': cantidadTexto(san.numeros, san.escala)})
            : tr('{participaciones} de {cantidadSola} participantes', {'participaciones': san.participaciones.length, 'cantidadSola': cantidadSola(san.numeros, san.escala)}))
        : (modoReal && esSanClasico(san)
            ? contar(san.participaciones.length, tr('participante'), tr('participantes'))
            : '${contar(san.participaciones.length, tr('participante'), tr('participantes'))} · ${cantidadTexto(san.totalNumeros, san.escala)}');

/// Los accesos del san: «Sorteo de las fechas» y «Cómo cobras en este san». En teléfono van al final de Miembros;
/// en computadora, debajo de «Atrasadas».
List<Widget> _accesosDelSan(San san) => <Widget>[
      if (_clavePara(san) != null) _filaSorteo(san),
      if (puedeOrganizar(san))
        Grupo(
          titulo: tr('¿Cómo cobras en este san?'),
          hijos: <Widget>[
            Fila(
              inicio: const CuadritoIcono(IconoMiSan.cuenta),
              titulo: tr('Organizas tú: cobras directo'),
              subtitulo: tr('Cada persona te transfiere su parte a tu cuenta.'),
            ),
          ],
        ),
    ];

/// La clave del sorteo en corto: los primeros 8 caracteres en grupos de cuatro («7e1d 3bb7…»); la entera se ve en
/// «Cómo se comprueba». Una clave corta (de la maqueta) se deja como está.
String claveCorta(String clave) {
  if (clave.length <= 16) return clave;
  return '${clave.substring(0, 4)} ${clave.substring(4, 8)}…';
}

/// La clave del sorteo de las fechas de [san], si se sorteó en la app (la de /armar o la del reparto).
String? _clavePara(San san) {
  final String? c = estado.sorteoDe(san.id)?.clave ?? san.clave;
  return san.orden == OrdenSan.sorteo && c != null && c.isNotEmpty ? c : null;
}

/// «Sorteo de las fechas»: quien está en el san ve la clave y puede repetir el sorteo, no cambia nada.
Widget _filaSorteo(San san) {
  final SorteoGuardado? g = estado.sorteoDe(san.id);
  final String clave = _clavePara(san)!;
  return Grupo(
    hijos: <Widget>[
      Builder(
        builder: (BuildContext context) => Fila(
          inicio: const CuadritoIcono(IconoMiSan.sorteo),
          titulo: tr('Sorteo de las fechas'),
          subtitulo: tr('Clave {claveCorta} · cualquiera puede comprobarlo', {'claveCorta': claveCorta(clave)}),
          flecha: true,
          alTocar: () => modoReal
              ? comprobarSorteoDeSanReal(context, san.id)
              : mostrarComoSeComprueba(
            context,
            clave: clave,
            cifras: g != null && g.clave == clave
                ? cifrasDelSorteo(g.antes.personasPorSortear, g.antes.personasConTurnoPedido)
                : cifrasDelSorteo(san.participaciones.length, 0),
            repetir: g == null || g.clave != clave
                ? null
                : () {
                    final List<List<Cobro>> cobros = san.cobros;
                    final Map<String, int?> actual = <String, int?>{
                      for (int f = 0; f < cobros.length; f++)
                        for (final Cobro c in cobros[f]) c.miembro.nombre: f,
                    };
                    return repetirSorteo(g.antes, clave, actual);
                  },
          ),
        ),
      ),
    ],
  );
}

/// «Dividir mi número» en mi fila de Miembros (modo real): solo donde el servidor lo permite.
class _BotonDividirReal extends StatelessWidget {
  const _BotonDividirReal({required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[divisionesReales, sanesReales]),
      builder: (BuildContext context, Widget? _) {
        if (!ofreceDividirReal(san)) return const SizedBox.shrink();
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => dividirMiNumeroReal(context, san),
            child: Text(etiquetaDeDividirReal(san)),
          ),
        );
      },
    );
  }
}

/// «2 números · RD$2,000 por fecha». En el modo real la cifra es la del servidor (`estado_cuotas`, que a
/// quien solo participa le deja ver lo suyo): si no la da, se dice solo «2 números», sin guion.
String _numerosYCuota(San san, Participacion p) {
  final String n = _numerosTexto(p.numeros, san.escala);
  if (!modoReal) return tr('{n} · {dinero} por fecha', {'n': n, 'dinero': san.dinero(san.cuotaDe(p.miembro))});
  final int? c = cuotaPorFechaReal(san, p.miembro);
  return c == null ? n : tr('{n} · {dinero} por fecha', {'n': n, 'dinero': san.dinero(c)});
}
