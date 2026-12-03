import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/formatos.dart';
import 'invitacion.dart';

/// Unirse a un san con un código de invitación (K7M2-QX9P) o con el enlace completo.
/// Con el código completo aparece la misma tarjeta de invitación que abre el enlace.
class PantallaUnirme extends StatefulWidget {
  const PantallaUnirme({super.key});

  @override
  State<PantallaUnirme> createState() => _EstadoPantallaUnirme();
}

class _EstadoPantallaUnirme extends State<PantallaUnirme> {
  late final TextEditingController _codigo;

  @override
  void initState() {
    super.initState();
    _codigo = TextEditingController();
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  String get _limpio => _codigo.text.replaceAll('-', '');

  bool get _completo => _limpio.length == 8;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    // Un código que empieza con «APRO» es de un san donde quien organiza aprueba a cada persona.
    final SanNuevo san = _limpio == 'R9T4ALMC'
        ? sanAlmacen
        : (_limpio.startsWith('APRO') ? sanPrimasConAprobacion : sanPrimas);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Unirme con un código'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/sanes'),
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Escribe el código que te mandó quien organiza el san, o pega el enlace completo.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: TextField(
              controller: _codigo,
              textCapitalization: TextCapitalization.characters,
              keyboardType: TextInputType.visiblePassword,
              inputFormatters: <TextInputFormatter>[FormatoCodigoInvitacion()],
              decoration: campo('Código de invitación').copyWith(hintText: 'K7M2-QX9P'),
              style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra, letterSpacing: 2),
              onChanged: (String _) => setState(() {}),
            ),
          ),
          if (_completo) ...<Widget>[
            const SizedBox(height: 16),
            TarjetaInvitacion(key: ValueKey<String>(_limpio), san: san),
          ],
        ],
      ),
    );
  }
}
