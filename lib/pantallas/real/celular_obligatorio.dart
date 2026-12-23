import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../real/celular_propio.dart';
import '../../real/sanes_reales.dart' show sanesReales;
import '../../tema.dart';
import '../../widgets/campo_celular.dart';
import '../../widgets/cerrar_hoja.dart';

/// Antes de aceptar una invitación: si la persona todavía no tiene celular guardado, se le pide (obligatorio).
/// Devuelve verdadero si ya lo tiene (o el servidor no lo maneja) y se puede seguir; falso si lo dejó sin poner.
Future<bool> asegurarCelularReal(BuildContext context) async {
  if (!celularPropio.leido) await celularPropio.cargar();
  if (!celularPropio.servidorLoDa || celularPropio.telefono != null) return true;
  if (!context.mounted) return false;
  final bool? listo = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => const _HojaCelularObligatorio(),
  );
  return listo == true;
}

/// El párrafo de la hoja: de quién queda el número. [nombre] es el de la cuenta, tal como la app ya lo tiene.
String textoCelularDeLaCuenta(String? nombre) {
  final String n = (nombre ?? '').trim();
  return tr('Es obligatorio: el que usas con WhatsApp. Queda guardado como el celular de tu cuenta'
      '{v1}. No pongas el de otra persona.', {'v1': n.isEmpty ? '' : ' ($n)'});
}

class _HojaCelularObligatorio extends StatefulWidget {
  const _HojaCelularObligatorio();

  @override
  State<_HojaCelularObligatorio> createState() => _EstadoHojaCelular();
}

class _EstadoHojaCelular extends State<_HojaCelularObligatorio> {
  final ControladorCelular _campo = ControladorCelular();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final String? e164 = _campo.e164;
    if (e164 == null || _guardando) return;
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
    cerrarUnaVez(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text(tr('Antes de seguir, tu celular'), style: t.textTheme.titleLarge)),
            const SizedBox(height: 8),
            Text(textoCelularDeLaCuenta(sanesReales.persona?.nombreCompleto), style: t.textTheme.bodyMedium),
            const SizedBox(height: 12),
            CampoCelular(
              controlador: _campo,
              decoracion: campo(tr('Tu celular personal'), errorText: _campo.malo ? _campo.textoDeError : _error),
              alCambiar: (String _) => setState(() => _error = null),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _campo.e164 != null && !_guardando ? _guardar : null,
              child: Text(tr('Guardar y seguir')),
            ),
          ],
        ),
      ),
    );
  }
}
