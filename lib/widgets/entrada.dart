import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'cerrar_hoja.dart';

/// Las tres formas de entrar: Google, Apple o el correo. Es la misma en «Crear mi cuenta» y en
/// «Ya tengo cuenta». En la maqueta Google y Apple abren una hoja marcada como demostración.
/// Sin logos de marcas: solo texto (cuando se conecte de verdad se usarán los botones oficiales).
class OpcionesEntrada extends StatelessWidget {
  const OpcionesEntrada({super.key, required this.alElegir});

  /// Recibe «Google», «Apple» o «Correo». Con Google y Apple, después de la hoja de demostración.
  final void Function(String via) alElegir;

  Future<void> _proveedor(BuildContext context, String via) async {
    final bool? sigue = await mostrarHojaProveedor(context, via);
    if (sigue == true) alElegir(via);
  }

  @override
  Widget build(BuildContext context) {
    final ButtonStyle estilo = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OutlinedButton(
          style: estilo,
          onPressed: () => _proveedor(context, 'Google'), // idiomas: no
          child: Text(tr('Seguir con Google')),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          style: estilo,
          onPressed: () => _proveedor(context, 'Apple'),
          child: Text(tr('Seguir con Apple')),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          style: estilo,
          onPressed: () => alElegir('Correo'), // idiomas: no
          child: Text(tr('Seguir con mi correo')),
        ),
      ],
    );
  }
}

/// El correo de muestra de cada proveedor.
String correoDeMuestra(String via) =>
    via == 'Apple' ? 'yokasta@icloud.com' : 'yokasta.rodriguez@gmail.com';

/// Guarda en el registro lo que traería Google o Apple: nombre y correo.
void entrarConProveedor(String via) {
  final DatosRegistro r = estado.registro;
  r.via = via;
  r.correoEntrada = correoDeMuestra(via);
  r.nombre = 'Yokasta Rodríguez'; // idiomas: no
}

/// «Demostración»: lo que se vería al abrir la ventana de Google o de Apple.
Future<bool?> mostrarHojaProveedor(BuildContext context, String via) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext ctx) {
      final ThemeData t = Theme.of(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(tr('Demostración'),
                  style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Text(tr('Aquí se abre la ventana de {via} para elegir tu cuenta.', {'via': via}),
                  style: t.textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => cerrarUnaVez(ctx, true),
                child: Text(tr('Seguir como Yokasta Rodríguez')),
              ),
              TextButton(
                onPressed: () => cerrarUnaVez(ctx, false),
                child: Text(tr('Cancelar')),
              ),
            ],
          ),
        ),
      );
    },
  );
}
