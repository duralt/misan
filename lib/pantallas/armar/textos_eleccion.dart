import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';

/// La elección al agregar a alguien: «Tiene la app» (por defecto) o «La llevo yo».
class EleccionSinApp extends StatelessWidget {
  const EleccionSinApp({super.key, required this.sinApp, required this.alCambiar, this.conEnlace = false});

  final bool sinApp;

  /// Conectado: «Con su enlace» y «La llevo yo» (con sus textos), en vez de «Tiene la app».
  final bool conEnlace;
  final ValueChanged<bool> alCambiar;

  Widget _opcion(BuildContext context, {required bool valor, required String titulo, required String linea}) {
    final bool elegida = sinApp == valor;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: elegida,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(elegida ? Icons.radio_button_checked : Icons.radio_button_unchecked,
            color: elegida ? Theme.of(context).colorScheme.primary : null),
        title: Text(titulo),
        subtitle: Text(linea),
        onTap: () => alCambiar(valor),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _opcion(context,
              valor: false,
              titulo: conEnlace ? tr('Con su enlace') : tr('Tiene la app'),
              linea: conEnlace
                  ? tr('Pones sus números y su turno. Su nombre lo pone esa persona al aceptar.')
                  : tr('Le mandas el enlace y acepta')),
          _opcion(context,
              valor: true,
              titulo: tr('La llevo yo'),
              linea: conEnlace
                  ? tr('No usa la app o no tiene WhatsApp: tú anotas por esa persona.')
                  : tr('No usa la app: tú anotas por esa persona')),
        ],
      );
}

/// H15: lo que dice «Sin turno todavía»; con sorteo en la app no hay botón «Acomodar», así que no se menciona.
String textoNoPidieronTurno({required bool sorteoEnLaApp}) => sorteoEnLaApp
    ? tr('No pidieron turno. Sus fechas salen en el sorteo, cuando todos acepten.')
    : tr('No pidieron turno. Toca «Acomodar» y MiSan los reparte.');

/// H13: el aviso de la hoja de una persona en un san con sorteo cuando llega al tope.
String textoTopeConSorteo(int porFecha, int escala) =>
    tr('Con sorteo, nadie puede llevar más de {cantidadTexto}, porque los cobraría el mismo día.', {'cantidadTexto': cantidadTexto(porFecha, escala)});

/// H5: lo que lleva una persona en una fecha: «1 número» o «1 de sus 2 números».
String textoNumerosDePuesto(int enEstaFecha, int total, int escala) => total > enEstaFecha
    ? tr('{cantidadSola} de sus {cantidadTexto}', {'cantidadSola': cantidadSola(enEstaFecha, escala), 'cantidadTexto': cantidadTexto(total, escala)})
    : cantidadTexto(enEstaFecha, escala);
