import 'package:flutter/material.dart';

import '../archivos/archivos.dart';
import '../datos.dart';
import '../excel.dart';
import '../pantallas/estado_cuenta.dart';
import '../tema.dart';
import 'cargando.dart';
import 'plus.dart';

/// Los sanes que tienen estado de cuenta de muestra.
bool _tieneEstado(San san) =>
    san.id == 'oficina' || san.id == 'familiar' || san.id == 'contabilidad' || san.id == 'barrio';

/// Hoja «Guardar como plantilla»: el resumen y el botón «Guardar plantilla».
void hojaGuardarPlantilla(BuildContext context, San san) {
  final PlantillaSan p = plantillaDe(san);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) {
      final ThemeData t = Theme.of(hoja);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text('Guardar como plantilla', style: t.textTheme.titleLarge),
            ),
            const SizedBox(height: 8),
            Text(p.resumen, style: t.textTheme.bodyLarge),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                estado.guardarPlantilla(san);
                Navigator.of(hoja).pop();
                avisar(context, 'Plantilla guardada. La usas en Nuevo san → Desde una plantilla.');
              },
              child: const Text('Guardar plantilla'),
            ),
          ],
        ),
      );
    },
  );
}

/// Descarga el CSV del san y avisa.
void exportarSan(BuildContext context, San san) {
  final String nombre = '${san.nombre}.csv';
  descargarTexto(nombre, exportarCsv(san));
  avisar(context, 'Descargamos $nombre');
}

/// El menú ⋮ «Más opciones» de los detalles de san. Quien administra ve las cuatro entradas;
/// quien participa, solo el estado de cuenta.
class MenuSan extends StatelessWidget {
  const MenuSan({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final bool admin = san.rol == Rol.administras;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      tooltip: 'Más opciones',
      onSelected: (String v) {
        switch (v) {
          case 'estado':
            abrirConEspera(
              context,
              '/estado',
              arguments: ArgumentosEstado(sanId: san.id),
              mensaje: 'Preparando tu estado de cuenta…',
              duracion: const Duration(milliseconds: 1200),
            );
            break;
          case 'plantilla':
            requierePlus(context, () => hojaGuardarPlantilla(context, san));
            break;
          case 'excel':
            requierePlus(context, () => exportarSan(context, san));
            break;
          case 'proximo':
            requierePlus(
                context, () => Navigator.of(context).pushNamed('/proximo', arguments: san));
            break;
        }
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        if (_tieneEstado(san))
          const PopupMenuItem<String>(
            value: 'estado',
            child: Text('Estado de cuenta (PDF)'),
          ),
        if (admin) ...<PopupMenuEntry<String>>[
          const PopupMenuItem<String>(
            value: 'plantilla',
            child: TextoConPlus('Guardar como plantilla'),
          ),
          const PopupMenuItem<String>(
            value: 'excel',
            child: TextoConPlus('Exportar a Excel'),
          ),
          const PopupMenuItem<String>(
            value: 'proximo',
            child: TextoConPlus('Preparar el próximo san'),
          ),
        ],
      ],
    );
  }
}
