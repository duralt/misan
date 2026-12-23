import 'package:flutter/material.dart';

import '../idioma.dart';
import '../widgets/cerrar_hoja.dart';
import '../widgets/franja_fallo.dart' show claveNavegador;

/// De dónde sale la foto.
enum OrigenDeFoto { camara, galeria }

/// En Android, la hoja «Tomar foto» / «Elegir de la galería» (en la web lo pregunta el navegador del teléfono). Se abre
/// sobre la pantalla que se ve. Nulo si la persona la cerró sin elegir.
Future<OrigenDeFoto?> preguntarOrigenConHoja() async {
  final BuildContext? contexto = claveNavegador.currentContext;
  if (contexto == null) return null;
  return showModalBottomSheet<OrigenDeFoto>(
    context: contexto,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => const HojaOrigenDeFoto(),
  );
}

/// Las dos opciones, con los mismos textos que la hoja de la foto de perfil.
class HojaOrigenDeFoto extends StatelessWidget {
  const HojaOrigenDeFoto({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _opcion(context, tr('Tomar foto'), Icons.photo_camera_outlined, OrigenDeFoto.camara),
          _opcion(context, tr('Elegir de la galería'), Icons.photo_library_outlined, OrigenDeFoto.galeria),
        ],
      ),
    );
  }

  Widget _opcion(BuildContext context, String texto, IconData icono, OrigenDeFoto origen) {
    final ThemeData t = Theme.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => cerrarUnaVez(context, origen),
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            children: <Widget>[
              const SizedBox(width: 4),
              ExcludeSemantics(child: Icon(icono, color: t.colorScheme.secondary)),
              const SizedBox(width: 16),
              Expanded(child: Text(texto, style: t.textTheme.bodyLarge)),
            ],
          ),
        ),
      ),
    );
  }
}
