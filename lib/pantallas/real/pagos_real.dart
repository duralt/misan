import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../archivos/archivos.dart' show ArchivoElegido, abrirEnlace;
import '../../datos.dart';
import '../../real/pagos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../cuenta.dart';
import 'salida_real.dart' show CuentaParaDevolver, filasDeSalidasReal;

/// Qué cuota se paga: el san y la fecha (por su id en el servidor).
class ArgumentosPagarReal {
  const ArgumentosPagarReal(this.sanId, this.fechaId);

  final String sanId;
  final String fechaId;
}

String _fecha(DateTime d) => '${fechaCorta(d)} ${d.year}';

bool _anda(String sanId) => sanesReales.estadoDe[sanId] == 'activo';

/// «Te toca» y Pagos: lo que me toca pagar, lo que me toca confirmar y las ganancias por pasar.
/// Todo con las cifras del servidor.
List<Widget> filasDePagosReal(BuildContext context, {bool resumen = false}) {
  final LibroReal l = sanesReales.libro;
  final DateTime h = hoy;
  final List<CuotaReal> pagar = l.misPorPagar(_anda);
  final List<PagoReal> confirmar = l.porConfirmar();
  final List<Widget> filas = <Widget>[...filasDeSalidasReal(context)];
  // «La cubro yo»: quien organiza cubrió mi cuota; ahora le pago a esa persona.
  for (final CubiertaReal u in l.misCubiertasAbiertas()) {
    final PagoReal? ya = l.devolucionDe(u);
    if (ya != null && ya.estado == 'confirmado') continue;
    final String quien = l.nombreDe(u.cubre);
    final DateTime? dia = l.diaDeFecha(u.fechaId);
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.cuota),
      titulo: '$quien cubrió tu cuota del ${dia == null ? '' : fechaCorta(dia).substring(4)}. Págale a $quien.',
      subtitulo: ya == null ? '${sanPorId(u.sanId)?.nombre ?? ''} · ${rd(u.monto)}' : textoEstadoPago(ya.estado),
      pie: resumen || (ya != null && ya.estado == 'enviado') ? null : _BotonDevolver(cubierta: u),
      flecha: resumen,
      alTocar: resumen ? () => Navigator.of(context).pushNamed('/pagos') : null,
    ));
  }
  if (resumen) {
    if (pagar.isNotEmpty) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuota),
        titulo: pagar.length == 1 ? '1 cuota por pagar' : '${pagar.length} cuotas por pagar',
        subtitulo: pagar.any((CuotaReal c) => c.fecha.isBefore(h)) ? 'Tienes cuotas vencidas' : null,
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/pagos'),
      ));
    }
    if (confirmar.isNotEmpty) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.comprobante),
        titulo: confirmar.length == 1 ? '1 pago por confirmar' : '${confirmar.length} pagos por confirmar',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/validar'),
      ));
    }
    return filas;
  }
  for (final CuotaReal c in pagar) {
    final San? s = sanPorId(c.sanId);
    final bool vencida = c.fecha.isBefore(h);
    final List<String> linea = <String>[
      'Cuota del ${_fecha(c.fecha)}: ${rd(c.debe)}',
      if (c.enviado > 0) 'enviado ${rd(c.enviado)}',
      if (c.confirmado > 0) 'confirmado ${rd(c.confirmado)}',
    ];
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.cuota),
      titulo: s?.nombre ?? '',
      tituloFuerte: true,
      marca: vencida ? 'Vencida' : null,
      subtitulo: linea.join(' · '),
      flecha: true,
      alTocar: () => Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosPagarReal(c.sanId, c.fechaId)),
    ));
  }
  if (confirmar.isNotEmpty) {
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.comprobante),
      titulo: confirmar.length == 1 ? '1 pago por confirmar' : '${confirmar.length} pagos por confirmar',
      subtitulo: 'Revisa si te llegó el dinero.',
      flecha: true,
      alTocar: () => Navigator.of(context).pushNamed('/validar'),
    ));
  }
  // La ganancia de quien organiza: la pasa quien cobra directo, en su fecha (ya llegada).
  final Set<String> mias = l.misFilas;
  for (final CuotaReal c in l.cuotas) {
    if (!mias.contains(c.miembroId) || c.ganancia <= 0 || c.fecha.isAfter(h) || !_anda(c.sanId)) continue;
    final String? org = l.filaOrganiza(c.sanId);
    if (org == null) continue;
    final PagoReal? ya = l.miPago(c.fechaId, c.miembroId, org, tipo: 'ganancia');
    if (ya != null && ya.estado == 'confirmado') continue;
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.cuenta),
      titulo: 'Ganancia de quien organiza: ${rd(c.ganancia)}',
      subtitulo: ya == null
          ? '${sanPorId(c.sanId)?.nombre ?? ''} · tu cobro del ${_fecha(c.fecha)}'
          : textoEstadoPago(ya.estado),
      pie: ya != null && ya.estado == 'enviado' ? null : _BotonGanancia(fechaId: c.fechaId),
    ));
  }
  return filas;
}

class _BotonGanancia extends StatefulWidget {
  const _BotonGanancia({required this.fechaId});

  final String fechaId;

  @override
  State<_BotonGanancia> createState() => _EstadoBotonGanancia();
}

class _EstadoBotonGanancia extends State<_BotonGanancia> {
  bool _ocupado = false;

  Future<void> _enviar() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await enviarGananciaReal(widget.fechaId, null);
      if (mounted) avisar(context, 'Le avisamos a quien organiza');
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          onPressed: _ocupado ? null : _enviar,
          child: const Text('Ya se la pasé'),
        ),
      );
}

/// Pagar una cuota en la versión conectada: cuánto debes (del servidor), a quién, su cuenta,
/// el comprobante y «Ya pagué» (`enviar_pago`). Una cuota atrasada se paga en SU fecha.
class PantallaPagarReal extends StatefulWidget {
  const PantallaPagarReal({super.key, required this.args});

  final ArgumentosPagarReal args;

  @override
  State<PantallaPagarReal> createState() => _EstadoPagarReal();
}

class _EstadoPagarReal extends State<PantallaPagarReal> {
  final Map<String, TextEditingController> _montos = <String, TextEditingController>{};
  final Map<String, Uint8List> _comprobantes = <String, Uint8List>{};
  final Map<String, Map<String, Object?>> _cuentas = <String, Map<String, Object?>>{};
  String? _ocupadoCon;
  String? _error;

  /// Lo que me toca pagar en la fecha según el servidor (`mis_pagos_de_fecha`); nulo mientras no
  /// llega o si el servidor todavía no lo da (entonces se pinta como antes).
  List<MiPagoDeFecha>? _filas;

  @override
  void initState() {
    super.initState();
    cargarSiFalta(this);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leerFilas());
  }

  Future<void> _leerFilas() async {
    try {
      final List<MiPagoDeFecha>? f = await misPagosDeFechaReal(widget.args.fechaId);
      if (!mounted) return;
      setState(() {
        _filas = f;
        // El monto de cada tarjeta es el del servidor.
        for (final MiPagoDeFecha x in f ?? const <MiPagoDeFecha>[]) {
          _montos.putIfAbsent(x.para, () => TextEditingController(text: x.monto > 0 ? '${x.monto}' : ''));
        }
      });
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    }
  }

  @override
  void dispose() {
    for (final TextEditingController c in _montos.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _monto(String para, int sugerido) =>
      _montos.putIfAbsent(para, () => TextEditingController(text: sugerido > 0 ? '$sugerido' : ''));

  Future<void> _verCuenta(String para) async {
    try {
      final Map<String, Object?> c = await cuentaParaPagar(widget.args.fechaId, para);
      if (mounted) setState(() => _cuentas[para] = c);
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _adjuntar(String para) async {
    final ArchivoElegido? a = await elegirComprobanteReal();
    if (a == null || !mounted) return;
    setState(() => _comprobantes[para] = a.bytes);
  }

  Future<void> _pagar(String para) async {
    if (_ocupadoCon != null) return;
    final int? monto = montoEnPesos(_montos[para]?.text ?? '');
    if (monto == null) {
      setState(() => _error = textoMontoEntero);
      return;
    }
    setState(() {
      _ocupadoCon = para;
      _error = null;
    });
    try {
      await enviarPagoReal(widget.args.fechaId, para, monto, _comprobantes[para]);
      if (!mounted) return;
      _comprobantes.remove(para);
      avisar(context, 'Enviado. Falta que lo confirme ${sanesReales.libro.nombreDe(para)}.');
      if (_filas != null) await _leerFilas();
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupadoCon = null);
    }
  }

  Widget _cuenta(ThemeData t, Map<String, Object?> c) {
    final List<String> l = <String>[
      '${c['banco'] ?? ''} · ${c['tipo'] ?? ''}',
      'Cuenta ${c['numero'] ?? ''}',
      'A nombre de ${c['titular'] ?? ''}',
      if ((c['documento'] ?? '') != '') 'Documento ${c['documento']}',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(l.join('\n'), style: t.textTheme.bodyMedium),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final LibroReal l = sanesReales.libro;
        final San? san = sanPorId(widget.args.sanId);
        final String? yo = l.miFila(widget.args.sanId);
        final CuotaReal? c = yo == null ? null : l.cuota(widget.args.fechaId, yo);
        final List<String> aQuien = l.aQuienPagar(widget.args.fechaId, yo);
        final List<Widget> hijos = <Widget>[];
        final Widget? espera = esperaDeCarga();
        if (espera != null) {
          hijos.add(espera);
        } else if (san == null || c == null || yo == null) {
          hijos.add(Text('No encontramos esa cuota.', style: t.textTheme.bodyLarge));
        } else {
          hijos.addAll(<Widget>[
            Text('${san.nombre} · ${_fecha(c.fecha)}',
                style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text('Te toca pagar ${rd(c.debe)}', style: t.textTheme.headlineSmall),
            if (c.enviado > 0 || c.confirmado > 0)
              Text(
                <String>[
                  if (c.confirmado > 0) 'Confirmado ${rd(c.confirmado)}',
                  if (c.enviado > 0) 'Enviado ${rd(c.enviado)}',
                ].join(' · '),
                style: t.textTheme.bodyMedium,
              ),
            if (c.debeAQuienCubrio > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Quien organiza cubrió esta cuota: págale a quien organiza.',
                    style: t.textTheme.bodyMedium),
              ),
            if (_error != null) ErrorConIcono(_error!),
            if (c.alDia)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Esta cuota está al día.', style: t.textTheme.bodyLarge),
              )
            else if (_filas != null)
              for (final MiPagoDeFecha x in _filas!) _bloqueDelServidor(t, x)
            else
              for (final String para in aQuien) _bloquePara(t, c, yo, para, aQuien.length == 1),
          ]);
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Pagar mi cuota'), leading: BotonVolver('/pagos')),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: hijos),
        );
      },
    );
  }

  /// Una tarjeta por cada pago que da el servidor, con SU monto y su estado.
  Widget _bloqueDelServidor(ThemeData t, MiPagoDeFecha x) {
    final String? cubre = x.cubiertaPor;
    final bool esperando = x.estado == 'enviado';
    final bool listo = x.estado == 'confirmado';
    final bool otraVez = x.estado == 'no_llego' || x.estado == 'rechazado';
    final String? linea = cubre != null
        ? '$cubre cubrió esta cuota: págale a $cubre.'
        : listo
            ? '${rd(x.monto)} · Confirmado'
            : esperando
                ? '${rd(x.monto)} · Enviado · falta que ${x.nombre} confirme'
                : otraVez
                    ? '${rd(x.monto)} · ${textoEstadoPago(x.estado)}'
                    : rd(x.monto);
    final Map<String, Object?>? cuenta = _cuentas[x.para];
    final bool tieneComprobante = _comprobantes.containsKey(x.para);
    return Grupo(margen: const EdgeInsets.only(top: 16), hijos: <Widget>[
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.persona),
        titulo: 'Para ${x.nombre}',
        subtitulo: linea,
        pie: cubre != null || listo || esperando
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (cuenta != null)
                    _cuenta(t, cuenta)
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: () => _verCuenta(x.para), child: const Text('Ver su cuenta')),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _monto(x.para, x.monto),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Cuánto mandaste (RD\$)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _adjuntar(x.para),
                        icon: Icon(tieneComprobante ? Icons.check_rounded : Icons.photo_outlined),
                        label: Text(tieneComprobante ? 'Comprobante listo' : 'Adjuntar comprobante'),
                      ),
                      FilledButton(
                        onPressed: _ocupadoCon != null ? null : () => _pagar(x.para),
                        child: Text(otraVez ? 'Enviar otra vez' : 'Ya pagué'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    ]);
  }

  Widget _bloquePara(ThemeData t, CuotaReal c, String yo, String para, bool unico) {
    final LibroReal l = sanesReales.libro;
    final PagoReal? ya = l.miPago(c.fechaId, yo, para);
    final bool confirmado = ya?.estado == 'confirmado';
    // Con el pago enviado (o pendiente) no se vuelve a mandar: falta que quien recibe lo confirme.
    final bool esperando = ya != null && (ya.estado == 'enviado' || ya.estado == 'pendiente');
    final Map<String, Object?>? cuenta = _cuentas[para];
    final bool tieneComprobante = _comprobantes.containsKey(para);
    return Grupo(margen: const EdgeInsets.only(top: 16), hijos: <Widget>[
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.persona),
        titulo: 'Para ${l.nombreDe(para)}',
        subtitulo: ya == null
            ? null
            : esperando
                ? '${rd(ya.monto)} · Enviado · falta que ${l.nombreDe(para)} confirme'
                : '${rd(ya.monto)} · ${textoEstadoPago(ya.estado)}',
        pie: confirmado || esperando
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (cuenta != null)
                    _cuenta(t, cuenta)
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: () => _verCuenta(para), child: const Text('Ver su cuenta')),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _monto(para, unico ? c.porMandar : 0),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Cuánto mandaste (RD\$)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _adjuntar(para),
                        icon: Icon(tieneComprobante ? Icons.check_rounded : Icons.photo_outlined),
                        label: Text(tieneComprobante ? 'Comprobante listo' : 'Adjuntar comprobante'),
                      ),
                      FilledButton(
                        onPressed: _ocupadoCon != null ? null : () => _pagar(para),
                        child: Text(ya == null ? 'Ya pagué' : 'Enviar otra vez'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    ]);
  }
}

/// «Confirmar pagos» en la versión conectada: quien recibe ve lo que le enviaron, abre el
/// comprobante y dice «Me llegó» o «No llegó» (`revisar_pago`).
class PantallaConfirmarReal extends StatefulWidget {
  const PantallaConfirmarReal({super.key});

  @override
  State<PantallaConfirmarReal> createState() => _EstadoConfirmarReal();
}

class _EstadoConfirmarReal extends State<PantallaConfirmarReal> {
  String? _ocupadoCon;

  @override
  void initState() {
    super.initState();
    cargarSiFalta(this);
  }


  Future<void> _revisar(PagoReal p, bool llego) async {
    if (_ocupadoCon != null) return;
    setState(() => _ocupadoCon = p.id);
    try {
      await revisarPagoReal(p, llego);
      if (mounted) avisar(context, llego ? 'Confirmado' : 'Le avisamos que no te llegó');
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupadoCon = null);
    }
  }

  Future<void> _verComprobante(String ruta) async {
    try {
      abrirEnlace(await enlaceDeComprobante(ruta));
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final LibroReal l = sanesReales.libro;
        final List<PagoReal> lista = l.porConfirmar();
        final Widget? espera = esperaDeCarga();
        return Scaffold(
          appBar: AppBar(title: const Text('Confirmar pagos'), leading: BotonVolver('/pagos')),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              if (espera != null)
                espera
              else if (lista.isEmpty)
                Grupo(hijos: const <Widget>[
                  Fila(titulo: 'No tienes pagos por confirmar', subtitulo: 'Cuando alguien te pague, sale aquí.'),
                ])
              else
                for (final PagoReal p in lista)
                  Grupo(hijos: <Widget>[
                    Fila(
                      titulo: '${l.nombreDe(p.de)} · ${rd(p.monto)}',
                      tituloFuerte: true,
                      subtitulo: <String>[
                        sanPorId(l.sanDeFecha(p.fechaId) ?? '')?.nombre ?? '',
                        if (l.diaDeFecha(p.fechaId) != null) 'cuota del ${_fecha(l.diaDeFecha(p.fechaId)!)}',
                        if (p.tipo == 'ganancia') 'ganancia',
                        if (p.tipo == 'devolucion') 'devolución',
                      ].where((String x) => x.isNotEmpty).join(' · '),
                      pie: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          if (p.comprobante != null)
                            TextButton(onPressed: () => _verComprobante(p.comprobante!), child: const Text('Ver comprobante')),
                          FilledButton.tonal(
                            onPressed: _ocupadoCon != null ? null : () => _revisar(p, true),
                            child: const Text('Me llegó'),
                          ),
                          TextButton(
                            onPressed: _ocupadoCon != null ? null : () => _revisar(p, false),
                            child: const Text('No llegó'),
                          ),
                        ],
                      ),
                    ),
                  ]),
            ],
          ),
        );
      },
    );
  }
}

/// Mi cuenta de cobro en la versión conectada: la MISMA pantalla de la maqueta, con lo que
/// trae el servidor y guardando allá.
class PantallaCuentaReal extends StatefulWidget {
  const PantallaCuentaReal({super.key});

  @override
  State<PantallaCuentaReal> createState() => _EstadoCuentaReal();
}

class _EstadoCuentaReal extends State<PantallaCuentaReal> {
  bool _cargando = true;
  String? _error;
  CuentaCobro? _cuenta;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final Map<String, Object?>? f = await miCuentaReal();
      if (!mounted) return;
      final String doc = '${f?['documento'] ?? ''}';
      final bool cedula = RegExp(r'^[0-9]{11}$').hasMatch(doc) || doc.isEmpty;
      setState(() {
        _cuenta = CuentaCobro(
          banco: '${f?['banco'] ?? ''}',
          tipo: f?['tipo'] == 'corriente' ? 'Corriente' : 'Ahorro',
          numero: '${f?['numero'] ?? ''}',
          titular: '${f?['titular'] ?? (sanesReales.persona?.nombreCompleto ?? '')}',
          tipoDocumento: cedula ? TipoDocumento.cedula : TipoDocumento.pasaporte,
          documento: doc,
        );
        _cargando = false;
      });
    } on ErrorDeServidor catch (e) {
      if (mounted) {
        setState(() {
          _error = e.sesionVencida ? null : e.mensaje;
          _cargando = false;
        });
      }
    }
  }

  static Future<void> _guardar(CuentaCobro c) => guardarMiCuentaReal(<String, Object?>{
        'banco': c.banco,
        'tipo': c.tipo == 'Corriente' ? 'corriente' : 'ahorro',
        'numero': c.numero,
        'titular': c.titular,
        'documento': c.documento,
      });

  @override
  Widget build(BuildContext context) {
    final CuentaCobro? c = _cuenta;
    if (c != null) return PantallaCuenta(inicial: c, alGuardar: _guardar);
    return Scaffold(
      appBar: AppBar(title: const Text('Cuenta de cobro'), leading: BotonVolver('/perfil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          if (_cargando) const Center(child: CircularProgressIndicator()),
          if (_error != null) ...<Widget>[
            ErrorConIcono(_error!),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: _leer, child: const Text('Reintentar')),
            ),
          ],
        ],
      ),
    );
  }
}

/// «Este mes» del san en la versión conectada: cómo va cada quien en la próxima fecha (y lo
/// atrasado de antes), con las cifras de `estado_cuotas`. Quien solo participa ve lo suyo.
class CuotasDeFechaReal extends StatelessWidget {
  const CuotasDeFechaReal({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final Widget? espera = esperaDeCarga();
        if (espera != null) return ListView(children: <Widget>[espera]);
        final LibroReal l = sanesReales.libro;
        final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
          for (final Map<String, Object?> f in l.fechas)
            if ('${f['san_id']}' == san.id) f,
        ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
            ((a['n'] as num?) ?? 0).compareTo((b['n'] as num?) ?? 0));
        if (fechas.isEmpty) {
          return ListView(children: <Widget>[
            Grupo(hijos: const <Widget>[
              Fila(titulo: 'Todavía no hay fechas', subtitulo: 'Las cuotas salen cuando el san tenga fechas.'),
            ]),
          ]);
        }
        final int i = san.proximaFecha.clamp(0, fechas.length - 1).toInt();
        final String fechaId = '${fechas[i]['id']}';
        final bool organiza = puedeOrganizar(san);
        final String? yo = l.miFila(san.id);
        bool ver(CuotaReal c) => organiza || c.miembroId == yo;
        final List<CuotaReal> deLaFecha = <CuotaReal>[
          for (final CuotaReal c in l.cuotas)
            if (c.fechaId == fechaId && c.debe > 0 && ver(c)) c,
        ];
        final List<CuotaReal> atrasadas = <CuotaReal>[
          for (final CuotaReal c in l.cuotas)
            if (c.sanId == san.id && c.n < i + 1 && !c.alDia && c.debe > 0 && ver(c)) c,
        ];
        Widget fila(CuotaReal c) => Fila(
              titulo: c.miembroId == yo ? 'Tú' : c.nombre,
              subtitulo: <String>[
                'Debe ${rd(c.debe)}',
                if (c.confirmado > 0) 'confirmado ${rd(c.confirmado)}',
                if (c.enviado > 0) 'enviado ${rd(c.enviado)}',
                if (c.cubierto > 0) 'cubierto ${rd(c.cubierto)}',
                for (final PagoReal p in l.pagos)
                  if (p.fechaId == c.fechaId && p.de == c.miembroId && p.anotadoPor != null)
                    'Anotado por ${l.nombreDeQuienAnoto(p)}',
              ].join(' · '),
              fin: Text(
                c.alDia ? 'Al día' : (c.enviado > 0 ? 'Por confirmar' : 'Falta'),
                style: t.textTheme.labelMedium,
              ),
              pie: organiza &&
                      c.miembroId != yo &&
                      !c.alDia &&
                      c.enviado == 0 &&
                      c.confirmado == 0 &&
                      !c.fecha.isAfter(hoy) &&
                      sanesReales.estadoDe[san.id] == 'activo'
                  ? _BotonCubrir(cuota: c)
                  : c.miembroId == yo && !c.alDia && sanesReales.estadoDe[san.id] == 'activo'
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonal(
                        onPressed: () => Navigator.of(context)
                            .pushNamed('/pagar', arguments: ArgumentosPagarReal(san.id, c.fechaId)),
                        child: const Text('Pagar mi cuota'),
                      ),
                    )
                  : null,
            );
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            Grupo(titulo: 'Cuotas del ${_fecha(l.diaDeFecha(fechaId) ?? hoy)}', hijos: <Widget>[
              if (deLaFecha.isEmpty) const Fila(titulo: 'Nadie debe en esta fecha'),
              for (final CuotaReal c in deLaFecha) fila(c),
            ]),
            if (atrasadas.isNotEmpty)
              Grupo(titulo: 'Atrasadas', hijos: <Widget>[for (final CuotaReal c in atrasadas) fila(c)]),
          ],
        );
      },
    );
  }
}

/// Si se abre una pantalla de pagos directo (enlace o recarga), lee los sanes una vez.
void cargarSiFalta(State<StatefulWidget> estado) {
  if (sanesReales.cargado || sanesReales.cargando) return;
  WidgetsBinding.instance.addPostFrameCallback((Duration _) {
    if (estado.mounted && !sanesReales.cargado && !sanesReales.cargando) sanesReales.cargar();
  });
}

/// «Ya le pagué» a quien cubrió mi cuota (`devolver_cubierta`), con comprobante si lo hay.
class _BotonDevolver extends StatefulWidget {
  const _BotonDevolver({required this.cubierta});

  final CubiertaReal cubierta;

  @override
  State<_BotonDevolver> createState() => _EstadoBotonDevolver();
}

class _EstadoBotonDevolver extends State<_BotonDevolver> {
  bool _ocupado = false;
  Uint8List? _comprobante;

  Future<void> _adjuntar() async {
    final ArchivoElegido? a = await elegirComprobanteReal();
    if (a == null || !mounted) return;
    setState(() => _comprobante = a.bytes);
  }

  Future<void> _devolver() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await devolverCubiertaReal(widget.cubierta.id, _comprobante);
      if (mounted) avisar(context, 'Le avisamos a ${sanesReales.libro.nombreDe(widget.cubierta.cubre)}');
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CuentaParaDevolver(
              nombre: sanesReales.libro.nombreDe(widget.cubierta.cubre), cubierta: widget.cubierta.id),
          _botones(),
        ],
      );

  Widget _botones() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _adjuntar,
            icon: Icon(_comprobante != null ? Icons.check_rounded : Icons.photo_outlined),
            label: Text(_comprobante != null ? 'Comprobante listo' : 'Adjuntar comprobante'),
          ),
          FilledButton.tonal(
            onPressed: _ocupado ? null : _devolver,
            child: const Text('Ya le pagué'),
          ),
        ],
      );
}

/// «La cubro yo» (solo quien organiza): pregunta y llama `cubrir_cuota` una vez.
class _BotonCubrir extends StatefulWidget {
  const _BotonCubrir({required this.cuota});

  final CuotaReal cuota;

  @override
  State<_BotonCubrir> createState() => _EstadoBotonCubrir();
}

class _EstadoBotonCubrir extends State<_BotonCubrir> {
  bool _ocupado = false;

  Future<void> _cubrir() async {
    if (_ocupado) return;
    final CuotaReal c = widget.cuota;
    _ocupado = true;
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text('¿Cubres la cuota de ${c.nombre}?'),
        content: Text('Le pagas tú a quien cobra y ${c.nombre} te lo devuelve a ti.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('La cubro yo')),
        ],
      ),
    );
    if (si != true || !mounted) {
      _ocupado = false;
      return;
    }
    setState(() {});
    try {
      await cubrirCuotaReal(c.fechaId, c.miembroId);
      if (mounted) avisar(context, 'Cubriste la cuota de ${c.nombre} del ${fechaCorta(c.fecha).substring(4)}.');
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      _ocupado = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton(onPressed: _ocupado ? null : _cubrir, child: const Text('La cubro yo')),
      );
}

/// Mientras los sanes no se han leído: el indicador de carga (o el error con «Reintentar»), nunca un
/// «no hay nada» falso. Nulo si ya se leyeron.
Widget? esperaDeCarga() {
  if (sanesReales.cargado) return null;
  final String? e = sanesReales.error;
  if (e != null && !sanesReales.cargando) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ErrorConIcono(e),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => sanesReales.cargar(), child: const Text('Reintentar')),
        ],
      ),
    );
  }
  return const Padding(
    padding: EdgeInsets.all(32),
    child: Center(child: CircularProgressIndicator()),
  );
}

/// El id de la fecha número [indice] (desde 0) de [sanId], en el orden del servidor.
String? fechaIdReal(String sanId, int indice) {
  final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
    for (final Map<String, Object?> f in sanesReales.libro.fechas)
      if ('${f['san_id']}' == sanId) f,
  ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
      ((a['n'] as num?) ?? 0).compareTo((b['n'] as num?) ?? 0));
  return indice >= 0 && indice < fechas.length ? '${fechas[indice]['id']}' : null;
}

/// La fila de `estado_cuotas` de [m] en la fecha [indice] de [san], o nula si el servidor no la da.
CuotaReal? cuotaRealDe(San san, int indice, Miembro m) {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  final String? fecha = fechaIdReal(san.id, indice);
  if (fila == null || fecha == null) return null;
  return sanesReales.libro.cuota(fecha, fila);
}

/// Lo que [m] pone por fecha según el servidor (`cuota_propia`), o nulo si no lo da.
int? cuotaPorFechaReal(San san, Miembro m) {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  if (fila == null) return null;
  for (final CuotaReal c in sanesReales.libro.cuotas) {
    if (c.miembroId == fila && c.sanId == san.id) return c.cuotaPropia;
  }
  return null;
}

/// Una cifra del servidor, o «—» si no la da.
String rdReal(int? v) => v == null ? '—' : rd(v);

/// Bajo «Tu turno · te llegan …» (Cobros): lo recibido y lo que falta confirmar de tu cobro, de
/// `lo_que_te_llega`. Nada si el servidor no lo da (cobro por quien organiza o función que aún no está).
class LineaLoQueTeLlega extends StatefulWidget {
  const LineaLoQueTeLlega({super.key, required this.san, required this.indice, required this.miembro});

  final San san;
  final int indice;
  final Miembro miembro;

  @override
  State<LineaLoQueTeLlega> createState() => _EstadoLineaLoQueTeLlega();
}

class _EstadoLineaLoQueTeLlega extends State<LineaLoQueTeLlega> {
  ({int neto, int ganancia, int? recibido, int? porConfirmar})? _llega;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leer());
  }

  Future<void> _leer() async {
    final String? fecha = fechaIdReal(widget.san.id, widget.indice);
    final String? fila = sanesReales.filaDe[widget.san.id]?[widget.miembro.id];
    if (fecha == null || fila == null) return;
    try {
      final ({int neto, int ganancia, int? recibido, int? porConfirmar})? r = await loQueTeLlegaReal(fecha, fila);
      if (mounted) setState(() => _llega = r);
    } on ErrorDeServidor {
      // Es un dato de más: si no llega, la línea no se enseña.
    }
  }

  @override
  Widget build(BuildContext context) {
    final int? recibido = _llega?.recibido;
    final int? porConfirmar = _llega?.porConfirmar;
    if (recibido == null || porConfirmar == null) return const SizedBox.shrink();
    final ThemeData t = Theme.of(context);
    return Text('Recibido ${rd(recibido)} · por confirmar ${rd(porConfirmar)}',
        style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant));
  }
}
