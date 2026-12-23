import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, TextInputFormatter;

import '../../datos.dart';
import '../../real/acciones_reales.dart';
import '../../real/conectado.dart' show hojaProximaEntrega;
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';

/// Cuántas personas, además de quien organiza, ya entraron al san (aceptaron la invitación).
int personasQueYaEntraron(String sanId) =>
    sanesReales.genteDe(sanId).where((({String fila, String nombre, String estado}) g) => g.estado == 'activo').length;

/// Una llamada de gestión: si la función aún no está en el servidor, la hoja «Esto llega en la próxima
/// entrega»; si el servidor dice que no, su mensaje TAL CUAL. Verdadero si salió bien.
Future<bool> _correr(BuildContext context, Future<void> Function() accion) async {
  try {
    await accion();
    return true;
  } on ErrorDeServidor catch (e) {
    if (!context.mounted || e.sesionVencida) return false;
    if (e.funcionNoExiste) {
      // Sin esperar a que se cierre la hoja: así no queda ninguna acción «ocupada».
      unawaited(hojaProximaEntrega(context));
    } else {
      avisar(context, e.mensaje);
    }
    return false;
  }
}

bool _ocupado = false;

Future<bool?> _confirmar(BuildContext context, String titulo, String texto, String si) => showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text(titulo),
        content: texto.isEmpty ? null : Text(texto),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(si)),
        ],
      ),
    );

/// «Cambiar el nombre»: hoja con el campo (60 como máximo) y «Guardar» (`cambiar_san`).
Future<void> cambiarNombreDelSanReal(BuildContext context, San san) async {
  final String? nuevo = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext h) => _HojaCampo(
      titulo: 'Cambiar el nombre',
      etiqueta: 'Nombre del san',
      inicial: san.nombre,
      maximo: 60,
      boton: 'Guardar',
      validar: (String v) => v.trim().isNotEmpty && v.trim() != san.nombre,
    ),
  );
  if (nuevo == null || !context.mounted || _ocupado) return;
  _ocupado = true;
  try {
    final bool ok = await _correr(context, () => cambiarSanReal(san.id, nombre: nuevo.trim()));
    if (ok && context.mounted) avisar(context, 'El san ahora se llama ${nuevo.trim()}.');
  } finally {
    _ocupado = false;
  }
}

/// «Corregir el nombre» de una persona sin cuenta (0.35.2): hoja con el nombre actual, «Guardar» y «Cancelar».
/// Verdadero si quedó guardado.
Future<bool> corregirNombreDePersonaReal(BuildContext context, String fila, String actual) async {
  final String? nuevo = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext h) => _HojaCampo(
      titulo: 'Corregir el nombre',
      etiqueta: 'Nombre',
      inicial: actual,
      maximo: 60,
      boton: 'Guardar',
      cancelar: true,
      validar: (String v) => v.trim().length >= 2 && v.trim().length <= 60,
    ),
  );
  if (nuevo == null || !context.mounted || _ocupado) return false;
  _ocupado = true;
  try {
    final bool ok = await _correr(context, () => corregirNombreReal(fila, nuevo.trim()));
    if (ok && context.mounted) avisar(context, 'Nombre corregido.');
    return ok;
  } finally {
    _ocupado = false;
  }
}

/// «Borrar este san» (solo en formación): confirma con el nombre y cuántas personas ya entraron.
Future<void> borrarSanConAvisoReal(BuildContext context, San san) async {
  final int n = personasQueYaEntraron(san.id);
  final String quienes = n == 0
      ? 'Se borra para ti. Nadie más ha entrado todavía.'
      : 'Se borra para ti y para ${n == 1 ? 'la 1 persona que ya entró' : 'las $n personas que ya entraron'}, y se les avisa.';
  final bool? si = await _confirmar(
      context, '¿Borrar el san ${san.nombre}?', '$quienes No se puede deshacer.', 'Borrar el san');
  if (si != true || !context.mounted || _ocupado) return;
  _ocupado = true;
  final NavigatorState nav = Navigator.of(context);
  try {
    final bool ok = await _correr(context, () => borrarSanReal(san.id));
    if (!ok || !context.mounted) return;
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
    avisar(context, 'Se borró el san ${san.nombre}.');
  } finally {
    _ocupado = false;
  }
}

/// «Salir de este san» (quien no organiza, san en formación).
Future<void> salirDeEsteSanReal(BuildContext context, San san) async {
  final bool? si = await _confirmar(
    context,
    '¿Salir del san ${san.nombre}?',
    'Le avisamos a ${conPunto(san.organizadora.corto)} Puedes volver a entrar con el enlace si todavía hay lugar.',
    'Salir del san',
  );
  if (si != true || !context.mounted || _ocupado) return;
  _ocupado = true;
  final NavigatorState nav = Navigator.of(context);
  try {
    final bool ok = await _correr(context, () => salirDelSanReal(san.id));
    if (!ok || !context.mounted) return;
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
    avisar(context, 'Saliste del san ${san.nombre}.');
  } finally {
    _ocupado = false;
  }
}

/// Quien organiza toca a alguien que ya entró: hoja con sus datos y «Quitar del san».
Future<void> hojaQuitarDelSanReal(BuildContext context, San san, Miembro m, String datos) async {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  if (fila == null) return;
  final bool? quitar = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext h) {
      final ThemeData t = Theme.of(h);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(header: true, child: Text(m.nombre, style: t.textTheme.titleLarge)),
            const SizedBox(height: 4),
            Text(datos, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: t.colorScheme.error, foregroundColor: t.colorScheme.onError),
              onPressed: () => cerrarUnaVez(h, true),
              child: const Text('Quitar del san'),
            ),
            TextButton(onPressed: () => cerrarUnaVez(h, false), child: const Text('Cancelar')),
          ],
        ),
      );
    },
  );
  if (quitar != true || !context.mounted) return;
  final bool? si = await _confirmar(
      context, '¿Quitar a ${m.corto} del san ${san.nombre}?', 'Se le avisa.', 'Quitar a ${m.corto}');
  if (si != true || !context.mounted || _ocupado) return;
  _ocupado = true;
  try {
    final bool ok = await _correr(context, () => quitarMiembroReal(fila));
    if (ok && context.mounted) avisar(context, conPunto('Quitaste a ${m.corto}'));
  } finally {
    _ocupado = false;
  }
}

/// Hoja con un campo y un botón (el nombre del san o de una persona).
class _HojaCampo extends StatefulWidget {
  const _HojaCampo({
    required this.titulo,
    required this.etiqueta,
    required this.inicial,
    required this.maximo,
    required this.boton,
    required this.validar,
    this.cancelar = false,
  });

  final String titulo;
  final String etiqueta;
  final String inicial;
  final int maximo;
  final String boton;
  final bool Function(String) validar;

  /// Un botón «Cancelar» que cierra la hoja sin cambiar nada.
  final bool cancelar;

  @override
  State<_HojaCampo> createState() => _EstadoHojaCampo();
}

class _EstadoHojaCampo extends State<_HojaCampo> {
  late final TextEditingController _c = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(header: true, child: Text(widget.titulo, style: t.textTheme.titleLarge)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: <TextInputFormatter>[LengthLimitingTextInputFormatter(widget.maximo)],
            decoration: campo(widget.etiqueta),
            onChanged: (String _) => setState(() {}),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: widget.validar(_c.text) ? () => cerrarUnaVez(context, _c.text) : null,
            child: Text(widget.boton),
          ),
          if (widget.cancelar) TextButton(onPressed: () => cerrarUnaVez(context), child: const Text('Cancelar')),
        ],
      ),
    );
  }
}
