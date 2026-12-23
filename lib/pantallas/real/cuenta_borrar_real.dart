import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, TextInputFormatter;

import '../../idioma.dart';
import '../../real/acciones_reales.dart';
import '../../real/fallos.dart';
import '../../widgets/franja_fallo.dart' show ArgumentosReportar;
import '../../real/conectado.dart' show hojaProximaEntrega;
import '../../real/sesion_real.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../version/version.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../../widgets/cerrar_hoja.dart';

/// «Borrar mi cuenta» (ruta `/perfil/borrar`): dice qué se borra, pide confirmación con el correo y llama
/// a `borrar_mi_cuenta`. Si el servidor dice que no, su mensaje queda fijo en la pantalla.
class PantallaBorrarCuentaReal extends StatefulWidget {
  const PantallaBorrarCuentaReal({super.key});

  @override
  State<PantallaBorrarCuentaReal> createState() => _EstadoBorrarCuentaReal();
}

class _EstadoBorrarCuentaReal extends State<PantallaBorrarCuentaReal> {
  bool _borrando = false;
  String? _error;

  Future<void> _borrar() async {
    if (_borrando) return;
    final String correo = sesionReal.actual?.correo ?? '';
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text(tr('¿Borrar tu cuenta para siempre?')),
        content: Text(tr('Se borra la cuenta de {correo}.', {'correo': correo})),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(d).colorScheme.error, foregroundColor: Theme.of(d).colorScheme.onError),
            onPressed: () => cerrarUnaVez(d, true),
            child: Text(tr('Sí, borrarla')),
          ),
        ],
      ),
    );
    if (si != true || !mounted || _borrando) return;
    setState(() {
      _borrando = true;
      _error = null;
    });
    try {
      // Al salir bien, la sesión local se cierra y las pantallas llevan a Entrar con «Tu cuenta se borró.».
      await sesionReal.borrarMiCuenta();
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      if (e.funcionNoExiste) {
        setState(() => _borrando = false);
        await hojaProximaEntrega(context);
        return;
      }
      setState(() {
        _borrando = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Borrar mi cuenta')), leading: BotonVolver('/perfil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          Text(
            tr('Se borran tu nombre, tu correo, tu celular, tu cuenta de cobro y tus avisos. Los sanes que organizas '
            'y aún no empiezan se borran (se les avisa a quienes entraron). En los sanes que ya terminaron queda '
            'solo tu nombre, sin tu cuenta. No se puede deshacer.'),
            style: t.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          Text(
            tr('No se puede borrar si sigues en un san en marcha o con pagos sin cerrar.'),
            style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 16),
            ErrorConIcono(_error!),
          ],
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: t.colorScheme.error, foregroundColor: t.colorScheme.onError),
            onPressed: _borrando ? null : _borrar,
            child: _borrando
                ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
                : Text(tr('Borrar mi cuenta para siempre')),
          ),
        ],
      ),
    );
  }
}

/// «Reportar un problema» (ruta `/reportar`): texto de 10 a 1000 letras; un solo envío.
class PantallaReportarReal extends StatefulWidget {
  const PantallaReportarReal({super.key, this.pantalla = '/perfil', this.fallo});

  /// La ruta desde donde se abrió (va en el reporte).
  final String pantalla;

  /// Si se abrió desde la franja de un fallo: el fallo (el texto de la persona es opcional).
  final FalloApp? fallo;

  @override
  State<PantallaReportarReal> createState() => _EstadoReportarReal();
}

class _EstadoReportarReal extends State<PantallaReportarReal> {
  static const int minimo = 10;
  static const int maximo = 1000;
  final TextEditingController _c = TextEditingController();
  bool _enviando = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _puede => !_enviando && (widget.fallo != null || _c.text.trim().length >= minimo);

  Future<void> _enviar() async {
    if (!_puede) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    final NavigatorState nav = Navigator.of(context);
    try {
      final FalloApp? fallo = widget.fallo;
      final String texto = _c.text.trim();
      await reportarProblemaReal(
        fallo != null && texto.isEmpty ? 'Fallo de la app (la persona no escribió más).' : texto, // idiomas: no
        widget.pantalla,
        versionCompilada,
        detalle: fallo?.detalle(versionCompilada),
      );
      if (!mounted) return;
      cerrarUnaVez(context);
      // Después de cerrar: al cambiar de ruta se oculta el aviso que hubiera.
      avisar(nav.context, tr('Gracias. Lo recibimos y lo vamos a revisar.'));
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      if (e.funcionNoExiste) {
        setState(() => _enviando = false);
        await hojaProximaEntrega(context);
        return;
      }
      setState(() {
        _enviando = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final int n = _c.text.trim().length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Reportar un problema')), leading: BotonVolver('/perfil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          if (widget.fallo != null) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                tr('Lo que vamos a enviar: la pantalla ({pantalla}), la versión ({versionCorta}) y el mensaje del fallo.', {'pantalla': widget.pantalla, 'versionCorta': versionCorta}),
                style: t.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _c,
            minLines: 4,
            maxLines: 8,
            maxLength: maximo,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: <TextInputFormatter>[LengthLimitingTextInputFormatter(maximo)],
            decoration: campo(widget.fallo != null ? tr('¿Qué estabas haciendo?') : tr('¿Qué pasó?')),
            onChanged: (String _) => setState(() => _error = null),
          ),
          const SizedBox(height: 8),
          Text(
            tr('Cuéntalo con tus palabras: qué tocaste y qué esperabas que pasara.'),
            style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
          if (widget.fallo == null && n > 0 && n < minimo) ...<Widget>[
            const SizedBox(height: 4),
            Text(tr('Escribe al menos {minimo} letras (llevas {n}).', {'minimo': minimo, 'n': n}),
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorConIcono(_error!),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _puede ? _enviar : null,
            child: _enviando
                ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
                : Text(widget.fallo != null ? tr('Enviar reporte') : tr('Enviar')),
          ),
        ],
      ),
    );
  }
}
