import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../archivos/archivos.dart';
import '../../datos.dart';
import '../../idioma.dart';
import '../../paises.dart' show urlWhatsApp;
import '../../real/acciones_reales.dart';
import '../../real/mensajes.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/abrir_una_vez.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

/// El código de un enlace de invitación en grupos de cuatro: «B78C 657R 7YFS».
String codigoBonito(String enlace) {
  final String codigo = enlace.split('/').last;
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < codigo.length; i++) {
    if (i > 0 && i % 4 == 0) b.write(' ');
    b.write(codigo[i]);
  }
  return b.toString();
}

/// Lo que recibe «Invita con el enlace»: el san y si se abrió desde Armar (entonces «Agregar personas yo»
/// solo vuelve a Armar).
class ArgumentosInvitaEnlace {
  const ArgumentosInvitaEnlace(this.san, {this.desdeArmar = false});

  final San san;
  final bool desdeArmar;
}

/// Justo después de «Crear san»: elegir cómo se llena el san (con un enlace o agregando a mano).
class PantallaComoLlenar extends StatefulWidget {
  const PantallaComoLlenar({super.key, required this.san});

  final San san;

  @override
  State<PantallaComoLlenar> createState() => _EstadoComoLlenar();
}

class _EstadoComoLlenar extends State<PantallaComoLlenar> {
  bool _yendo = false;

  void _ir(String ruta, Object? argumentos) {
    if (_yendo) return;
    _yendo = true;
    Navigator.of(context).pushReplacementNamed(ruta, arguments: argumentos);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return PopScope(
      // Atrás lleva a la pantalla del san (ya existe).
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _ir('/san/${widget.san.id}', null);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: tr('Volver'),
            onPressed: () => _ir('/san/${widget.san.id}', null),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Semantics(header: true, child: Text(tr('¿Cómo vas a llenar tu san?'), style: t.textTheme.titleLarge)),
              const SizedBox(height: 4),
              Text(widget.san.nombre, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              Grupo(
                margen: EdgeInsets.zero,
                sangria: 72,
                hijos: <Widget>[
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.invitacion),
                    titulo: tr('Enlace general del san'),
                    tituloFuerte: true,
                    subtitulo: tr('Mandas un enlace y cada persona entra sola al san.'),
                    flecha: true,
                    alTocar: () => _ir('/invita-enlace', ArgumentosInvitaEnlace(widget.san)),
                  ),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.persona),
                    titulo: tr('Las llevo yo'),
                    tituloFuerte: true,
                    subtitulo: tr('Escribes sus nombres y armas las fechas tú.'),
                    flecha: true,
                    alTocar: () => _ir('/armar', widget.san),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                tr('Puedes usar las dos formas: después también podrás invitar o agregar.'),
                style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Invita con el enlace»: enciende la entrada por enlace y enseña el enlace con «Enviar por WhatsApp».
class PantallaInvitaConEnlace extends StatefulWidget {
  const PantallaInvitaConEnlace({super.key, required this.args});

  final ArgumentosInvitaEnlace args;

  @override
  State<PantallaInvitaConEnlace> createState() => _EstadoInvitaConEnlace();
}

class _EstadoInvitaConEnlace extends State<PantallaInvitaConEnlace> {
  bool _listo = false;
  bool _encendiendo = false;
  String? _error;
  bool _yendo = false;

  San get _san => widget.args.san;

  @override
  void initState() {
    super.initState();
    _encender();
  }

  Future<void> _encender() async {
    if (_encendiendo) return;
    setState(() {
      _encendiendo = true;
      _error = null;
    });
    try {
      await cambiarEntranSolosReal(_san.id, true);
      if (mounted) setState(() => _listo = true);
    } on ErrorDeServidor catch (e) {
      if (mounted) setState(() => _error = e.sesionVencida ? null : e.mensaje);
    } finally {
      if (mounted) setState(() => _encendiendo = false);
    }
  }

  void _agregarYo() {
    if (_yendo) return;
    if (widget.args.desdeArmar) {
      cerrarUnaVez(context);
      return;
    }
    _yendo = true;
    Navigator.of(context).pushReplacementNamed('/armar', arguments: _san);
  }

  void _irAlSan() {
    if (_yendo) return;
    _yendo = true;
    Navigator.of(context).pushReplacementNamed('/san/${_san.id}');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String enlace = enlaceDelSan(_san.id);
    final String cupo = cantidadSola(_san.numeros, _san.escala);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: tr('Volver'),
          onPressed: widget.args.desdeArmar ? () => cerrarUnaVez(context) : _irAlSan,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Semantics(header: true, child: Text(tr('Invita con el enlace'), style: t.textTheme.titleLarge)),
            const SizedBox(height: 4),
            Text(_san.nombre, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            if (_error != null) ...<Widget>[
              ErrorConIcono(_error!),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: _encendiendo ? null : _encender,
                  child: Text(tr('Reintentar')),
                ),
              ),
            ] else if (!_listo)
              Center(child: Padding(padding: const EdgeInsets.all(24), child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))))
            else ...<Widget>[
              Text(tr('El código del san'), style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              SelectableText(
                codigoBonito(enlace),
                style: t.textTheme.headlineSmall!.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.chat_rounded),
                label: Text(tr('Enviar por WhatsApp')),
                onPressed: () => abrirEnlaceUnaVez(urlWhatsApp('', texto: mensajeEnlaceDelSan(_san, enlace))),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.copy_rounded),
                label: Text(tr('Copiar el mensaje')),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: mensajeEnlaceDelSan(_san, enlace)));
                  avisar(context, tr('Copiamos el mensaje con el enlace.'));
                },
              ),
              const SizedBox(height: 8),
              SelectableText(enlace, style: t.textTheme.bodySmall),
              const SizedBox(height: 16),
              Text(
                tr('Cada persona que entre con el enlace queda en el san. Te avisamos cuando alguien entre. Caben {cupo}.', {'cupo': cupo}),
                style: t.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (!_san.seRifa)
                OutlinedButton(onPressed: _agregarYo, child: Text(tr('Agregar personas yo'))),
              const SizedBox(height: 8),
              TextButton(onPressed: _irAlSan, child: Text(tr('Ir al san'))),
            ],
          ],
        ),
      ),
    );
  }
}
