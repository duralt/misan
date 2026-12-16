import 'package:flutter/material.dart';

import '../../real/celular_propio.dart';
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

class _EstadoCelularReal extends State<PantallaCelularReal> {
  late final ControladorCelular _campo = ControladorCelular(celular: celularPropio.telefono);
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  String get _actual => celularPropio.telefono ?? '';

  /// Se puede guardar si lo escrito es válido y distinto de lo guardado.
  bool get _puede => !_guardando && _campo.e164 != null && _campo.e164 != _actual;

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
    avisar(context, e164.isEmpty ? 'Celular quitado.' : 'Celular guardado.');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Tu celular'), leading: BotonVolver('/perfil')),
      body: ListenableBuilder(
        listenable: celularPropio,
        builder: (BuildContext context, Widget? _) {
          if (celularPropio.noDisponible) return const SingleChildScrollView(child: HojaProximaEntrega());
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: <Widget>[
              CampoCelular(
                controlador: _campo,
                decoracion: campo('Tu celular personal',
                    errorText: _campo.malo ? _campo.textoDeError : _error),
                alCambiar: (String _) => setState(() => _error = null),
              ),
              const SizedBox(height: 12),
              Text(
                'Pon tu número personal de celular, el que usas con WhatsApp; no el de la casa ni el del trabajo. Con él te encuentran quienes te invitan. Más adelante lo validaremos por WhatsApp.',
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _puede ? () => _guardar(_campo.e164!) : null,
                child: _guardando
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Enviando'))
                    : const Text('Guardar'),
              ),
              if (celularPropio.telefono != null && !celularPropio.validado)
                TextButton(
                  onPressed: _guardando ? null : () => _guardar(''),
                  child: const Text('Quitar mi celular'),
                ),
            ],
          );
        },
      ),
    );
  }
}
