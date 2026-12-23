import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/formas_de_cobro.dart';
import '../../real/sanes_reales.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/marco_escritorio.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../numeros.dart';
import 'forma_cobro_real.dart';

/// La pantalla de un san en el modo real: la MISMA de la maqueta ([PantallaSanNumeros]) con el
/// san armado con los datos del servidor. Si los sanes no se han leído (se abrió el enlace
/// directo), los lee; mientras, «cargando»; si falla, el mensaje y «Reintentar».
class PantallaSanReal extends StatefulWidget {
  const PantallaSanReal({super.key, required this.id});

  final String id;

  @override
  State<PantallaSanReal> createState() => _EstadoSanReal();
}

class _EstadoSanReal extends State<PantallaSanReal> {
  @override
  void initState() {
    super.initState();
    formasDeCobro.cargar();
    if (!sanesReales.cargado && !sanesReales.cargando) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) sanesReales.cargar();
      });
    }
  }

  Widget _marco(String titulo, List<Widget> hijos) => Scaffold(
        appBar: AppBar(title: Text(titulo), leading: BotonVolver('/sanes')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: hijos),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[sanesReales, formasDeCobro]),
      // En computadora el san va a lo ancho; lo demás (cobro obligatorio, cargando, error) en la columna de 640.
      builder: (BuildContext context, Widget? _) {
        final San? san = sanPorId(widget.id);
        if (san != null && !formasDeCobro.pendiente(san.id)) return PantallaSanNumeros(san: san);
        return ColumnaDeTrabajo(child: _otro(context, san));
      },
    );
  }

  Widget _otro(BuildContext context, San? san) {
    // En un san que anda, antes de seguir hay que decir cómo se va a cobrar (no se puede saltar).
    if (san != null && formasDeCobro.pendiente(san.id)) {
      return PantallaFormaCobroReal(sanId: san.id, obligatoria: true);
    }
    if (san != null) return PantallaSanNumeros(san: san);
    if (!sanesReales.cargado || sanesReales.cargando) {
      if (sanesReales.error != null && !sanesReales.cargando) {
        return _marco('San', <Widget>[
          ErrorConIcono(sanesReales.error!),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: sanesReales.cargar, child: Text(tr('Reintentar'))),
          ),
        ]);
      }
      return Scaffold(body: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))));
    }
    return _marco('San', <Widget>[
      Text(tr('No encontramos este san.'), style: Theme.of(context).textTheme.bodyLarge),
    ]);
  }
}
