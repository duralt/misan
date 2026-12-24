import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../idioma.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';

// Las piezas sin estado de «Nuevo san»: reciben los datos y avisan con callbacks; no saben nada del asistente.

/// Campo grande de la pregunta de escribir.
class CampoGrande extends StatelessWidget {
  const CampoGrande({
    super.key,
    required this.controlador,
    required this.etiqueta,
    this.llave,
    this.numero = false,
    this.error,
    required this.alEnviar,
    required this.alCambiar,
  });

  final TextEditingController controlador;
  final String etiqueta;

  /// La llave del campo de texto (no la de esta pieza).
  final Key? llave;
  final bool numero;
  final String? error;
  final VoidCallback alEnviar;
  final ValueChanged<String> alCambiar;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: llave,
          controller: controlador,
          autofocus: true,
          style: t.textTheme.titleLarge,
          keyboardType: numero ? TextInputType.number : TextInputType.text,
          textCapitalization: numero ? TextCapitalization.none : TextCapitalization.sentences,
          inputFormatters: numero
              ? <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly]
              : <TextInputFormatter>[LengthLimitingTextInputFormatter(60)], // límite del servidor
          decoration: campo(etiqueta, errorText: error),
          textInputAction: TextInputAction.done,
          onSubmitted: (String _) => alEnviar(),
          onChanged: alCambiar,
        ),
      ],
    );
  }
}

/// El botón principal de abajo con la razón de por qué está apagado. Con [alVolver] lleva «Atrás» a la izquierda
/// (0.41.1); sin [conSeguir] lleva solo «Atrás».
class BarraSeguir extends StatelessWidget {
  const BarraSeguir({
    super.key,
    required this.texto,
    required this.puede,
    required this.alTocar,
    this.razon,
    this.ocupado = false,
    this.alVolver,
    this.conSeguir = true,
  });

  final String texto;
  final bool puede;
  final VoidCallback alTocar;
  final String? razon;
  final bool ocupado;
  final VoidCallback? alVolver;
  final bool conSeguir;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String? razon = this.razon;
    final Widget seguir = FilledButton(
      onPressed: puede && !ocupado ? alTocar : null,
      child: ocupado
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Text(texto),
              ],
            )
          : Text(texto),
    );
    return BarraInferior(
      hijos: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (razon != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(razon,
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              if (alVolver == null)
                seguir
              else
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: 116,
                      child: OutlinedButton.icon(
                        onPressed: alVolver,
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: Text(tr('Atrás')),
                      ),
                    ),
                    if (conSeguir) ...<Widget>[
                      const SizedBox(width: 12),
                      Expanded(child: seguir),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Rótulo y chips de sugerencias bajo un campo (0.41.1). Tocar uno llena el campo; no avanza solo.
class Sugeridos extends StatelessWidget {
  const Sugeridos({super.key, required this.rotulo, required this.opciones, required this.alTocar});

  final String rotulo;
  final List<String> opciones;
  final ValueChanged<String> alTocar;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(rotulo,
              style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500, color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String o in opciones) ActionChip(label: Text(o), onPressed: () => alTocar(o)),
            ],
          ),
        ],
      ),
    );
  }
}

/// «Lo que llevas»: las respuestas ya dadas, como (etiqueta, valor). Sin ninguna, no ocupa lugar.
class LoQueLlevas extends StatelessWidget {
  const LoQueLlevas({super.key, required this.filas});

  final List<(String, String)> filas;

  @override
  Widget build(BuildContext context) {
    if (filas.isEmpty) return const SizedBox.shrink();
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Semantics(
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(tr('Lo que llevas'), style: t.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (int i = 0; i < filas.length; i++) ...<Widget>[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(filas[i].$1, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(filas[i].$2,
                              textAlign: TextAlign.end,
                              style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w500)),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La lista del 1 al 31 para elegir un día del mes.
class DropdownDia extends StatelessWidget {
  const DropdownDia({super.key, required this.etiqueta, required this.valor, required this.alCambiar});

  final String etiqueta;
  final int valor;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: valor,
      isExpanded: true,
      decoration: campo(etiqueta),
      items: <DropdownMenuItem<int>>[
        for (int d = 1; d <= 31; d++) DropdownMenuItem<int>(value: d, child: Text('$d')),
      ],
      onChanged: (int? v) {
        if (v != null) alCambiar(v);
      },
    );
  }
}

/// Un día de pago extra: su día, su nombre opcional con sugerencias y, si hay [alQuitar], cómo quitarlo.
class FilaDiaExtra extends StatelessWidget {
  const FilaDiaExtra({
    super.key,
    required this.dia,
    required this.nombre,
    required this.alCambiarDia,
    required this.alEscribir,
    required this.alSugerir,
    this.alQuitar,
  });

  final int dia;
  final TextEditingController nombre;
  final ValueChanged<int> alCambiarDia;
  final VoidCallback alEscribir;
  final ValueChanged<String> alSugerir;
  final VoidCallback? alQuitar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 96,
                child: DropdownDia(etiqueta: tr('Día'), valor: dia, alCambiar: alCambiarDia),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: nombre,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: campo(tr('Nombre (opcional)')),
                  onChanged: (String _) => alEscribir(),
                ),
              ),
              if (alQuitar != null)
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: tr('Quitar este día extra'),
                  onPressed: alQuitar,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String sugerencia in <String>[tr('Regalía'), tr('Bono'), tr('Doble sueldo')])
                ActionChip(
                  label: Text(sugerencia),
                  onPressed: () => alSugerir(sugerencia),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// La caja redondeada con borde de «¿Cuántas fechas dura el san?».
class _CajaDuracion extends StatelessWidget {
  const _CajaDuracion({required this.fondo, required this.hijo});

  final Color fondo;
  final Widget hijo;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.col.borde),
        ),
        child: hijo,
      );
}

/// «−», cuántas [fechas] y «+»: salta a [menos] o a [mas] (nulos: no hay duración para ese lado).
class ContadorDeFechas extends StatelessWidget {
  const ContadorDeFechas(
      {super.key, required this.fechas, required this.menos, required this.mas, required this.alElegir});

  final int fechas;
  final int? menos;
  final int? mas;
  final ValueChanged<int> alElegir;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;

    Widget boton(IconData icono, String nombre, Key llave, int? a) => IconButton.filled(
          key: llave,
          tooltip: nombre,
          icon: Icon(icono),
          iconSize: 28,
          style: IconButton.styleFrom(
            fixedSize: const Size(56, 56),
            backgroundColor: k.tinta,
            foregroundColor: k.tarjeta,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: a == null ? null : () => alElegir(a),
        );

    return _CajaDuracion(
      fondo: k.tarjeta,
      hijo: Row(
        children: <Widget>[
          boton(Icons.remove_rounded, tr('Una fecha menos'), const Key('menos-fechas'), menos),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: MergeSemantics(
                child: Column(
                  children: <Widget>[
                    Text('$fechas',
                        key: const Key('fechas-del-san'), style: estiloTitulo(48, altura: 1.1, color: k.tinta)),
                    Text(tr('fechas'), style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                  ],
                ),
              ),
            ),
          ),
          boton(Icons.add_rounded, tr('Una fecha más'), const Key('mas-fechas'), mas),
        ],
      ),
    );
  }
}

/// Lo que sale con esa duración: [titulo] y sus [filas] (etiqueta, valor).
class CuentasDeDuracion extends StatelessWidget {
  const CuentasDeDuracion({super.key, required this.titulo, required this.filas});

  final String titulo;
  final List<(String, String)> filas;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    return _CajaDuracion(
      fondo: Color.alphaBlend(k.primarioClaro.withValues(alpha: 0.5), k.tarjeta),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(titulo, style: t.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (int f = 0; f < filas.length; f++) ...<Widget>[
            if (f > 0) Divider(height: 1, thickness: 1, color: k.borde),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              // Etiqueta a la izquierda y valor a la derecha; con letra grande, si no caben, el valor baja.
              child: MergeSemantics(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 4,
                  children: <Widget>[
                    Text(filas[f].$1, style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                    Text(filas[f].$2, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
