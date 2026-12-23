import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../real/celular_propio.dart';
import '../../real/whatsapp_real.dart';
import '../../widgets/abrir_una_vez.dart';
import '../../tema.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/campo_celular.dart';
import '../../real/conectado.dart' show HojaProximaEntrega;
import '../../widgets/cerrar_hoja.dart';

/// «Tu celular» (ruta `/perfil/celular`): se guarda sin validar todavía.
class PantallaCelularReal extends StatefulWidget {
  const PantallaCelularReal({super.key});

  @override
  State<PantallaCelularReal> createState() => _EstadoCelularReal();
}

class _EstadoCelularReal extends State<PantallaCelularReal> with WidgetsBindingObserver {
  late final ControladorCelular _campo = ControladorCelular(celular: celularPropio.telefono);
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    waPropio.cargar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _campo.dispose();
    super.dispose();
  }

  /// Al volver de WhatsApp (donde se valida) se lee otra vez cómo quedó.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado != AppLifecycleState.resumed) return;
    celularPropio.cargar();
    waPropio.cargar();
  }

  /// Cómo va la validación del celular guardado (0.38.1). Nada si no hay celular o no se sabe del WhatsApp.
  List<Widget> _validacion(ThemeData t) {
    if (celularPropio.telefono == null) return const <Widget>[];
    final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant);
    if (celularPropio.validado) {
      final Color verde = context.col.exito;
      return <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.check_rounded, size: 18, color: verde),
            const SizedBox(width: 6),
            Expanded(child: Text(tr('Validado por WhatsApp.'), style: t.textTheme.bodyMedium!.copyWith(color: verde))),
          ],
        ),
      ];
    }
    final EstadoWa? e = waPropio.estado;
    if (e == null || !e.disponible) return const <Widget>[];
    if (!e.vinculado) return <Widget>[Text(tr('Se valida cuando conectas los avisos por WhatsApp.'), style: suave)];
    final String? numero = waPropio.numeroMiSan;
    if (numero == null) {
      // El servidor no dio el número de MiSan: se explica cómo hacerlo desde el chat que ya tiene.
      return <Widget>[
        Text(tr('Tu WhatsApp ya está conectado. Falta validar este número: escribe VALIDAR en el chat de MiSan.'),
            style: suave),
      ];
    }
    return <Widget>[
      Text(tr('Tu WhatsApp ya está conectado. Falta validar este número.'), style: suave),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          onPressed: () => abrirEnlaceUnaVez(urlValidarCelularWa(numero)),
          child: Text(tr('Validar por WhatsApp')),
        ),
      ),
    ];
  }

  String get _actual => celularPropio.telefono ?? '';

  /// Se puede guardar si lo escrito es válido y distinto de lo guardado.
  bool get _puede => !_guardando && _campo.e164 != null && _campo.e164 != _actual;

  /// Por qué «Guardar» está apagado (0.41.1, F30); nada si está encendido o guardando.
  String? _razonSinGuardar() {
    if (_guardando || _puede) return null;
    if (_campo.vacio) return tr('Escribe tu celular para poder guardarlo.');
    if (_campo.e164 == null) return tr('Revisa el número para poder guardarlo.');
    return tr('Es el número que ya tienes guardado.');
  }

  Future<void> _guardar(String e164) async {
    if (_guardando) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final String? error = await celularPropio.guardar(e164);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _guardando = false;
        _error = error;
      });
      return;
    }
    if (celularPropio.noDisponible) {
      setState(() => _guardando = false);
      return;
    }
    if (!cerrarUnaVez(context)) return;
    // Después de cerrar: al cambiar de ruta se oculta el aviso que hubiera.
    avisar(context, e164.isEmpty ? tr('Celular quitado.') : tr('Celular guardado.'));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Tu celular')), leading: BotonVolver('/perfil')),
      body: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[celularPropio, waPropio]),
        builder: (BuildContext context, Widget? _) {
          if (celularPropio.noDisponible) return const SingleChildScrollView(child: HojaProximaEntrega());
          final List<Widget> validacion = _validacion(t);
          final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant);
          final String? razon = _razonSinGuardar();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: <Widget>[
              // El estado de la validación va ARRIBA (0.41.1, F67): debajo de un botón apagado nadie lo lee.
              if (validacion.isNotEmpty) ...<Widget>[...validacion, const SizedBox(height: 20)],
              CampoCelular(
                controlador: _campo,
                sinBandera: true,
                decoracion: campo(tr('Tu celular personal'),
                    errorText: _campo.malo ? _campo.textoDeError : _error),
                alCambiar: (String _) => setState(() => _error = null),
              ),
              const SizedBox(height: 12),
              Text(
                tr('Pon tu número personal de celular, el que usas con WhatsApp; no el de la casa ni el del trabajo. Con él te encuentran quienes te invitan.'),
                style: suave,
              ),
              if (celularPropio.telefono != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(tr('Si cambias el número, tendrás que validarlo otra vez por WhatsApp.'), style: suave),
              ],
              const SizedBox(height: 16),
              if (razon != null) ...<Widget>[Text(razon, style: suave), const SizedBox(height: 8)],
              FilledButton(
                onPressed: _puede ? () => _guardar(_campo.e164!) : null,
                child: _guardando
                    ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
                    : Text(tr('Guardar')),
              ),
              if (celularPropio.telefono != null && !celularPropio.validado)
                TextButton(
                  onPressed: _guardando ? null : () => _guardar(''),
                  child: Text(tr('Quitar mi celular')),
                ),
            ],
          );
        },
      ),
    );
  }
}
