import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../archivos/archivos.dart' show ArchivoElegido, NoSePudoLeerArchivo;
import '../../idioma.dart';
import '../../real/pagos_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';

// El comprobante de un pago se ve DENTRO de la app (nunca en otra pestaña: Safari de iPhone bloquea
// las pestañas que se abren después de un `await`) y se adjunta con una miniatura que se puede ver.

/// Para las pruebas: cómo se pide el enlace firmado de un comprobante.
Future<String> Function(String ruta) enlaceDeComprobanteVer = enlaceDeComprobante;

/// Abre el visor: una hoja casi a pantalla completa con «Comprobante de [nombre]». Con [bytes] se ve
/// una foto que todavía no se mandó; con [ruta], la que ya está en el servidor.
///
/// Quien va a confirmar el pago ve además, debajo de la imagen, de quién es y cuánto se espera ([detalle]) y los dos
/// botones «No me llegó» / «Me llegó» del mismo tamaño ([alLlegar], [alNoLlegar]); con [pesoIgual] (comprobante
/// repetido) los dos van con borde para que ninguno empuje a confirmar.
Future<void> verComprobanteReal(
  BuildContext context, {
  required String nombre,
  String? ruta,
  Uint8List? bytes,
  String? detalle,
  VoidCallback? alLlegar,
  VoidCallback? alNoLlegar,
  bool pesoIgual = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext hoja) => SizedBox(
      height: MediaQuery.of(hoja).size.height * 0.92,
      child: _VisorComprobante(
        nombre: nombre,
        ruta: ruta,
        bytes: bytes,
        detalle: detalle,
        alLlegar: alLlegar,
        alNoLlegar: alNoLlegar,
        pesoIgual: pesoIgual,
      ),
    ),
  );
}

class _VisorComprobante extends StatefulWidget {
  const _VisorComprobante({
    required this.nombre,
    this.ruta,
    this.bytes,
    this.detalle,
    this.alLlegar,
    this.alNoLlegar,
    this.pesoIgual = false,
  });

  final String nombre;
  final String? detalle;
  final VoidCallback? alLlegar;
  final VoidCallback? alNoLlegar;
  final bool pesoIgual;
  final String? ruta;
  final Uint8List? bytes;

  @override
  State<_VisorComprobante> createState() => _EstadoVisorComprobante();
}

class _EstadoVisorComprobante extends State<_VisorComprobante> {
  String? _url;
  bool _cargando = false;
  bool _fallo = false;

  @override
  void initState() {
    super.initState();
    if (widget.bytes == null && widget.ruta != null) _leer();
  }

  Future<void> _leer() async {
    setState(() {
      _cargando = true;
      _fallo = false;
      _url = null;
    });
    try {
      final String u = await enlaceDeComprobanteVer(widget.ruta!);
      if (mounted) setState(() => _url = u);
    } on ErrorDeServidor {
      if (mounted) setState(() => _fallo = true);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Widget _falla() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(tr('No pudimos abrir el comprobante.'), style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 12),
              FilledButton(onPressed: _cargando ? null : _leer, child: Text(tr('Reintentar'))),
            ],
          ),
        ),
      );

  Widget _imagen() {
    final Uint8List? b = widget.bytes;
    final Widget foto;
    if (b != null) {
      foto = Image.memory(b, fit: BoxFit.contain, errorBuilder: (BuildContext _, Object __, StackTrace? ___) => _falla());
    } else if (_url != null) {
      foto = Image.network(
        _url!,
        fit: BoxFit.contain,
        loadingBuilder: (BuildContext _, Widget hijo, ImageChunkEvent? p) =>
            p == null ? hijo : Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
        errorBuilder: (BuildContext _, Object __, StackTrace? ___) => _falla(),
      );
    } else if (_fallo) {
      return _falla();
    } else {
      return Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando')));
    }
    return InteractiveViewer(minScale: 1, maxScale: 5, child: Center(child: foto));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: tr('Volver'),
              onPressed: () => cerrarUnaVez(context),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(tr('Comprobante de {nombre}', {'nombre': widget.nombre}), style: t.textTheme.titleLarge),
              ),
            ),
          ],
        ),
        Expanded(child: _imagen()),
        if (widget.detalle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(widget.detalle!, style: t.textTheme.bodyLarge),
          ),
        if (widget.alLlegar != null && widget.alNoLlegar != null)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        cerrarUnaVez(context);
                        widget.alNoLlegar!();
                      },
                      child: Text(tr('No me llegó')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: widget.pesoIgual
                        ? OutlinedButton(
                            onPressed: () {
                              cerrarUnaVez(context);
                              widget.alLlegar!();
                            },
                            child: Text(tr('Me llegó')),
                          )
                        : FilledButton(
                            onPressed: () {
                              cerrarUnaVez(context);
                              widget.alLlegar!();
                            },
                            child: Text(tr('Me llegó')),
                          ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// El adjunto de un pago: el botón «Adjuntar comprobante» y, ya elegida la foto, su miniatura con
/// «Comprobante listo», «Cambiar» y «Quitar». El dueño guarda los [bytes].
class AdjuntoComprobante extends StatefulWidget {
  const AdjuntoComprobante({
    super.key,
    required this.nombre,
    required this.bytes,
    required this.alCambiar,
    this.habilitado = true,
  });

  /// De quién es el pago (sale en el título del visor).
  final String nombre;
  final Uint8List? bytes;
  final ValueChanged<Uint8List?> alCambiar;
  final bool habilitado;

  @override
  State<AdjuntoComprobante> createState() => _EstadoAdjunto();
}

class _EstadoAdjunto extends State<AdjuntoComprobante> {
  bool _leyendo = false;
  String? _error;

  Future<void> _elegir() async {
    if (_leyendo) return;
    setState(() {
      _leyendo = true;
      _error = null;
    });
    try {
      final ArchivoElegido? a = await elegirComprobanteReal();
      if (!mounted) return;
      // Cancelar no dice nada.
      if (a != null) widget.alCambiar(a.bytes);
    } on NoSePudoLeerArchivo {
      if (!mounted) return;
      setState(() => _error = tr('No pudimos leer esa foto. Prueba con otra.'));
      avisar(context, tr('No pudimos leer esa foto. Prueba con otra.'));
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final Uint8List? b = widget.bytes;
    final Widget cuerpo;
    if (_leyendo) {
      cuerpo = OutlinedButton(
        onPressed: null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text(tr('Leyendo la foto…')),
          ],
        ),
      );
    } else if (b == null) {
      cuerpo = OutlinedButton.icon(
        onPressed: widget.habilitado ? _elegir : null,
        icon: const Icon(Icons.photo_outlined),
        label: Text(tr('Adjuntar comprobante')),
      );
    } else {
      cuerpo = Row(
        children: <Widget>[
          Semantics(
            button: true,
            label: tr('Ver el comprobante'),
            child: InkWell(
              onTap: () => verComprobanteReal(context, nombre: widget.nombre, bytes: b),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  b,
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  // Si la foto no se puede dibujar, un cuadro con ícono (igual se puede mandar).
                  errorBuilder: (BuildContext _, Object __, StackTrace? ___) =>
                      const SizedBox(width: 56, height: 56, child: Icon(Icons.image_outlined)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(tr('Comprobante listo'), style: t.textTheme.bodyLarge),
                Wrap(
                  children: <Widget>[
                    TextButton(onPressed: widget.habilitado ? _elegir : null, child: Text(tr('Cambiar'))),
                    TextButton(
                      onPressed: widget.habilitado ? () => widget.alCambiar(null) : null,
                      child: Text(tr('Quitar')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        cuerpo,
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_error!, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.error)),
          ),
      ],
    );
  }
}
