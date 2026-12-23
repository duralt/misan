import 'package:flutter/material.dart';

import '../idioma.dart';
import 'sin_app.dart' show cobraPorTexto, etiquetaSinApp;

import '../widgets/boton_volver.dart';
import '../widgets/cargando.dart';
import '../acciones.dart';
import '../ayudas.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/estado.dart';
import '../widgets/desglose.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/menu_san.dart';
import '../widgets/avatar.dart';
import '../widgets/ayuda.dart';
import '../widgets/fila_miembro.dart';
import '../widgets/monto.dart';
import '../widgets/selector_secciones.dart';
import '../widgets/ronda.dart';
import 'cambio.dart';
import 'estado_cuenta.dart';
import 'hoja_recordar.dart';
import 'miembro.dart';
import 'pagos.dart';
import 'reglas.dart';
import 'salida.dart' show BandaSalida;
import 'solo_organiza.dart';

class PantallaSan extends StatefulWidget {
  const PantallaSan({
    super.key,
    required this.id,
    this.pestana = 0,
    this.abrirCambio = false,
  });

  final String id;
  final int pestana;
  final bool abrirCambio;

  @override
  State<PantallaSan> createState() => _EstadoPantallaSan();
}

class _EstadoPantallaSan extends State<PantallaSan> {
  late int _vista;
  int _filtro = 0;
  bool _abierto = false;

  San get _san => sanPorId(widget.id)!;

  @override
  void initState() {
    super.initState();
    _vista = widget.pestana.clamp(0, 2).toInt();
    if (widget.abrirCambio) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) mostrarCambio(context, san: _san);
      });
    }
  }

  // ---------- acciones ----------

  void _verHistorial(Miembro m) {
    Navigator.of(context).pushNamed(
      '/miembro',
      arguments: ArgumentosMiembro(sanId: widget.id, miembro: m),
    );
  }

  void _recordar(Miembro m) {
    if (m.aceptoWhatsApp) {
      avisar(context, tr('Le recordamos a {corto} por WhatsApp', {'corto': m.corto}));
    } else {
      invitar(context, m);
    }
  }

  // ---------- piezas ----------

  Widget? _barraInferior(San san) {
    final bool admin = puedeOrganizar(san);
    if (_vista == 2) return null;
    if (admin) {
      final int n = estado.debenDe(san);
      return BarraInferior(hijos: <Widget>[
        Expanded(
          child: FilledButton(
            onPressed: n == 0 ? null : () => mostrarHojaRecordar(context, san),
            child: Text(
              n == 0 ? tr('Nadie debe') : (n == 1 ? tr('Recordar a 1 persona') : tr('Recordar a los {n}', {'n': n})),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        // El «?» de «Recordar» va junto al botón de abajo, no dentro de cada fila.
        const BotonAyuda(Ayudas.recordar),
      ]);
    }
    final ThemeData t = Theme.of(context);
    final String quien = familiar.turnoProximo.miembro.corto;
    if (estado.pagoFamiliar != PagoFamiliar.pendiente) {
      final String texto = estado.pagoFamiliar == PagoFamiliar.enviado
          ? tr('Tu cuota está enviada; falta que {quien} confirme', {'quien': quien})
          : tr('Tu cuota de esta semana está confirmada');
      return BarraInferior(hijos: <Widget>[
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              texto,
              textAlign: TextAlign.center,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      ]);
    }
    return BarraInferior(hijos: <Widget>[
      Expanded(
        child: FilledButton(
          onPressed: () => irAPagar(context),
          child: Text(tr('Ya pagué mi cuota'), textAlign: TextAlign.center),
        ),
      ),
    ]);
  }

  // ---------- Turnos ----------

  Widget _filaTurno(San san, Turno t) {
    final ColorScheme c = Theme.of(context).colorScheme;
    final TextTheme tt = Theme.of(context).textTheme;
    final bool pasado = t.numero < san.proximo;
    final bool proximo = t.numero == san.proximo;
    final bool soyYo = t.numero == san.tuNumero;
    Widget? fin;
    if (pasado) {
      fin = Text(tr('Recibió'), style: tt.bodyMedium!.copyWith(color: c.onSurfaceVariant));
    } else if (proximo) {
      fin = const EstadoTexto.proximo();
    }
    return Fila(
      inicio: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 56,
            child: Text(
              t.fecha,
              style: tt.bodyMedium!.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          SizedBox(
            width: 24,
            child: Text(
              '${t.numero}',
              textAlign: TextAlign.right,
              style: tt.bodyMedium!
                  .copyWith(fontWeight: FontWeight.w600, color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
      titulo: t.miembro.nombre,
      marca: soyYo ? tr('Tú') : null,
      subtitulo: proximo
          ? (soyYo && desgloseTuyo(san) != null
              ? tr('te llegan {dinero}', {'dinero': san.dinero(desgloseTuyo(san)!.neto)})
              : tr('recibe {dinero}', {'dinero': san.dinero(san.entrega)}))
          : null,
      fin: fin,
    );
  }

  Widget _separadorHoy() {
    final ColorScheme c = Theme.of(context).colorScheme;
    return SeparadorGrupo(
      child: Container(
      color: c.surfaceContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: <Widget>[
          Text(
            tr('Hoy, {fechaCorta}', {'fechaCorta': fechaCorta(hoy)}),
            style: Theme.of(context)
                .textTheme
                .labelMedium!
                .copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: c.outline, height: 1)),
        ],
      ),
      ),
    );
  }

  /// «Al día · 9 de 10». Con atrasados, una línea con el ícono del chip «Atrasado» que abre
  /// Cuotas con el filtro «Deben».
  Widget _filaAlDia(San san, int atrasados) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final List<Miembro> quienes = <Miembro>[
      for (final CuotaMiembro q in estado.cuotasDe(san))
        if (puedeOrganizar(san) &&
            (q.estado == EstadoCuota.atrasado || q.estado == EstadoCuota.noLlego))
          q.miembro,
    ];
    final Widget? pie = quienes.isEmpty
        ? null
        : Row(
            children: <Widget>[
              Icon(Icons.error_outline_rounded, size: 16, color: k.error),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  quienes.length == 1
                      ? tr('{corto} está atrasado', {'corto': quienes.first.corto})
                      : tr('{corto} y {v1} más están atrasados', {'corto': quienes.first.corto, 'v1': quienes.length - 1}),
                  style: t.textTheme.bodyMedium!.copyWith(color: k.error),
                ),
              ),
            ],
          );
    return Fila(
      titulo: tr('Al día'),
      fin: Text(
        tr('{v1} de {numeros}', {'v1': san.numeros - atrasados, 'numeros': san.numeros}),
        style: t.textTheme.bodyLarge,
      ),
      pie: pie,
      alTocar: pie == null
          ? null
          : () => setState(() {
                _vista = 1;
                _filtro = 0;
              }),
    );
  }

  Widget _vistaTurnos(San san) {
    final List<Turno> turnos = estado.turnosDe(san);
    final List<Turno> pasados = turnos.where((Turno t) => t.numero < san.proximo).toList();
    final List<Turno> siguen = turnos.where((Turno t) => t.numero >= san.proximo).toList();
    final ColorScheme c = Theme.of(context).colorScheme;
    final int atrasados = estado.atrasadosDe(san);

    final List<Widget> orden = <Widget>[];
    if (pasados.isNotEmpty) {
      orden.add(Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Fila(
            titulo: tr('Turnos 1 a {pasados} · ya recibieron', {'pasados': pasados.length}),
            fin: Icon(
              _abierto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              color: c.onSurfaceVariant,
            ),
            alTocar: () => setState(() => _abierto = !_abierto),
          ),
          if (_abierto)
            for (final Turno t in pasados) ...<Widget>[
              const Divider(indent: 16, endIndent: 0),
              _filaTurno(san, t),
            ],
        ],
      ));
    }
    orden.add(_separadorHoy());
    for (final Turno t in siguen) {
      orden.add(_filaTurno(san, t));
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Ronda(san: san),
        ),
        Grupo(
          hijos: <Widget>[
            Fila(titulo: tr('Cada turno recibe'), fin: MontoRD(san.entrega, moneda: san.moneda, tam: 17)),
            _filaAlDia(san, atrasados),
          ],
        ),
        if (desgloseTuyo(san) != null && san.tuNumero >= san.proximo)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  tr('De ahí, quien cobra no paga su propia cuota: le llegan {dinero}.', {'dinero': san.dinero(desgloseTuyo(san)!.neto)}),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                DesgloseCobroTarjeta(desgloseTuyo(san)!),
              ],
            ),
          ),
        Grupo(
          titulo: tr('Orden de cobro'),
          accion: TextButton(
            onPressed: puedeOrganizar(san)
                ? () => mostrarCambio(context, san: san)
                : () => pedirCambioDeTurno(context),
            child: Text(puedeOrganizar(san) ? tr('Cambiar turnos') : tr('Pedir cambio')),
          ),
          hijos: <Widget>[
            ...orden,
            SeparadorGrupo(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Divider(indent: 72, endIndent: 0),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.sorteo),
                    titulo: san.orden == OrdenSan.sorteo
                        ? tr('Orden por sorteo en la app')
                        : tr('Orden por papelitos'),
                    subtitulo: san.orden == OrdenSan.sorteo
                        ? tr('{ordenFecha} · cualquiera puede comprobarlo', {'ordenFecha': san.ordenFecha})
                        : tr('{ordenFecha} · los sacó {ordenPor}', {'ordenFecha': san.ordenFecha, 'ordenPor': san.ordenPor}),
                    flecha: true,
                    alTocar: () => mostrarOrden(context, san),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- Cuotas ----------

  List<Widget> _filaCuota(CuotaMiembro q) {
    final Miembro m = q.miembro;
    final EstadoCuota e = q.estado;
    if (e == EstadoCuota.confirmado || e == EstadoCuota.propia) {
      return <Widget>[
        Fila(
          inicio: AvatarPersona(m),
          titulo: m.nombre,
          subtitulo: q.detalle,
          fin: EstadoTexto.cuota(e),
        ),
      ];
    }
    if (e == EstadoCuota.porConfirmar) {
      return <Widget>[
        Fila(
          inicio: AvatarPersona(m),
          titulo: m.nombre,
          subtitulo: q.detalle,
          pie: const EstadoTexto.cuota(EstadoCuota.porConfirmar),
          // Solo quien recibe el turno puede revisar y confirmar.
          fin: estado.puedeConfirmar(_san)
              ? TextButton(
                  onPressed: () => Navigator.of(context).pushNamed('/validar'),
                  child: Text(tr('Revisar')),
                )
              : null,
        ),
      ];
    }
    if (e == EstadoCuota.noLlego) {
      return <Widget>[
        Fila(
          inicio: AvatarPersona(m),
          titulo: m.nombre,
          subtitulo: q.detalle,
          pie: const EstadoTexto.cuota(EstadoCuota.noLlego),
        ),
      ];
    }
    if (!m.aceptoWhatsApp) {
      return <Widget>[
        Fila(
          inicio: AvatarPersona(m),
          titulo: m.nombre,
          subtitulo: tr('{detalle} · Sin WhatsApp', {'detalle': q.detalle}),
          pie: EstadoTexto.cuota(e),
          fin: TextButton(
            onPressed: () => invitar(context, m),
            child: Text(tr('Invitar')),
          ),
        ),
      ];
    }
    return <Widget>[
      Fila(
        inicio: AvatarPersona(m),
        titulo: m.nombre,
        subtitulo: q.detalle,
        pie: EstadoTexto.cuota(e),
        fin: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextButton(
              onPressed: () => _recordar(m),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(48, 48),
              ),
              child: Text(tr('Recordar')),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              tooltip: tr('Más acciones'),
              onSelected: (String v) {
                if (v == 'historial') {
                  _verHistorial(m);
                } else {
                  _recordar(m);
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(value: 'historial', child: Text(tr('Ver historial'))),
                PopupMenuItem<String>(value: 'whatsapp', child: Text(tr('Recordar por WhatsApp'))),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  Widget _vacio(String titulo, [String? detalle]) {
    final ThemeData t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: <Widget>[
            Text(titulo, textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
            if (detalle != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                detalle,
                textAlign: TextAlign.center,
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tramo(Color color, {Color? borde}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child: Container(
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: borde == null ? null : Border.all(color: borde, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _vistaCuotasAdmin(San san) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    // Quien cobra no se paga a sí misma: su fila (sea quien sea, no solo la tuya) no cuenta ni sale.
    final List<CuotaMiembro> todas = <CuotaMiembro>[
      for (final CuotaMiembro q in estado.cuotasDe(san))
        if (q.estado != EstadoCuota.propia) q,
    ];
    List<CuotaMiembro> de(bool Function(EstadoCuota e) f) =>
        todas.where((CuotaMiembro q) => f(q.estado)).toList();
    final List<CuotaMiembro> atrasadas =
        de((EstadoCuota e) => e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);
    final List<CuotaMiembro> pendientes = de((EstadoCuota e) => e == EstadoCuota.pendiente);
    final List<CuotaMiembro> porConfirmar = de((EstadoCuota e) => e == EstadoCuota.porConfirmar);
    final List<CuotaMiembro> confirmadas = de((EstadoCuota e) => e == EstadoCuota.confirmado);
    final int deben = atrasadas.length + pendientes.length;
    // Una sola base, la misma de Confirmar pagos e Inicio: lo que le llega a quien cobra, sin su
    // propia cuota (que no se paga a sí misma): el renglón de quien cobra no cuenta ni sale.
    final CuentaDeFecha cuenta = cuentaDeFecha(san, todas);
    final int nConfirmados = confirmadas.length;
    final int nPorConfirmar = porConfirmar.length;
    final int cobrado = cuenta.confirmado;
    final int total = cuenta.total;
    final int nOtros = cuenta.pagos;
    final int falta = deben;
    final bool yoRecibo = san.turnoProximo.miembro == yo;

    List<CuotaMiembro> visibles;
    if (_filtro == 0) {
      visibles = <CuotaMiembro>[...atrasadas, ...pendientes];
    } else if (_filtro == 1) {
      visibles = porConfirmar;
    } else if (_filtro == 2) {
      visibles = confirmadas;
    } else {
      visibles = <CuotaMiembro>[
        ...atrasadas,
        ...pendientes,
        ...porConfirmar,
        ...confirmadas,
      ];
    }

    final ColoresMiSan k = context.col;
    // La barra: confirmados, por confirmar, atrasados (relleno y borde de error) y pendientes.
    final List<Widget> tramos = <Widget>[
      for (int i = 0; i < nConfirmados; i++) _tramo(c.secondary),
      for (int i = 0; i < nPorConfirmar; i++) _tramo(k.acento),
      for (int i = 0; i < atrasadas.length; i++)
        _tramo(k.errorFondo, borde: k.error),
      for (int i = 0; i < pendientes.length; i++) _tramo(c.outlineVariant),
    ];

    final List<Widget> filas = <Widget>[];
    for (final CuotaMiembro q in visibles) {
      filas.addAll(_filaCuota(q));
    }

    final Widget lista;
    if (visibles.isEmpty && _filtro == 0) {
      lista = _vacio(
        tr('Nadie debe la cuota del {fechaCuota}.', {'fechaCuota': san.fechaCuota}),
        yoRecibo && desgloseTuyo(san) != null
            // «ganancia» quedó aquí de antes: el texto no se cambia en 0.45.0 (comillas dobles: pendiente de decidir si pasa a «comisión»).
            ? tr('Te llegan {dinero} el {fecha} (tu turno de {dinero2} menos tu cuota{v1}).', {'dinero': san.dinero(desgloseTuyo(san)!.neto), 'fecha': san.turnoProximo.fecha, 'dinero2': san.dinero(san.entrega), 'v1': san.gananciaPct > 0 ? tr(" y la ganancia de quien organiza") : ''})
            : tr('{corto} recibe {dinero} el {fecha}.', {'corto': san.turnoProximo.miembro.corto, 'dinero': san.dinero(san.entrega), 'fecha': san.turnoProximo.fecha}),
      );
    } else if (visibles.isEmpty && _filtro == 1) {
      lista = _vacio(tr('No hay pagos por confirmar.'), tr('Cuando alguien envíe su cuota, aparece aquí.'));
    } else if (visibles.isEmpty) {
      lista = _vacio(tr('Todavía no hay pagos confirmados de la cuota del {fechaCuota}.', {'fechaCuota': san.fechaCuota}));
    } else {
      lista = Grupo(hijos: filas);
    }

    final String quienRecibe =
        yoRecibo ? tr('la recibes tú') : tr('la recibe {corto}', {'corto': san.turnoProximo.miembro.corto});
    final String encabezado = tr('Cuota del {fechaCuota} · {quienRecibe}', {'fechaCuota': san.fechaCuota, 'quienRecibe': quienRecibe});
    final StringBuffer linea = StringBuffer(tr('{nConfirmados} de {nOtros} confirmados', {'nConfirmados': nConfirmados, 'nOtros': nOtros}));
    if (nPorConfirmar > 0) linea.write(tr(' · {nPorConfirmar} por confirmar', {'nPorConfirmar': nPorConfirmar}));
    if (falta > 0) {
      linea.write(tr(' · faltan {falta}', {'falta': falta}));
      if (atrasadas.isNotEmpty) {
        linea.write(
            ' (${atrasadas.length} ${atrasadas.length == 1 ? tr('atrasada') : tr('atrasadas')})');
      }
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      encabezado,
                      style: t.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pushNamed('/recordatorios/${san.id}'),
                    child: Text(tr('Recordatorios')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  MontoRD(cobrado, moneda: san.moneda, tam: 28),
                  Flexible(
                    child: Text(
                      tr(' confirmados de {dinero}', {'dinero': san.dinero(total)}),
                      style: t.textTheme.bodyLarge!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // La barra no se lee: la leyenda de abajo ya dice todo, una sola vez.
              ExcludeSemantics(child: Row(children: tramos)),
              const SizedBox(height: 8),
              Text(linea.toString(), style: t.textTheme.bodyMedium),
              if (san.lineaTuGanancia != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(san.lineaTuGanancia!, style: t.textTheme.bodyMedium),
              ],
              if (yoRecibo && desgloseTuyo(san) != null) ...<Widget>[
                const SizedBox(height: 12),
                DesgloseCobroTarjeta(desgloseTuyo(san)!),
              ],
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                children: <Widget>[
                  FilterChip(
                    label: Text(tr('Deben {deben}', {'deben': deben})),
                    selected: _filtro == 0,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 0),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(tr('Por confirmar {nPorConfirmar}', {'nPorConfirmar': nPorConfirmar})),
                    selected: _filtro == 1,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 1),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(tr('Confirmados {nConfirmados}', {'nConfirmados': nConfirmados})),
                    selected: _filtro == 2,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 2),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(tr('Todos {nOtros}', {'nOtros': nOtros})),
                    selected: _filtro == 3,
                    showCheckmark: false,
                    onSelected: (bool _) => setState(() => _filtro = 3),
                  ),
                ],
                ),
              ),
            ],
          ),
        ),
        lista,
      ],
    );
  }

  Widget _vistaCuotasParticipas() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        Grupo(titulo: tr('Tus cuotas'), hijos: filasCuotasFamiliar(conSan: false)),
      ],
    );
  }

  // ---------- Miembros ----------

  Widget _vistaMiembros(San san) {
    final List<Turno> turnos = estado.turnosDe(san);
    final List<Miembro> sinWhatsApp = turnos
        .map((Turno t) => t.miembro)
        .where((Miembro m) => !m.aceptoWhatsApp)
        .toList();
    final bool admin = puedeOrganizar(san);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (admin && sinWhatsApp.isNotEmpty)
          Grupo(
            sangria: 72,
            hijos: <Widget>[
              for (final Miembro m in sinWhatsApp)
                Fila(
                  inicio: const CuadritoIcono(IconoMiSan.recordatorio),
                  titulo: tr('{corto} no ha aceptado WhatsApp', {'corto': m.corto}),
                  subtitulo: tr('No le llegan los recordatorios'),
                  fin: TextButton(
                    onPressed: () => invitar(context, m),
                    child: Text(tr('Invitar')),
                  ),
                ),
            ],
          ),
        Grupo(
          hijos: <Widget>[
            for (final Turno t in turnos)
              FilaMiembro(
                miembro: t.miembro,
                subtitulo: (admin
                        ? tr('Turno {numero} · {fecha} · cobra en {banco}', {'numero': t.numero, 'fecha': t.fecha, 'banco': t.miembro.cuenta.banco})
                        : tr('Turno {numero} · cobra el {fecha}', {'numero': t.numero, 'fecha': t.fecha})) +
                    (esSinApp(san, t.miembro)
                        ? ' · ${etiquetaSinApp(san, t.miembro)} · ${cobraPorTexto(san)}'
                        : ''),
                alTocar: () => _verHistorial(t.miembro),
              ),
          ],
        ),
      ],
    );
  }

  // ---------- pantalla ----------

  @override
  Widget build(BuildContext context) {
    if (sanPorId(widget.id) == null) return const PantallaSanNoExiste();
    final San san = _san;
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool admin = puedeOrganizar(san);

    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final Widget cuerpo;
        if (_vista == 0) {
          cuerpo = _vistaTurnos(san);
        } else if (_vista == 1) {
          // La estructura vigente del san (con las salidas ya hechas), leída otra vez en cada cambio.
          cuerpo = admin ? _vistaCuotasAdmin(_san) : _vistaCuotasParticipas();
        } else {
          cuerpo = _vistaMiembros(san);
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(san.nombre),
            leading: BotonVolver('/sanes'),
            actions: <Widget>[
              BotonAyuda(
                Ayudas.comoFunciona,
                etiqueta: tr('¿Cómo funciona este san?'),
                alTocar: () => mostrarReglas(context, san),
              ),
              MenuSan(san: san),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      san.resumen,
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                    Text(
                      admin ? tr('Lo administras tú') : tr('Lo administra {administradora}', {'administradora': san.administradora}),
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              BandaSalida(san: san),
              SelectorSecciones(
                etiquetas: <String>[tr('Turnos'), tr('Cuotas'), tr('Miembros')],
                actual: _vista,
                alElegir: (int v) {
                  ocultarAviso();
                  setState(() => _vista = v);
                },
              ),
              Expanded(child: cuerpo),
            ],
          ),
          bottomNavigationBar: _barraInferior(_san),
        );
      },
    );
  }
}
