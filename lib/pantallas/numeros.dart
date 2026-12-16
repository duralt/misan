import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../ayudas.dart';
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
import 'real/whatsapp_bloque.dart' show LineaWaDelSan;
import 'real/cambios_real.dart';
import '../real/cambios_reales.dart' show cambiosReales;
import '../real/divisiones_reales.dart' show divisionesReales;
import 'real/division_real.dart' show TarjetaDivisiones, dividirMiNumeroReal, etiquetaDeDividirReal, ofreceDividirReal;
import '../real/personas_san.dart';
import 'real/pagos_real.dart' show CuotasDeFechaReal, LineaLoQueTeLlega, fechaIdReal, lineaTuComisionReal, cuotaRealDe, cuotaPorFechaReal, rdReal;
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

/// El san «por números» (San de Contabilidad): resumen, selector y tres secciones: Cobros,
/// Este mes y Miembros.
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
            etiquetas: const <String>['Cobros', 'Este mes', 'Miembros'],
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

  /// Lo de arriba del san (precio y fechas, personas, WhatsApp, invitaciones, la ronda y la salida). Lo usan el
  /// teléfono y la computadora.
  List<Widget> _cabecera(BuildContext context, San san) {
    final ThemeData t = Theme.of(context);
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(
          // En el modo real no se enseña una cuenta de la app («cada número cobra»).
          san.aMedida
              ? '${rd(san.valorNumero)} el número · ${textoFechasAMedida(san.fechasCobro.length)}'
              : '${san.porNumeros ? '${rd(san.valorNumero)} el número' : '${rd(san.valorNumero)} por persona'} · ${modoReal ? frecuenciaTextoDeFechas(san.calendario!, san.fechasCobro) : san.calendario!.frecuenciaTexto} · ${contar(modoReal && san.numerosPorFecha > 0 ? san.numeros ~/ san.numerosPorFecha : san.nFechas, san.porNumeros ? 'fecha' : 'turno', san.porNumeros ? 'fechas' : 'turnos')}'
          '${modoReal ? '' : ' · cada número cobra ${rd(san.cobroPorNumero)}'}',
          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ),
      if (modoReal && textoPersonasDelSan(san) != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text(textoPersonasDelSan(san)!,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
      if (modoReal && puedeOrganizar(san)) LineaWaDelSan(key: ValueKey<String>('wa-${san.id}'), sanId: san.id),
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
                titulo: 'Invitaciones · $sinAceptar sin aceptar',
                flecha: true,
                alTocar: () => Navigator.of(context).pushNamed('/invitaciones/${san.id}'),
              ),
            ],
          );
        }),
      // La firma «la ronda» arriba del san: un puesto por fecha, el próximo en coral y «Tú» marcado.
      if (modoReal && san.fechasCobro.isNotEmpty && san.cobros.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Ronda.deFechas(san: san),
        ),
      BandaSalida(san: san),
    ];
  }

  /// Un san por dentro en computadora: arriba el nombre y lo del san; debajo, lado a lado, Cobros / Este mes y
  /// Miembros. Las mismas secciones del teléfono (cada una se desplaza por su cuenta).
  Widget _escritorio(BuildContext context, San san) {
    final ColoresMiSan k = context.col;
    final int izquierda = _vista == 1 ? 1 : 0;
    final Widget cuerpoIzq = izquierda == 1
        ? (modoReal ? CuotasDeFechaReal(san: san) : _PestanaMes(san: san))
        : _PestanaCobros(san: san);
    return Scaffold(
      appBar: AppBar(
        actions: <Widget>[MenuSan(san: san)],
        leading: const BotonVolver('/sanes'),
      ),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints cs) {
          final double lado = math.max(20, (cs.maxWidth - anchoMaximoTrabajo) / 2);
          // Cada columna mide al menos lo de un teléfono (360): ahí ya se probó que nada se desborda.
          final double derecha = ((cs.maxWidth - 2 * lado) * 0.4).clamp(360, 440).toDouble();
          return Padding(
            padding: EdgeInsets.fromLTRB(lado, 0, lado, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Lo de arriba no se come la pantalla: si es mucho, se desplaza.
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: cs.maxHeight * 0.42),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Semantics(
                            header: true,
                            child: Text(san.nombre, style: estiloTitulo(40, altura: 1.15, color: k.tinta)),
                          ),
                        ),
                        ..._cabecera(context, san),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            SelectorSecciones(
                              etiquetas: const <String>['Cobros', 'Este mes'],
                              actual: izquierda,
                              alElegir: (int v) => setState(() => _vista = v),
                            ),
                            Expanded(child: cuerpoIzq),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: derecha,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                              child: Semantics(
                                header: true,
                                child: Text('Miembros', style: estiloTitulo(24, color: k.tinta)),
                              ),
                            ),
                            Expanded(child: _PestanaMiembros(san: san)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: modoReal ? barraDeSanReal(san) : null,
    );
  }
}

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
    final int prox = san.proximaFecha;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[estado, sinTerminar]),
      builder: (BuildContext context, Widget? _) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          if (modoReal) TarjetaCambiosDeTurno(san: san),
          if (modoReal) TarjetaDivisiones(san: san),
          if (fechas.isEmpty)
            Grupo(hijos: <Widget>[
              Fila(
                inicio: const CuadritoIcono(IconoMiSan.programado),
                titulo: 'Todavía no hay fechas',
                subtitulo: modoReal
                    ? (puedeOrganizar(san)
                        ? (san.seRifa
                            ? 'Invita a la gente con «Invitar». Cada fecha se rifa entre los que faltan.'
                            : 'Toca «Agregar personas» para poner la gente y las fechas.')
                        : 'Quien organiza pone la gente y las fechas.')
                    : 'Las fechas y quién cobra en cada una se ponen al armar el san.',
              ),
            ]),
          for (int i = 0; i < fechas.length && i < cobros.length; i++)
            _FilaFecha(san: san, indice: i, fecha: fechas[i], cobran: cobros[i], proxima: i == prox),
        ],
      ),
    );
  }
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
    // La etiqueta sale de lo confirmado, no solo de la fecha, también en fechas pasadas: las
    // anteriores a la próxima ya vienen confirmadas en los datos de la maqueta; de la próxima
    // en adelante, si la fecha ya pasó según el reloj de la app, solo está confirmada si todo lo
    // que te llega lo está.
    final AvanceDeCobro? avance = proxima && !modoReal ? estado.avanceDe(san) : null;
    final DateTime hoy = sinTerminar.hoy;
    final bool paso = !hoy.isBefore(DateTime(fecha.year, fecha.month, fecha.day));
    final bool yoCobro = cobran.any((Cobro x) => x.miembro == yo);
    final String etiqueta;
    final List<bool>? entregadas = san.entregadas;
    // F43: en una fecha que ya pasó, quien organiza ve si se cobró del todo o cuántas cuotas faltan.
    int? faltanPagar;
    if (modoReal && paso && puedeOrganizar(san)) {
      final String? fechaId = fechaIdReal(san.id, indice);
      final List<CuotaReal> deEsta = fechaId == null
          ? const <CuotaReal>[]
          : <CuotaReal>[for (final CuotaReal q in sanesReales.libro.cuotas) if (q.fechaId == fechaId) q];
      if (deEsta.isNotEmpty) faltanPagar = deEsta.where((CuotaReal q) => !q.alDia).length;
    }
    if (modoReal) {
      // Modo real: solo lo que dice el servidor (los pagos llegan en la próxima entrega).
      etiqueta = entregadas != null && indice < entregadas.length && entregadas[indice]
          ? 'Entregada'
          : (faltanPagar != null
              ? (faltanPagar == 0 ? 'Cobrada y confirmada' : 'Faltan $faltanPagar por pagar')
              : (proxima ? 'Próxima' : ''));
    } else if (indice < san.proximaFecha) {
      etiqueta = 'Cobrada y confirmada';
    } else if (!paso) {
      etiqueta = proxima ? 'Próxima' : '';
    } else if (proxima) {
      etiqueta = avance == null
          ? 'Cobrada'
          : (avance.completo ? 'Cobrada y confirmada' : 'Cobrada · falta confirmar');
    } else {
      // Fechas que el reloj de la app ya pasó y de las que todavía no hay nada confirmado.
      etiqueta = yoCobro ? 'Cobrada · falta confirmar' : 'Cobrada';
    }
    final bool cobrada = etiqueta == 'Cobrada y confirmada';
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
          border: proxima ? Border.all(color: context.col.primario, width: 1.5) : null,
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
                    Text(
                      etiqueta,
                      style: t.textTheme.labelMedium!.copyWith(
                        color: faltanPagar != null && faltanPagar > 0
                            ? context.col.error
                            : (proxima ? c.onSurface : c.onSurfaceVariant),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            if (cobran.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text('Sin turno todavía', style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
              ),
            for (final Cobro x in cobran) _lineaCobro(context, x),
            if (avance != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                    pasan > 0
                        ? 'Por ti pasan ${rd(pasan)}\nConfirmados ${rd(avance.confirmado)} · faltan ${rd(pasan > avance.confirmado ? pasan - avance.confirmado : 0)}'
                        : avance.texto,
                    style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
              ),
            // Donde cobro yo solo, el total repite un monto que confunde: no se enseña.
            if (cobran.isNotEmpty && !(cobran.length == 1 && yoCobro))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(cobran.length > 1 ? 'Turno completo de la fecha' : 'Total', style: t.textTheme.bodyMedium)),
                  Text(rdReal(total), style: _cifras(t.textTheme.bodyMedium!, peso: FontWeight.w600)),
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
          ? '(${cantidadSola(mio.cobraUnidades, mio.escala)} de tus ${cantidadSola(mio.totalUnidades, mio.escala)} números)'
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
    final String quien = org == null ? 'quien organiza' : sanesReales.libro.nombreDe(org);
    return switch (e) {
      EstadoComision.pendiente || EstadoComision.noLlego => montoPegado('Le debes ${rd(ganancia)} de comisión a $quien'),
      EstadoComision.enviada => 'Comisión enviada: falta que $quien confirme',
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
        : textoPersonasQuePagaron(fecha: fecha, hoy: hoy, filas: filas);
    final AvanceDeMiCobro av = neto == null
        ? (principal: null, faltan: null, porConfirmar: null, barra: null)
        : textosAvanceMiCobro(fecha: fecha, hoy: hoy, neto: neto, recibido: recibido, porConfirmar: porConfirmar);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(porPersonas ?? (filas != null && filas.isNotEmpty ? null : av.principal) ?? textoMiTurno(fecha: fecha, hoy: hoy, parte: parte),
            style: tt.labelMedium!.copyWith(color: texto)),
        if (lineaComision != null) Text(lineaComision, style: tt.labelMedium!.copyWith(color: texto)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text('Ver el detalle ›',
              style: tt.labelMedium!.copyWith(color: context.col.secundario, fontWeight: FontWeight.w600)),
        ),
        if (modoReal) EnlaceCambiarMiTurno(san: san, indice: indice),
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
      if (partes > 1) 'cobra en $partes fechas',
      if (esSinApp(san, x.miembro))
        'Sin la app · ${cobraPorTexto(san)}'
      else if (san.recibeViaDe(x.miembro) == PagoVia.organizadora &&
          x.miembro != san.organizadora)
        'cobra a través de quien organiza',
    ];
    final String nota = notas.join(' · ');
    // Mi cobro no lleva fondo de color (parecía un error): fondo normal, etiqueta «Tu cobro» y tinta normal.
    final Color tinta = c.onSurface;
    final int? miNeto = esYo ? (modoReal ? real?.neto : mio?.neto) : null;
    // F42: en mi renglón la cifra dice «Te llegan» y debajo, en tinta suave, de dónde sale (solo si las cuentas cuadran).
    final String? cuentaMia = esYo && modoReal && real != null && real.bruto > 0 && real.cuotaPropia > 0 &&
            real.bruto - real.cuotaPropia - real.ganancia == real.neto
        ? 'Tu cuota de ${rd(real.cuotaPropia)} de ese día se descuenta${real.ganancia > 0 ? ' (y la comisión de ${rd(real.ganancia)})' : ''}: no la mandas.'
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
                      Text('Tu cobro',
                          style: t.textTheme.labelSmall!
                              .copyWith(color: context.col.secundario, fontWeight: FontWeight.w700)),
                  ],
                ),
                // Mi cifra va bajo el nombre (no le quita ancho): «Te llegan RD$X» y debajo de dónde sale.
                if (esYo && modoReal)
                  Text(
                    miNeto == null
                        ? '—'
                        : (cuentaMia != null ? 'Cobras ${rd(real!.bruto)} · te llegan ${rd(miNeto)}' : 'Te llegan ${rd(miNeto)}'),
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
                  ? (miNeto == null ? '—' : rd(miNeto))
                  : (modoReal ? rdReal(real?.bruto) : rd(san.cobroDeUnidades(x.numeros))),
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

// ---------- 2. Este mes ----------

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
            'Quién le paga a quién · ${fechaCorta(fecha)} ${fecha.year}',
            style: t.textTheme.titleMedium,
          ),
        ),
        if (organiza)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Text(
              'Se recogen ${rd(recogen)} · ${plan.length} transferencias',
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
        _grupoLoTuyo(context, san, plan, porOrgLista),
        if (organiza)
          Grupo(
            hijos: <Widget>[
              MergeSemantics(
                child: Fila(
                  titulo: 'Ver como si pagaran a quien organiza',
                  subtitulo: 'Vista previa: todos pagan a ${conPunto(san.organizadora.corto)}',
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
              child: const Text('Confirmar los pagos que te llegan'),
            ),
          ),
        if (organiza)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: FilledButton(
            onPressed: () => avisar(
                context, 'En la app real le llega a cada quien su monto y la cuenta'),
            child: const Text(
              'Mandar a cada quien su parte por WhatsApp',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  /// «RD$54,000 pasan por ti para Junior M., que cobra a través de quien organiza.»
  String _lineaPasan(San san, int pasan, List<Miembro> quienes) {
    final String por = san.organizadora == yo ? 'ti' : san.organizadora.corto;
    final String para = quienes.isEmpty
        ? 'quien cobra por esa persona'
        : (quienes.length == 1
            ? quienes.first.corto
            : '${quienes.first.corto} y ${quienes.length - 1} más');
    final String cobra = quienes.length > 1 ? 'que cobran' : 'que cobra';
    return '${rd(pasan)} pasan por $por para $para, $cobra a través de quien organiza.';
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
        titulo: n == 1 ? 'Recibes de 1 persona' : 'Recibes de $n personas',
        fin: Text(rd(recibe.fold(0, (int a, Transferencia x) => a + x.monto)),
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
        titulo: pasa ? 'Le pasas a ${x.para.corto}' : 'Le pagas a ${x.para.corto}',
        subtitulo: pasa ? 'Lo que recoges para ${x.para.corto}' : null,
        fin: Text(rd(x.monto), style: _cifras(Theme.of(context).textTheme.bodyLarge!)),
      ));
    }
    if (filas.isEmpty) return const SizedBox.shrink();
    return Grupo(titulo: 'Lo tuyo', hijos: filas);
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
          ? 'Para ${para.corto} (${rd(suma)})'
          : (para == yo
              ? 'Para ti, que se lo pasas a ${pasaA.map((Miembro m) => m.corto).join(' y ')} (${rd(suma)})'
              : 'Para ${para.corto}, que se lo pasa a ${pasaA.map((Miembro m) => m.corto).join(' y ')} (${rd(suma)})'),
      hijos: <Widget>[
        if (porOrg)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text(
              '${para.corto} cobra a través de quien organiza: sus pagos pasan por ${conPunto(san.organizadora.corto)}',
              style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        for (final Transferencia x in lista)
          Fila(
            inicio: AvatarPersona(x.de, tam: 32),
            titulo: x.de.nombre,
            marca: x.de == yo ? 'Tú' : null,
            fin: Text(rd(x.monto), style: _cifras(t.textTheme.bodyLarge!)),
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
    'cobra a través de quien organiza',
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
  const _PestanaMiembros({required this.san});

  final San san;

  /// Se vuelve a pintar cuando cambia el estado (un pago anotado, alguien que pasa a la app).
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: modoReal ? sanesReales : estado,
        builder: (BuildContext context, Widget? _) => _construir(context),
      );

  Widget _construir(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final int prox = san.proximaFecha;
    final Set<Miembro> cobranAhora = <Miembro>{
      if (prox < san.cobros.length)
        for (final Cobro x in san.cobros[prox]) x.miembro,
    };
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
          if (cobranAhora.contains(p.miembro)) 'Cobra este mes',
          if (anoto != null) 'Anotado por $anoto',
        ].join(' · ');
      }
      if (modoReal && sanesReales.esInvitado(san.id, p.miembro)) return 'Falta que acepte';
      if (modoReal &&
          organiza &&
          sanesReales.estadoDe[san.id] == 'formando' &&
          p.miembro != yo &&
          sanesReales.entroConElEnlace(san.id, p.miembro)) {
        return 'Entró con el enlace';
      }
      if (cobranAhora.contains(p.miembro)) return 'Cobra este mes';
      // En el modo real no se inventa quién pagó: los pagos llegan en la próxima entrega.
      if (!organiza || modoReal) return '';
      // Muestra: de los que pagan, a uno de cada cinco todavía le falta.
      return i % 5 == 4 ? 'Falta su pago' : 'Ya pagó';
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        // Conectado, tras un sorteo del servidor: «Se sorteó en la app.» con «Cómo se comprueba».
        if (modoReal && san.orden == OrdenSan.sorteo && (san.clave ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('Se sorteó en la app.', style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                TextButton(
                  onPressed: () => comprobarSorteoDeSanReal(context, san.id),
                  child: const Text('Cómo se comprueba'),
                ),
              ],
            ),
          )
        else if (san.asignaNumeros == AsignaNumeros.organizadora)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'Los números los asignó quien organiza.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            modoReal && san.numeros > san.totalNumeros && sanesReales.estadoDe[san.id] == 'formando'
                // Faltan personas para el cupo del servidor: «2 de 3 participantes» / «2 de 3 números».
                ? (san.porNumeros
                    ? '${contar(san.participaciones.length, 'participante', 'participantes')} · ${cantidadSola(san.totalNumeros, san.escala)} de ${cantidadTexto(san.numeros, san.escala)}'
                    : '${san.participaciones.length} de ${cantidadSola(san.numeros, san.escala)} participantes')
                : '${contar(san.participaciones.length, 'participante', 'participantes')} · ${cantidadTexto(san.totalNumeros, san.escala)}',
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
          hijos: <Widget>[
            for (int i = 0; i < gente.length; i++)
              Fila(
                inicio: AvatarPersona(gente[i].miembro),
                titulo: gente[i].miembro.nombre,
                marca: gente[i].miembro == yo ? 'Tú' : null,
                // Quien organiza toca a alguien que ya entró (san en formación): hoja con «Quitar del san».
                alTocar: modoReal &&
                        organiza &&
                        sanesReales.estadoDe[san.id] == 'formando' &&
                        gente[i].miembro != yo &&
                        !sanesReales.esInvitado(san.id, gente[i].miembro) &&
                        etiquetaSinApp(san, gente[i].miembro) == null
                    ? () => hojaQuitarDelSanReal(
                          context,
                          san,
                          gente[i].miembro,
                          _numerosYCuota(san, gente[i]),
                        )
                    : null,
                // «Sacar del san» no va a la vista en cada renglón: queda en un menú ⋮ y pide confirmar.
                fin: modoReal &&
                        organiza &&
                        sanesReales.estadoDe[san.id] == 'activo' &&
                        gente[i].miembro != yo &&
                        !sanesReales.esInvitado(san.id, gente[i].miembro) &&
                        accionesSinApp(context, san, gente[i].miembro) == null
                    ? PopupMenuButton<String>(
                        tooltip: 'Más opciones de ${gente[i].miembro.corto}',
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (String _) => sacarDelSanReal(context, san, gente[i].miembro),
                        itemBuilder: (BuildContext _) => const <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(value: 'sacar', child: Text('Sacar del san')),
                        ],
                      )
                    : null,
                subtitulo:
                    '${_numerosYCuota(san, gente[i])}${mes(i, gente[i]).isEmpty ? '' : ' · ${mes(i, gente[i])}'}',
                pie: accionesSinApp(context, san, gente[i].miembro) ??
                    (modoReal
                    ? (organiza &&
                            sanesReales.estadoDe[san.id] == 'formando' &&
                            sanesReales.esInvitado(san.id, gente[i].miembro)
                        ? Wrap(
                            spacing: 4,
                            children: <Widget>[
                              TextButton(
                                onPressed: () => quitarInvitacionReal(context, san, gente[i].miembro),
                                child: const Text('Quitar la invitación'),
                              ),
                              TextButton(
                                onPressed: () => cambiarSinApp(context, san, gente[i].miembro, true),
                                child: const Text('La llevo yo'),
                              ),
                              botonCorregirNombre(context, san, gente[i].miembro),
                            ],
                          )
                        : null)
                    : gente[i].miembro == yo && contextoDeSan(san) != null
                    ? (modoReal ? _BotonDividirReal(san: san) : BotonDividir(contexto: contextoDeSan(san)))
                    : (organiza &&
                            san.recibeViaDe(gente[i].miembro) == PagoVia.organizadora &&
                            gente[i].miembro != san.organizadora
                        ? _notaViaConAyuda(
                            t,
                            context,
                            primera: i ==
                                gente.indexWhere((Participacion g) =>
                                    san.recibeViaDe(g.miembro) == PagoVia.organizadora &&
                                    g.miembro != san.organizadora),
                          )
                        : null)),
              ),
          ],
        ),
        if (_clavePara(san) != null) _filaSorteo(san),
        if (organiza)
        Grupo(
          titulo: 'Cómo cobras en este san',
          hijos: <Widget>[
            Fila(
              inicio: const CuadritoIcono(IconoMiSan.cuenta),
              titulo: 'Organizas tú: cobras directo',
              subtitulo: 'Cada persona te transfiere su parte a tu cuenta.',
            ),
          ],
        ),
      ],
    );
  }
}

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
          titulo: 'Sorteo de las fechas',
          subtitulo: 'Clave ${claveCorta(clave)} · cualquiera puede comprobarlo',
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
  if (!modoReal) return '$n · ${rd(san.cuotaDe(p.miembro))} por fecha';
  final int? c = cuotaPorFechaReal(san, p.miembro);
  return c == null ? n : '$n · ${rd(c)} por fecha';
}
