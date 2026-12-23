import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'avatar.dart';
import 'cerrar_hoja.dart';

/// Hoja para cambiar la foto: tomar, elegir, usar un avatar o quitar.
/// En la maqueta no hay cámara ni galería: esas dos opciones solo avisan.
Future<void> mostrarHojaFoto(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => const _HojaFoto(),
  );
}

class _HojaFoto extends StatefulWidget {
  const _HojaFoto();

  @override
  State<_HojaFoto> createState() => _EstadoHojaFoto();
}

class _EstadoHojaFoto extends State<_HojaFoto> {
  bool _cuadricula = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(_cuadricula ? tr('Elige un avatar') : tr('Tu foto'), style: t.textTheme.titleLarge),
              ),
              const SizedBox(height: 12),
              if (_cuadricula) _rejilla(context) else _opciones(context),
              const SizedBox(height: 16),
              Text(
                tr('Tu foto solo la ven las personas de tus sanes.'),
                style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _opciones(BuildContext context) {
    final bool hayAvatar = estado.avatarYo != null;
    return Column(
      children: <Widget>[
        _opcion(context, tr('Tomar foto'), Icons.photo_camera_outlined, () {
          if (!cerrarUnaVez(context)) return;
          avisar(context, tr('En la app real se abre la cámara'));
        }),
        _opcion(context, tr('Elegir de la galería'), Icons.photo_library_outlined, () {
          if (!cerrarUnaVez(context)) return;
          avisar(context, tr('En la app real se abre la galería'));
        }),
        _opcion(context, tr('Usar un avatar'), Icons.account_circle_outlined, () {
          setState(() => _cuadricula = true);
        }),
        if (hayAvatar)
          _opcion(context, tr('Quitar foto'), Icons.delete_outline, () {
            estado.ponerAvatar(null);
            if (!cerrarUnaVez(context)) return;
          }),
      ],
    );
  }

  Widget _opcion(BuildContext context, String texto, IconData icono, VoidCallback alTocar) {
    final ThemeData t = Theme.of(context);
    return InkWell(
      onTap: alTocar,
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
    );
  }

  Widget _rejilla(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: <Widget>[
        for (int i = 0; i < nombresAvatar.length; i++)
          Semantics(
            button: true,
            selected: estado.avatarYo == i,
            label: tr('Avatar {nombresAvatar}', {'nombresAvatar': nombresAvatar[i]}),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                estado.ponerAvatar(i);
                if (!cerrarUnaVez(context)) return;
              },
              child: Container(
                width: 64,
                height: 64,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: estado.avatarYo == i ? t.colorScheme.primary : const Color(0x00000000),
                    width: 2,
                  ),
                ),
                child: AvatarGlifo(i, tam: 52),
              ),
            ),
          ),
      ],
    );
  }
}

/// Círculo opcional «Agregar foto» del registro. Abre la misma hoja.
class AgregarFotoRegistro extends StatelessWidget {
  const AgregarFotoRegistro({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final int? a = estado.avatarYo;
        return Center(
          child: Semantics(
            button: true,
            label: a == null ? tr('Agregar foto, opcional') : tr('Cambiar foto'),
            child: InkWell(
              onTap: () => mostrarHojaFoto(context),
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          if (a == null)
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.surfaceContainerHigh,
                                border: Border.all(color: c.outline),
                              ),
                              child: ExcludeSemantics(
                                child: Icon(Icons.person_outline, size: 32, color: c.onSurfaceVariant),
                              ),
                            )
                          else
                            AvatarGlifo(a, tam: 72),
                          const Positioned(right: -4, bottom: -4, child: InsigniaCamara()),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ExcludeSemantics(
                        child: Text(
                          a == null ? tr('Agregar foto') : tr('Cambiar foto'),
                          style: t.textTheme.labelLarge!.copyWith(color: c.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
