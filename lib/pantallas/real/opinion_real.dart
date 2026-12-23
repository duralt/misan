import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../real/opiniones.dart';
import '../../servidor/servidor.dart';
import '../../version/version.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../../widgets/cerrar_hoja.dart';

/// La hoja «¿Cómo te ha ido con MiSan?». Devuelve verdadero si la persona mandó su opinión y falso si
/// tocó «Ahora no» o la cerró.
Future<bool> mostrarHojaOpinion(BuildContext context, {String? momento}) async {
  final bool? r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext hoja) => HojaOpinion(momento: momento),
  );
  return r ?? false;
}

class HojaOpinion extends StatefulWidget {
  const HojaOpinion({super.key, this.momento});

  /// Cuándo se preguntó: `pago_confirmado`, `cuota_pagada`, `san_empezado`, o nulo si la persona la abrió.
  final String? momento;

  @override
  State<HojaOpinion> createState() => _EstadoHojaOpinion();
}

class _EstadoHojaOpinion extends State<HojaOpinion> {
  int? _nota;
  final TextEditingController _comentario = TextEditingController();
  bool _enviando = false;
  String? _error;

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final int? n = _nota;
    if (_enviando || n == null) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await opinarReal(n, _comentario.text, widget.momento, versionCorta);
      if (mounted) cerrarUnaVez(context, true);
    } on ErrorDeServidor catch (e) {
      if (mounted) {
        setState(() {
          _enviando = false;
          _error = e.sesionVencida ? null : e.mensaje;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(header: true, child: Text(tr('¿Cómo te ha ido con MiSan?'), style: t.textTheme.titleLarge)),
            const SizedBox(height: 4),
            Text(tr('Elige una nota de 1 a 5.'), style: t.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (int n = 1; n <= 5; n++)
                  ChoiceChip(
                    label: Text('$n · ${palabraDeNota(n)}'),
                    selected: _nota == n,
                    onSelected: _enviando ? null : (bool _) => setState(() => _nota = n),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comentario,
              enabled: !_enviando,
              maxLines: 3,
              maxLength: 1000,
              decoration: InputDecoration(labelText: tr('¿Quieres contarnos algo más? (opcional)')),
            ),
            if (_error != null) ErrorConIcono(_error!),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _enviando || _nota == null ? null : _enviar,
              child: _enviando
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
                  : Text(tr('Enviar mi opinión')),
            ),
            if (_nota == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(tr('Elige una nota para poder enviar.'), style: t.textTheme.bodySmall),
              ),
            TextButton(
              onPressed: _enviando ? null : () => cerrarUnaVez(context, false),
              child: Text(tr('Ahora no')),
            ),
          ],
        ),
      ),
    );
  }
}
