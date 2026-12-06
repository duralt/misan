import 'package:flutter/material.dart';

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
  '/armar',
  '/asignar',
  '/invitacion',
  '/unirme',
  '/pagar',
  '/validar',
  '/cuenta',
  '/cuadre',
  '/salida',
  '/avisos',
  '/perfil/celular',
};

/// Verdadero si [ruta] ya está conectada (incluye «/san/<id>» y el enlace «/u/<clave>»).
bool rutaConectada(String ruta) =>
    rutasConectadas.contains(ruta) || ruta.startsWith('/san/') || ruta.startsWith('/u/');

const String textoProximaEntrega = 'Esto llega en la próxima entrega';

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
              child: const Text('Entendido'),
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
