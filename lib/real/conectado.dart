import 'package:flutter/material.dart';

import '../idioma.dart';
import '../servidor/modo.dart';

// Lo que ya está conectado al servidor en el modo real. Es la ÚNICA lista blanca: lo que no
// esté aquí no se enseña con datos falsos, abre la hoja «Esto llega en la próxima entrega».

/// Rutas del modo real que ya funcionan con datos del servidor.
const Set<String> rutasConectadas = <String>{
  '/',
  '/inicio',
  '/entrar',
  '/entrar/codigo',
  '/entrar/datos',
  '/sanes',
  '/pagos',
  '/perfil',
  '/apariencia',
  '/nuevo',
  '/importar',
  '/calculadora',
  '/armar',
  '/asignar',
  '/migrar',
  '/invitacion',
  '/unirme',
  '/pagar',
  '/validar',
  '/cuenta',
  '/cuadre',
  '/reparto',
  '/salida',
  '/avisos',
  '/como-te-avisamos',
  '/perfil/celular',
  '/terminos',
  '/privacidad',
  '/reportar',
  '/perfil/borrar',
};

/// Verdadero si [ruta] ya está conectada (incluye «/san/<id>» y el enlace «/u/<clave>»).
bool rutaConectada(String ruta) =>
    rutasConectadas.contains(ruta) || ruta.startsWith('/san/') || ruta.startsWith('/u/') || ruta.startsWith('/invitaciones/') || ruta.startsWith('/d/') || ruta.startsWith('/division/') || ruta.startsWith('/forma-cobro/') || ruta.startsWith('/mi-fecha/') || ruta.startsWith('/tomar-mas/');

/// Entradas (botón, fila, opción de menú o de lista) que en la versión conectada todavía no llevan a nada
/// que funcione: NO se enseñan. Para volver a enseñar una, quítala de esta lista. La hoja
/// «Esto llega en la próxima entrega» queda solo como red de seguridad para rutas escritas a mano.
const Set<String> entradasSinConectar = <String>{
  'plantilla', // Nuevo san → «Desde una plantilla»
  'foto', // Nuevo san → «Desde una foto»
  'pagosExtra', // Nuevo san → «Hay meses con pagos extra»
  'rifaDiasAntes', // Nuevo san (rifa) → «Unos días antes de cada fecha»
  'menuGuardarPlantilla', // Menú ⋮ del san → «Guardar como plantilla»
  'menuProximoSan', // Menú ⋮ del san → «Preparar el próximo san»
};

/// Verdadero si la entrada [clave] se enseña: en la maqueta siempre; en la versión conectada, solo si
/// no está en [entradasSinConectar].
bool entradaVisible(String clave) => !modoReal || !entradasSinConectar.contains(clave);

String get textoProximaEntrega => tr('Esto llega en la próxima entrega');

/// El contenido de la hoja «Esto llega en la próxima entrega» (mismo estilo que las de la maqueta).
class HojaProximaEntrega extends StatelessWidget {
  const HojaProximaEntrega({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(textoProximaEntrega, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Abre la hoja «Esto llega en la próxima entrega».
Future<void> hojaProximaEntrega(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext _) => const HojaProximaEntrega(),
    );

/// La misma hoja como ruta: lo que abre una ruta de la maqueta que aún no está conectada.
Route<void> rutaProximaEntrega(RouteSettings settings) => ModalBottomSheetRoute<void>(
      settings: settings,
      isScrollControlled: false,
      showDragHandle: true,
      builder: (BuildContext _) => const HojaProximaEntrega(),
    );
