import '../../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../archivos/archivos.dart';
import '../../datos.dart';
import '../../real/acciones_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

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

  Widget _opcion(ThemeData t, String titulo, String detalle, IconData icono, VoidCallback alTocar) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: <Widget>[
              Icon(icono, size: 32, color: t.colorScheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(titulo, style: t.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(detalle, style: t.textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
            tooltip: 'Volver',
            onPressed: () => _ir('/san/${widget.san.id}', null),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Semantics(header: true, child: Text('¿Cómo vas a llenar tu san?', style: t.textTheme.headlineSmall)),
              const SizedBox(height: 4),
              Text(widget.san.nombre, style: t.textTheme.bodyLarge),
              const SizedBox(height: 20),
              _opcion(t, 'Con un enlace', 'Mandas un enlace y cada persona entra sola al san.', Icons.link_rounded,
                  () => _ir('/invita-enlace', ArgumentosInvitaEnlace(widget.san))),
              _opcion(t, 'Las agrego yo', 'Escribes sus nombres y armas las fechas tú.', Icons.person_add_alt_rounded,
                  () => _ir('/armar', widget.san)),
              Text(
                'Puedes usar las dos formas: después también podrás invitar o agregar.',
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
          tooltip: 'Volver',
          onPressed: widget.args.desdeArmar ? () => cerrarUnaVez(context) : _irAlSan,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Semantics(header: true, child: Text('Invita con el enlace', style: t.textTheme.headlineSmall)),
            const SizedBox(height: 4),
            Text(_san.nombre, style: t.textTheme.bodyLarge),
            const SizedBox(height: 20),
            if (_error != null) ...<Widget>[
              ErrorConIcono(_error!),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: _encendiendo ? null : _encender,
                  child: const Text('Reintentar'),
                ),
              ),
            ] else if (!_listo)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else ...<Widget>[
              SelectableText(enlace, style: t.textTheme.titleMedium),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.chat_rounded),
                label: const Text('Enviar por WhatsApp'),
                onPressed: () => abrirEnlaceUnaVez(urlWhatsAppDelSan(_san, enlace)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copiar el enlace'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: enlace));
                  avisar(context, 'Enlace copiado');
                },
              ),
              const SizedBox(height: 16),
              Text(
                'Cada persona que entre con el enlace queda en el san. Te avisamos cuando alguien entre. Caben $cupo.',
                style: t.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (!_san.seRifa)
                OutlinedButton(onPressed: _agregarYo, child: const Text('Agregar personas yo')),
              const SizedBox(height: 8),
              TextButton(onPressed: _irAlSan, child: const Text('Ir al san')),
            ],
          ],
        ),
      ),
    );
  }
}
