import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import 'avatar.dart';
import 'estado.dart';
import 'grupo.dart';

/// Fila de un miembro en la sección Miembros de un san: avatar, nombre, «Tú» y una línea de detalle.
/// La usan la oficina, el familiar y el barrio.
class FilaMiembro extends StatelessWidget {
  const FilaMiembro({
    super.key,
    required this.miembro,
    required this.subtitulo,
    this.alTocar,
    this.avisarSinWhatsApp = true,
  });

  final Miembro miembro;
  final String subtitulo;
  final VoidCallback? alTocar;

  /// Muestra «Sin WhatsApp» a la derecha si la persona no lo ha aceptado.
  final bool avisarSinWhatsApp;

  @override
  Widget build(BuildContext context) {
    return Fila(
      inicio: AvatarPersona(miembro),
      titulo: miembro.nombre,
      marca: miembro == yo ? tr('Tú') : null,
      subtitulo: subtitulo,
      flecha: alTocar != null,
      alTocar: alTocar,
      fin: (!avisarSinWhatsApp || miembro.aceptoWhatsApp)
          ? null
          : EstadoTexto.cuota(EstadoCuota.pendiente, texto: tr('Sin WhatsApp')),
    );
  }
}
